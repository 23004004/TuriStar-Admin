import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import 'frame_data.dart';

class EmbeddingResult {
  EmbeddingResult(this.embedding, this.thumbnailJpeg, this.elapsedMs);

  /// Vector de características normalizado (longitud 1).
  final Float32List embedding;

  /// JPEG 224x224 de exactamente lo que vio el modelo (solo si se pidió).
  final Uint8List? thumbnailJpeg;

  /// Tiempo de preprocesamiento + inferencia dentro del isolate.
  final int elapsedMs;
}

/// Ejecuta el preprocesamiento y el modelo MobileNetV3 (image embedder de
/// MediaPipe) en un isolate de larga duración para no bloquear la interfaz.
class EmbeddingWorker {
  EmbeddingWorker._(this._requests, this._responses);

  static const modelAsset = 'assets/models/mobilenet_v3_large.tflite';

  static Future<EmbeddingWorker>? _instance;

  /// Worker compartido, se crea la primera vez que se pide.
  static Future<EmbeddingWorker> get instance {
    final existing = _instance;
    if (existing != null) return existing;
    final created = _spawn();
    _instance = created;
    // Si falla la carga se permite reintentar en la siguiente llamada.
    created.then<void>((_) {}, onError: (Object _) {
      if (identical(_instance, created)) _instance = null;
    });
    return created;
  }

  final SendPort _requests;
  final ReceivePort _responses;
  final _pending = <int, Completer<EmbeddingResult>>{};
  int _nextId = 0;

  static Future<EmbeddingWorker> _spawn() async {
    final model = await rootBundle.load(modelAsset);
    final responses = ReceivePort();
    final ready = Completer<SendPort>();
    EmbeddingWorker? worker;

    responses.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
        return;
      }
      if (msg is String) {
        if (!ready.isCompleted) ready.completeError(StateError(msg));
        return;
      }
      final list = msg as List;
      final completer = worker?._pending.remove(list[0] as int);
      if (completer == null) return;
      if (list[1] is String) {
        completer.completeError(StateError(list[1] as String));
      } else {
        completer.complete(EmbeddingResult(
            list[1] as Float32List, list[2] as Uint8List?, list[3] as int));
      }
    });

    await Isolate.spawn(_workerMain, [
      responses.sendPort,
      TransferableTypedData.fromList([model.buffer.asUint8List()]),
    ]);
    worker = EmbeddingWorker._(await ready.future, responses);
    return worker;
  }

  /// Calcula el vector de un fotograma de la cámara en vivo.
  Future<EmbeddingResult> embed(FrameData frame, {bool withThumbnail = false}) =>
      _send([frame, withThumbnail]);

  /// Calcula el vector de una foto codificada (JPEG/PNG de galería o una foto
  /// de referencia antigua). Se recorta el cuadrado central igual que la cámara.
  Future<EmbeddingResult> embedEncodedImage(
    Uint8List bytes, {
    bool withThumbnail = false,
    double cropFraction = kDefaultCropFraction,
  }) =>
      _send([bytes, withThumbnail, cropFraction]);

  /// Libera el puerto de respuestas (el worker se vuelve a crear si se pide).
  void dispose() {
    _responses.close();
    for (final c in _pending.values) {
      c.completeError(StateError('Reconocimiento detenido'));
    }
    _pending.clear();
    _instance = null;
  }

  Future<EmbeddingResult> _send(List<Object> payload) {
    final id = _nextId++;
    final completer = Completer<EmbeddingResult>();
    _pending[id] = completer;
    _requests.send([id, ...payload]);
    return completer.future;
  }
}

Future<void> _workerMain(List<Object> args) async {
  final replyTo = args[0] as SendPort;
  final Interpreter interpreter;
  try {
    final bytes = (args[1] as TransferableTypedData).materialize().asUint8List();
    interpreter = Interpreter.fromBuffer(
      bytes,
      options: InterpreterOptions()..threads = 4,
    );
    interpreter.allocateTensors();
  } catch (e) {
    replyTo.send('No se pudo cargar el modelo de reconocimiento: $e');
    return;
  }

  final outputSize = interpreter.getOutputTensor(0).shape.last;
  final input = Float32List(kModelInputSize * kModelInputSize * 3);
  final output = Float32List(outputSize);

  final requests = ReceivePort();
  replyTo.send(requests.sendPort);

  await for (final msg in requests) {
    final list = msg as List;
    final id = list[0] as int;
    try {
      final watch = Stopwatch()..start();
      final source = list[1];
      final FrameData frame = source is FrameData
          ? source
          : _decodeToFrame(source as Uint8List, list[3] as double);
      final rgb = frameToRgb(frame);

      // El modelo espera RGB en punto flotante [0, 1] (según su metadata).
      for (var i = 0; i < rgb.length; i++) {
        input[i] = rgb[i] / 255.0;
      }
      interpreter.run(input.buffer, output.buffer);

      final embedding = Float32List.fromList(output);
      _l2Normalize(embedding);

      Uint8List? thumb;
      if (list[2] as bool) {
        final image = img.Image.fromBytes(
          width: kModelInputSize,
          height: kModelInputSize,
          bytes: rgb.buffer,
          numChannels: 3,
        );
        thumb = img.encodeJpg(image, quality: 85);
      }
      replyTo.send([id, embedding, thumb, watch.elapsedMilliseconds]);
    } catch (e) {
      replyTo.send([id, 'No se pudo analizar la imagen: $e']);
    }
  }
}

/// Decodifica una foto, aplica su orientación EXIF y la reduce a un lado
/// corto de 480 px (similar a la cámara en vivo) antes de analizarla.
FrameData _decodeToFrame(Uint8List bytes, double cropFraction) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('Formato de imagen no soportado');
  var image = img.bakeOrientation(decoded);
  final shortSide = math.min(image.width, image.height);
  if (shortSide > 480) {
    final scale = 480 / shortSide;
    image = img.copyResize(
      image,
      width: (image.width * scale).round(),
      height: (image.height * scale).round(),
      interpolation: img.Interpolation.average,
    );
  }
  final rgb = image.convert(numChannels: 3, format: img.Format.uint8);
  final raw = rgb.getBytes(order: img.ChannelOrder.rgb);
  return FrameData(
    width: rgb.width,
    height: rgb.height,
    layout: PixelLayout.rgb888,
    rotation: 0,
    cropFraction: cropFraction,
    planes: [PlaneData(raw, rgb.width * 3, 3)],
  );
}

void _l2Normalize(Float32List v) {
  var sum = 0.0;
  for (final x in v) {
    sum += x * x;
  }
  final norm = math.sqrt(sum);
  if (norm == 0) return;
  for (var i = 0; i < v.length; i++) {
    v[i] /= norm;
  }
}
