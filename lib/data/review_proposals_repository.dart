import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReviewProposalSummary {
  const ReviewProposalSummary({
    required this.id,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.category,
  });

  final String id;
  final String name;
  final String status;
  final DateTime createdAt;
  final String category;
}

class ReviewField {
  const ReviewField(this.label, this.value);
  final String label;
  final String value;
}

class ReviewHistoryEntry {
  const ReviewHistoryEntry({
    required this.status,
    required this.createdAt,
    this.reason,
  });
  final String status;
  final DateTime createdAt;
  final String? reason;
}

class ReviewProposalDetail {
  const ReviewProposalDetail({
    required this.summary,
    required this.description,
    required this.department,
    required this.types,
    required this.fields,
    required this.imagePaths,
    required this.history,
    this.municipality,
    this.source,
    this.location,
  });

  final ReviewProposalSummary summary;
  final String description;
  final String department;
  final String? municipality;
  final String? source;
  final LatLng? location;
  final List<String> types;
  final List<ReviewField> fields;
  final List<String> imagePaths;
  final List<ReviewHistoryEntry> history;
}

class ReviewProposalsRepository {
  const ReviewProposalsRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 25;

  Future<List<ReviewProposalSummary>> list({
    String? status,
    int offset = 0,
  }) async {
    var query = client
        .from('propuestas_lugares')
        .select('id,nombre,estado,creado_en,id_categoria');
    if (status != null) query = query.eq('estado', status);
    final rows = await query
        .order('creado_en', ascending: false)
        .range(offset, offset + pageSize - 1);
    final categoryIds = <int>{
      for (final row in rows) row['id_categoria'] as int,
    };
    final categoryRows = categoryIds.isEmpty
        ? <Map<String, dynamic>>[]
        : await client
              .from('categorias')
              .select('id,nombre')
              .inFilter('id', categoryIds.toList());
    final categories = {
      for (final row in categoryRows) row['id'] as int: row['nombre'] as String,
    };
    return [
      for (final row in rows)
        ReviewProposalSummary(
          id: row['id'] as String,
          name: row['nombre'] as String,
          status: row['estado'] as String,
          createdAt: DateTime.parse(row['creado_en'] as String),
          category: categories[row['id_categoria']] ?? 'Categoría sin nombre',
        ),
    ];
  }

  Future<ReviewProposalDetail> detail(String id) async {
    final row = await client
        .from('propuestas_lugares')
        .select(
          'id,nombre,estado,creado_en,id_categoria,descripcion_breve,departamento,municipio,coordenadas,tipos_codigos,detalles_extra,fuente',
        )
        .eq('id', id)
        .single();
    final categoryId = row['id_categoria'] as int;
    final categoryRows = await client
        .from('categorias')
        .select('nombre')
        .eq('id', categoryId)
        .limit(1);
    final category = categoryRows.isEmpty
        ? 'Categoría sin nombre'
        : categoryRows.first['nombre'] as String;
    final codes = List<String>.from(row['tipos_codigos'] as List? ?? const []);
    final typeRows = codes.isEmpty
        ? <Map<String, dynamic>>[]
        : await client
              .from('tipos_sitio')
              .select('codigo,etiqueta')
              .inFilter('codigo', codes);
    final typeLabels = {
      for (final type in typeRows)
        type['codigo'] as String: type['etiqueta'] as String,
    };
    final details = Map<String, dynamic>.from(
      row['detalles_extra'] as Map? ?? const {},
    );
    final values = Map<String, dynamic>.from(
      details['values'] as Map? ?? const {},
    );
    final attributeRows = values.isEmpty
        ? <Map<String, dynamic>>[]
        : await client
              .from('atributos_catalogo')
              .select('codigo,etiqueta,configuracion,unidad')
              .inFilter('codigo', values.keys.toList());
    final attributes = {
      for (final attribute in attributeRows)
        attribute['codigo'] as String: attribute,
    };
    final imageRows = await client
        .from('propuestas_imagenes')
        .select('ruta_storage')
        .eq('propuesta_id', id)
        .order('orden');
    final historyRows = await client
        .from('propuestas_historial')
        .select('estado_nuevo,motivo,creado_en')
        .eq('propuesta_id', id)
        .order('creado_en');
    return ReviewProposalDetail(
      summary: ReviewProposalSummary(
        id: id,
        name: row['nombre'] as String,
        status: row['estado'] as String,
        createdAt: DateTime.parse(row['creado_en'] as String),
        category: category,
      ),
      description: row['descripcion_breve'] as String,
      department: row['departamento'] as String,
      municipality: row['municipio'] as String?,
      source: row['fuente'] as String?,
      location: _parseLocation(row['coordenadas']),
      types: [for (final code in codes) typeLabels[code] ?? code],
      fields: [
        for (final entry in values.entries)
          ReviewField(
            attributes[entry.key]?['etiqueta'] as String? ?? entry.key,
            _displayValue(entry.value, attributes[entry.key]),
          ),
      ],
      imagePaths: [
        for (final image in imageRows) image['ruta_storage'] as String,
      ],
      history: [
        for (final event in historyRows)
          ReviewHistoryEntry(
            status: event['estado_nuevo'] as String,
            createdAt: DateTime.parse(event['creado_en'] as String),
            reason: event['motivo'] as String?,
          ),
      ],
    );
  }

  Future<Uint8List> downloadImage(String path) =>
      client.storage.from('propuestas_lugares').download(path);

  static String _displayValue(dynamic value, Map<String, dynamic>? attribute) {
    final config = Map<String, dynamic>.from(
      attribute?['configuracion'] as Map? ?? const {},
    );
    final labels = Map<String, dynamic>.from(
      config['etiquetas'] as Map? ?? const {},
    );
    String label(dynamic item) =>
        labels[item.toString()]?.toString() ?? item.toString();
    if (value is bool) return value ? 'Sí' : 'No';
    if (value is List) return value.map(label).join(', ');
    if (value is Map) {
      final days = const {
        'lun': 'Lun',
        'mar': 'Mar',
        'mie': 'Mié',
        'jue': 'Jue',
        'vie': 'Vie',
        'sab': 'Sáb',
        'dom': 'Dom',
      };
      final parts = <String>[
        if (value['abre'] != null) 'Abre: ${value['abre']}',
        if (value['cierra'] != null) 'Cierra: ${value['cierra']}',
        if (value['dias'] is List && (value['dias'] as List).isNotEmpty)
          (value['dias'] as List)
              .map((day) => days[day.toString()] ?? day.toString())
              .join(', '),
      ];
      return parts.isEmpty ? value.toString() : parts.join(' · ');
    }
    final unit = attribute?['unidad'] as String?;
    final result = label(value);
    return unit == null || unit.isEmpty ? result : '$result $unit';
  }

  static LatLng? _parseLocation(dynamic value) {
    if (value is! String || value.length < 42 || value.length.isOdd) {
      return null;
    }
    try {
      final bytes = Uint8List.fromList([
        for (var i = 0; i < value.length; i += 2)
          int.parse(value.substring(i, i + 2), radix: 16),
      ]);
      final data = ByteData.sublistView(bytes);
      final endian = bytes[0] == 1 ? Endian.little : Endian.big;
      final type = data.getUint32(1, endian);
      if ((type & 0xff) != 1) return null;
      final offset = (type & 0x20000000) == 0 ? 5 : 9;
      if (bytes.length < offset + 16) return null;
      final longitude = data.getFloat64(offset, endian);
      final latitude = data.getFloat64(offset + 8, endian);
      if (!longitude.isFinite ||
          !latitude.isFinite ||
          longitude.abs() > 180 ||
          latitude.abs() > 90) {
        return null;
      }
      return LatLng(latitude, longitude);
    } catch (_) {
      return null;
    }
  }
}
