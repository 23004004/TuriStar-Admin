import 'dart:convert';
import 'dart:typed_data';

/// Identificador del modelo con el que se calcularon los vectores. Si algún día
/// se cambia el modelo, las vistas antiguas dejan de ser comparables.
const String kRecognitionModelId = 'mobilenet_v3_large_224_v1';

/// Una vista de referencia de un objeto: su miniatura en Storage y su vector.
///
/// Se guarda en la columna `vistas_referencia` (jsonb) como `{ruta, emb}`.
class ReferenceView {
  const ReferenceView({required this.path, required this.embedding});

  /// Ruta de la miniatura en el bucket `propuestas_lugares`.
  final String path;

  /// Vector normalizado (MobileNetV3-Large, 1280 valores).
  final Float32List embedding;

  Map<String, dynamic> toJson() => {
        'ruta': path,
        'emb': encodeEmbedding(embedding),
      };

  static ReferenceView? fromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['ruta']?.toString() ?? '';
    final emb = json['emb'];
    if (emb is! String || emb.isEmpty) return null;
    try {
      return ReferenceView(path: path, embedding: decodeEmbedding(emb));
    } catch (_) {
      return null;
    }
  }

  /// Lee la columna `vistas_referencia` de una fila; tolera nulos y basura.
  static List<ReferenceView> listFrom(Object? raw) {
    Object? value = raw;
    if (value is String && value.isNotEmpty) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) return const [];
    return [
      for (final item in value) ?ReferenceView.fromJson(item),
    ];
  }

  static List<Map<String, dynamic>> listToJson(List<ReferenceView> views) =>
      [for (final v in views) v.toJson()];

  /// Base64 de los float32 en little-endian (≈6,8 KB por vista).
  static String encodeEmbedding(Float32List v) {
    final bytes = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      bytes.setFloat32(i * 4, v[i], Endian.little);
    }
    return base64Encode(bytes.buffer.asUint8List());
  }

  static Float32List decodeEmbedding(String b64) {
    final bytes = base64Decode(b64);
    final data = ByteData.sublistView(bytes);
    final out = Float32List(bytes.length ~/ 4);
    for (var i = 0; i < out.length; i++) {
      out[i] = data.getFloat32(i * 4, Endian.little);
    }
    return out;
  }
}
