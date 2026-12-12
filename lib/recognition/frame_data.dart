import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// Tamaño de la imagen cuadrada que recibe el modelo de reconocimiento.
const int kModelInputSize = 224;

/// Fracción del lado corto del fotograma que se analiza por defecto
/// (cuadrado centrado). Las pantallas con un recuadro distinto calculan
/// su propia fracción para que el modelo "vea" exactamente lo encuadrado.
const double kDefaultCropFraction = 0.85;

/// Un plano de imagen copiado de un [CameraImage] para poder enviarlo a un
/// isolate en segundo plano.
class PlaneData {
  PlaneData(this.bytes, this.bytesPerRow, this.bytesPerPixel);

  final Uint8List bytes;
  final int bytesPerRow;
  final int bytesPerPixel;
}

enum PixelLayout { yuv420, nv21, bgra8888, rgb888 }

/// Fotograma independiente de la plataforma y enviable entre isolates.
class FrameData {
  FrameData({
    required this.width,
    required this.height,
    required this.layout,
    required this.planes,
    required this.rotation,
    this.cropFraction = kDefaultCropFraction,
  });

  final int width;
  final int height;
  final PixelLayout layout;
  final List<PlaneData> planes;

  /// Rotación horaria (0/90/180/270) necesaria para dejar el fotograma derecho.
  final int rotation;

  /// Fracción del lado corto (ya rotado) que se recorta al centro.
  final double cropFraction;

  /// Convierte un fotograma de la cámara sin copiar los bytes.
  static FrameData? fromCameraImage(
    CameraImage image,
    int rotation, {
    double cropFraction = kDefaultCropFraction,
  }) {
    final PixelLayout layout;
    switch (image.format.group) {
      case ImageFormatGroup.yuv420:
        layout = image.planes.length == 1 ? PixelLayout.nv21 : PixelLayout.yuv420;
      case ImageFormatGroup.nv21:
        layout = PixelLayout.nv21;
      case ImageFormatGroup.bgra8888:
        layout = PixelLayout.bgra8888;
      default:
        return null;
    }
    return FrameData(
      width: image.width,
      height: image.height,
      layout: layout,
      rotation: _effectiveRotation(image, rotation),
      cropFraction: cropFraction,
      planes: [
        for (final p in image.planes)
          PlaneData(p.bytes, p.bytesPerRow, p.bytesPerPixel ?? 1),
      ],
    );
  }

  /// En iOS el plugin de cámara ya entrega el fotograma derecho (vertical),
  /// aunque `sensorOrientation` reporte 90°; aplicar esa rotación lo giraba
  /// 90° en sentido horario. En Android el fotograma llega en la orientación
  /// del sensor y se conserva la rotación recibida.
  static int _effectiveRotation(CameraImage image, int rotation) {
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        image.height >= image.width) {
      return 0;
    }
    return rotation;
  }
}

/// Recorta el cuadrado central del fotograma (ya rotado), lo reduce a
/// [kModelInputSize]² y devuelve bytes RGB empaquetados.
///
/// Cada píxel de salida promedia una rejilla de 2x2 muestras, lo que reduce
/// el aliasing frente a un muestreo por vecino más cercano.
Uint8List frameToRgb(FrameData f) {
  const n = kModelInputSize;
  final out = Uint8List(n * n * 3);

  final rotated = f.rotation == 90 || f.rotation == 270;
  final rw = rotated ? f.height : f.width;
  final rh = rotated ? f.width : f.height;
  final side = math.min(rw, rh) * f.cropFraction.clamp(0.1, 1.0);
  final x0 = (rw - side) / 2;
  final y0 = (rh - side) / 2;
  final cell = side / n;
  final offsets = [cell * 0.25, cell * 0.75];

  final w = f.width, h = f.height;
  final rgb = List<int>.filled(3, 0);

  var o = 0;
  for (var oy = 0; oy < n; oy++) {
    for (var ox = 0; ox < n; ox++) {
      var r = 0, g = 0, b = 0;
      for (final dy in offsets) {
        for (final dx in offsets) {
          final rx = (x0 + ox * cell + dx).toInt().clamp(0, rw - 1);
          final ry = (y0 + oy * cell + dy).toInt().clamp(0, rh - 1);
          // Coordenadas derechas -> coordenadas del sensor.
          int sx, sy;
          switch (f.rotation) {
            case 90:
              sx = ry;
              sy = h - 1 - rx;
            case 180:
              sx = w - 1 - rx;
              sy = h - 1 - ry;
            case 270:
              sx = w - 1 - ry;
              sy = rx;
            default:
              sx = rx;
              sy = ry;
          }
          _readPixel(f, sx, sy, rgb);
          r += rgb[0];
          g += rgb[1];
          b += rgb[2];
        }
      }
      out[o++] = r >> 2;
      out[o++] = g >> 2;
      out[o++] = b >> 2;
    }
  }
  return out;
}

/// Brillo promedio aproximado (0-255) muestreando 49 puntos del fotograma.
/// Sirve para avisar cuando la cámara está tapada o sin luz.
double estimateLuminance(FrameData f) {
  final rgb = List<int>.filled(3, 0);
  var sum = 0, count = 0;
  for (var gy = 1; gy < 8; gy++) {
    for (var gx = 1; gx < 8; gx++) {
      try {
        _readPixel(f, f.width * gx ~/ 8, f.height * gy ~/ 8, rgb);
        sum += (rgb[0] * 299 + rgb[1] * 587 + rgb[2] * 114) ~/ 1000;
        count++;
      } catch (_) {
        // Plano incompleto: se ignora la muestra.
      }
    }
  }
  return count == 0 ? 128 : sum / count;
}

void _readPixel(FrameData f, int x, int y, List<int> rgb) {
  switch (f.layout) {
    case PixelLayout.rgb888:
      final p = f.planes[0];
      final i = y * p.bytesPerRow + x * 3;
      rgb[0] = p.bytes[i];
      rgb[1] = p.bytes[i + 1];
      rgb[2] = p.bytes[i + 2];
      return;
    case PixelLayout.bgra8888:
      final p = f.planes[0];
      final i = y * p.bytesPerRow + x * 4;
      rgb[0] = p.bytes[i + 2];
      rgb[1] = p.bytes[i + 1];
      rgb[2] = p.bytes[i];
      return;
    case PixelLayout.yuv420:
      final yp = f.planes[0], up = f.planes[1], vp = f.planes[2];
      final yv = yp.bytes[y * yp.bytesPerRow + x];
      final iu = (y >> 1) * up.bytesPerRow + (x >> 1) * up.bytesPerPixel;
      final iv = (y >> 1) * vp.bytesPerRow + (x >> 1) * vp.bytesPerPixel;
      _yuvToRgb(yv, up.bytes[iu], vp.bytes[iv], rgb);
      return;
    case PixelLayout.nv21:
      final p = f.planes[0];
      final row = p.bytesPerRow;
      final yv = p.bytes[y * row + x];
      final uvBase = f.height * row + (y >> 1) * row + (x & ~1);
      _yuvToRgb(yv, p.bytes[uvBase + 1], p.bytes[uvBase], rgb);
      return;
  }
}

void _yuvToRgb(int y, int u, int v, List<int> rgb) {
  final du = u - 128, dv = v - 128;
  rgb[0] = (y + 1.402 * dv).round().clamp(0, 255);
  rgb[1] = (y - 0.344136 * du - 0.714136 * dv).round().clamp(0, 255);
  rgb[2] = (y + 1.772 * du).round().clamp(0, 255);
}
