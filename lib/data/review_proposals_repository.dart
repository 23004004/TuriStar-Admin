import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/admission/place_admission.dart';

class ReviewProposalSummary {
  const ReviewProposalSummary({
    required this.id,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.category,
    required this.authorId,
    this.assignedTo,
    this.previousReviewerId,
  });

  final String id;
  final String name;
  final String status;
  final DateTime createdAt;
  final String category;
  final String authorId;
  final String? assignedTo;
  final String? previousReviewerId;

  String? get responsibleId =>
      assignedTo ??
      (status == 'aprobada_publicada' || status == 'cambios_solicitados'
          ? previousReviewerId
          : null);
}

class ReviewStaffMember {
  const ReviewStaffMember({
    required this.id,
    required this.name,
    required this.role,
    required this.active,
  });
  final String id;
  final String name;
  final String role;
  final int active;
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
    this.actorId,
    this.reviewerId,
    this.previousReviewerId,
  });
  final String status;
  final DateTime createdAt;
  final String? reason;
  final String? actorId;
  final String? reviewerId;
  final String? previousReviewerId;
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
  static const assignmentCountPageSize = 500;
  static const maxAssignments = 3;
  static const activeAssignmentStatuses = [
    'pendiente_revision',
    'en_revision',
    'cambios_solicitados',
  ];

  String? get currentUserId => client.auth.currentUser?.id;

  Future<List<ReviewStaffMember>> reviewers() async {
    final profiles = await client.rpc('listar_personal_revision_lugares');
    final counts = <String, int>{};
    for (var offset = 0; ; offset += assignmentCountPageSize) {
      final activeRows = await client
          .from('propuestas_lugares')
          .select('id,asignado_a')
          .not('asignado_a', 'is', null)
          .inFilter('estado', activeAssignmentStatuses)
          .order('id', ascending: true)
          .range(offset, offset + assignmentCountPageSize - 1);
      for (final row in activeRows) {
        final id = row['asignado_a'] as String?;
        if (id != null) counts[id] = (counts[id] ?? 0) + 1;
      }
      if (activeRows.length < assignmentCountPageSize) break;
    }
    return [
      for (final row in profiles)
        ReviewStaffMember(
          id: row['id'] as String,
          name: row['nombre'] as String,
          role: row['rol'] == 'admin' ? 'Administrador' : 'Revisor',
          active: counts[row['id']] ?? 0,
        ),
    ];
  }

  Future<void> assign(String proposalId, {String? reviewerId}) async {
    await client.rpc(
      'asignar_propuesta_lugar',
      params: {'p_propuesta_id': proposalId, 'p_revisor_id': reviewerId},
    );
  }

  Future<void> unassign(String proposalId) async {
    await client.rpc(
      'desasignar_propuesta_lugar',
      params: {'p_propuesta_id': proposalId},
    );
  }

  Future<void> decide(
    String proposalId, {
    required String status,
    String? reason,
  }) async {
    await client.rpc(
      'revisar_propuesta_lugar',
      params: {
        'p_propuesta_id': proposalId,
        'p_estado': status,
        'p_motivo': reason?.trim(),
      },
    );
  }

  Future<List<ReviewProposalSummary>> list({
    String? status,
    String? assignedTo,
    bool unassigned = false,
    bool strictAssignment = false,
    int offset = 0,
  }) async {
    var query = client
        .from('propuestas_lugares')
        .select(
          'id,nombre,estado,creado_en,id_categoria,autor_id,asignado_a,ultimo_revisor_id',
        );
    if (status == null) {
      query = query.inFilter('estado', activeAssignmentStatuses);
    } else {
      query = query.eq('estado', status);
    }
    final responsibleColumn =
        status == 'aprobada_publicada' || status == 'cambios_solicitados'
        ? 'ultimo_revisor_id'
        : 'asignado_a';
    if (status == null && assignedTo != null && !strictAssignment) {
      query = query.or(
        'asignado_a.eq.$assignedTo,and(estado.eq.cambios_solicitados,ultimo_revisor_id.eq.$assignedTo)',
      );
    } else if (assignedTo != null) {
      query = query.eq(
        strictAssignment ? 'asignado_a' : responsibleColumn,
        assignedTo,
      );
    }
    if (status == null && unassigned && !strictAssignment) {
      query = query.or(
        'and(estado.neq.cambios_solicitados,asignado_a.is.null),and(estado.eq.cambios_solicitados,ultimo_revisor_id.is.null)',
      );
    } else if (unassigned) {
      query = query.isFilter(
        strictAssignment ? 'asignado_a' : responsibleColumn,
        null,
      );
    }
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
          authorId: row['autor_id'] as String,
          assignedTo: row['asignado_a'] as String?,
          previousReviewerId: row['ultimo_revisor_id'] as String?,
        ),
    ];
  }

  Future<ReviewProposalDetail> detail(String id) async {
    final row = await client
        .from('propuestas_lugares')
        .select(
          'id,nombre,estado,creado_en,id_categoria,autor_id,asignado_a,ultimo_revisor_id,descripcion_breve,departamento,municipio,coordenadas,tipos_codigos,detalles_extra,fuente',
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
        .select('estado_nuevo,motivo,actor_id,creado_en')
        .eq('propuesta_id', id)
        .order('creado_en');
    final assignmentRows = await client
        .from('propuestas_asignaciones')
        .select('revisor_anterior_id,revisor_nuevo_id,creado_en')
        .eq('propuesta_id', id)
        .order('creado_en');
    final history = <ReviewHistoryEntry>[
      for (final event in historyRows)
        ReviewHistoryEntry(
          status: event['estado_nuevo'] as String,
          createdAt: DateTime.parse(event['creado_en'] as String),
          reason: event['motivo'] as String?,
          actorId: event['actor_id'] as String?,
        ),
      for (final event in assignmentRows)
        ReviewHistoryEntry(
          status: 'asignacion',
          createdAt: DateTime.parse(event['creado_en'] as String),
          reviewerId: event['revisor_nuevo_id'] as String?,
          previousReviewerId: event['revisor_anterior_id'] as String?,
        ),
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return ReviewProposalDetail(
      summary: ReviewProposalSummary(
        id: id,
        name: row['nombre'] as String,
        status: row['estado'] as String,
        createdAt: DateTime.parse(row['creado_en'] as String),
        category: category,
        authorId: row['autor_id'] as String,
        assignedTo: row['asignado_a'] as String?,
        previousReviewerId: row['ultimo_revisor_id'] as String?,
      ),
      description: row['descripcion_breve'] as String,
      department: row['departamento'] as String,
      municipality: row['municipio'] as String?,
      source: row['fuente'] as String?,
      location: _parseLocation(row['coordenadas']),
      types: [for (final code in codes) typeLabels[code] ?? code],
      fields: [
        for (final entry in values.entries)
          if (entry.key != admissionScheduleKey)
          ReviewField(
            attributes[entry.key]?['etiqueta'] as String? ?? entry.key,
            _displayValue(entry.value, attributes[entry.key]),
          ),
        if (admissionScheduleText(values[admissionScheduleKey]) case final text?)
          ReviewField('Tarifas por visitante', text),
      ],
      imagePaths: [
        for (final image in imageRows) image['ruta_storage'] as String,
      ],
      history: history,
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
