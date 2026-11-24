import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/admission/place_admission.dart';
import 'package:turistar_admin/recognition/reference_view.dart';

enum PlacePublicationFilter { all, published, unpublished }

class PlaceImage {
  const PlaceImage({
    required this.storagePath,
    this.order = 1,
    this.description,
  });

  final String storagePath;
  final int order;
  final String? description;
}

class PlaceCategory {
  const PlaceCategory({
    required this.id,
    required this.name,
    this.hasAdmission = false,
  });
  final int id;
  final String name;
  final bool hasAdmission;
}

typedef AdmissionUpdate = ({
  Map<String, dynamic> originalDetails,
  Map<String, dynamic> values,
});

Map<String, dynamic> placeExtraValues(Map<String, dynamic> details) {
  final values = details['values'];
  if (values is Map<String, dynamic>) return values;
  return {...details}..remove('schema_version')..remove('values');
}

class PlaceDepartment {
  const PlaceDepartment({required this.code, required this.name});
  final String code;
  final String name;
}

class ManagedPlace {
  const ManagedPlace({
    required this.id,
    required this.name,
    required this.category,
    required this.published,
    this.categoryId,
    this.description,
    this.department,
    this.departmentCode,
    this.municipality,
    this.publishedAt,
    this.requiresGpsVerification = false,
    this.gpsRadiusMeters = 300,
    this.requiresQrVerification = false,
    this.expectedQrCode,
    this.requiresPhotoVerification = false,
    this.requiresNfcVerification = false,
    this.expectedNfcCode,
    this.badgeIcon,
    this.badgeTitle,
    this.extraDetails = const {'schema_version': 1, 'values': <String, dynamic>{}},
  });

  final String id;
  final String name;
  final int? categoryId;
  final String category;
  final bool published;
  final String? description;
  final String? department;
  final String? departmentCode;
  final String? municipality;
  final DateTime? publishedAt;

  // Validaciones requeridas para confirmar visita
  final bool requiresGpsVerification;
  final int? gpsRadiusMeters;
  final bool requiresQrVerification;
  final String? expectedQrCode;
  final bool requiresPhotoVerification;
  final bool requiresNfcVerification;
  final String? expectedNfcCode;
  final String? badgeIcon;
  final String? badgeTitle;
  final Map<String, dynamic> extraDetails;
}

class ManagedPlacesPage {
  const ManagedPlacesPage({required this.places, required this.hasNextPage});

  final List<ManagedPlace> places;
  final bool hasNextPage;
}

class PlacePublicationEvent {
  const PlacePublicationEvent({
    required this.published,
    required this.reason,
    required this.createdAt,
    required this.actor,
  });

  final bool published;
  final String reason;
  final DateTime createdAt;
  final String actor;
}

/// Similitud mínima por defecto para aceptar un objeto (escala de embeddings).
const double defaultRecognitionTolerance = 0.70;

class PlaceChallengeItem {
  const PlaceChallengeItem({
    this.id,
    required this.placeId,
    required this.title,
    this.description = '',
    this.hint,
    this.referencePhotoPath,
    this.referenceViews = const [],
    this.tolerance = defaultRecognitionTolerance,
    this.order = 1,
    this.isAr = true,
    this.isActive = true,
  });

  final String? id;
  final String placeId;
  final String title;
  final String description;
  final String? hint;

  /// Miniatura principal (primera vista) o foto única del formato anterior.
  final String? referencePhotoPath;

  /// Vistas de referencia multivista (miniatura + vector de características).
  final List<ReferenceView> referenceViews;
  final double tolerance;
  final int order;
  final bool isAr;
  final bool isActive;
}

class PlaceArMarkerItem {
  const PlaceArMarkerItem({
    this.id,
    required this.placeId,
    required this.title,
    required this.description,
    required this.referencePhotoPath,
    this.referenceViews = const [],
    this.audioPath,
    this.tolerance = defaultRecognitionTolerance,
    this.iconName = 'view_in_ar',
    this.order = 1,
    this.isActive = true,
  });

  final String? id;
  final String placeId;
  final String title;
  final String description;
  final String referencePhotoPath;

  /// Vistas de referencia multivista (miniatura + vector de características).
  final List<ReferenceView> referenceViews;
  final String? audioPath;
  final double tolerance;
  final String iconName;
  final int order;
  final bool isActive;
}

class ManagedPlaceDetail {
  const ManagedPlaceDetail({
    required this.place,
    required this.history,
    this.images = const [],
    this.challenges = const [],
    this.arMarkers = const [],
  });

  final ManagedPlace place;
  final List<PlacePublicationEvent> history;
  final List<PlaceImage> images;
  final List<PlaceChallengeItem> challenges;
  final List<PlaceArMarkerItem> arMarkers;
}

abstract class PlacesRepository {
  Future<ManagedPlacesPage> list({
    required int page,
    required PlacePublicationFilter filter,
    String? search,
  });

  Future<ManagedPlaceDetail> detail(String id, {required bool includeHistory});

  Future<void> setPublished(
    String id, {
    required bool published,
    required String reason,
  });

  Future<List<PlaceCategory>> loadCategories();

  Future<List<PlaceDepartment>> loadDepartments();

  Future<Uint8List> downloadImage(String path);

  Future<String> uploadImage(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  });

  Future<List<PlaceChallengeItem>> loadChallenges(String placeId) async => const [];

  Future<List<PlaceArMarkerItem>> loadArMarkers(String placeId) async => const [];

  Future<String> uploadChallengePhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'desafios/$placeId/${fileName ?? "desafio.jpg"}';

  Future<String> uploadArMarkerPhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'marcadores_ar/$placeId/${fileName ?? "marcador.jpg"}';

  Future<String> uploadArAudio(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'audios_ar/$placeId/${fileName ?? "audioguia.mp3"}';

  Future<void> saveChallenge(PlaceChallengeItem challenge) async {}

  /// Borra archivos del bucket (miniaturas de vistas descartadas).
  Future<void> deleteStorageFiles(List<String> paths) async {}

  Future<void> deleteChallenge(String challengeId) async {}

  Future<void> saveArMarker(PlaceArMarkerItem marker) async {}

  Future<void> deleteArMarker(String markerId) async {}

  Future<void> updatePlace({
    required String id,
    required String name,
    required int categoryId,
    String? description,
    String? department,
    String? departmentCode,
    String? municipality,
    required bool requiresGpsVerification,
    int? gpsRadiusMeters,
    required bool requiresQrVerification,
    String? expectedQrCode,
    required bool requiresPhotoVerification,
    required bool requiresNfcVerification,
    String? expectedNfcCode,
    String? badgeIcon,
    String? badgeTitle,
    List<PlaceImage>? images,
    AdmissionUpdate? admission,
  });
}

class SupabasePlacesRepository implements PlacesRepository {
  const SupabasePlacesRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;
  static const _placeColumns =
      'id,nombre,id_categoria,descripcion_breve,departamento,municipio,publicado,publicado_en';
  static const _detailColumns =
      'id,nombre,id_categoria,descripcion_breve,departamento,municipio,publicado,publicado_en,codigo_departamento,requiere_verificacion_gps,radio_metros_gps,requiere_verificacion_foto,requiere_verificacion_qr,codigo_qr_esperado,requiere_verificacion_nfc,codigo_nfc_esperado,icono_insignia,titulo_insignia,detalles_extra';

  @override
  Future<ManagedPlacesPage> list({
    required int page,
    required PlacePublicationFilter filter,
    String? search,
  }) async {
    if (page < 0) throw ArgumentError.value(page, 'page');
    var query = client.from('lugares_turisticos').select(_placeColumns);
    if (filter != PlacePublicationFilter.all) {
      query = query.eq('publicado', filter == PlacePublicationFilter.published);
    }
    final trimmed = search?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      final escaped = trimmed
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      query = query.ilike('nombre', '%$escaped%');
    }
    final offset = page * pageSize;
    final rows = await query
        .order('nombre', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + pageSize);
    final visibleRows = rows.take(pageSize).toList();
    final categories = await _categoriesFor(visibleRows);
    return ManagedPlacesPage(
      places: [for (final row in visibleRows) _placeFrom(row, categories)],
      hasNextPage: rows.length > pageSize,
    );
  }

  @override
  Future<ManagedPlaceDetail> detail(
    String id, {
    required bool includeHistory,
  }) async {
    final row = await client
        .from('lugares_turisticos')
        .select(_detailColumns)
        .eq('id', id)
        .single();
    final categories = await _categoriesFor([row]);

    List<PlaceImage> images = const [];
    try {
      final imageRows = await client
          .from('lugares_imagenes')
          .select('ruta_storage,orden,descripcion')
          .eq('id_lugar', id)
          .order('orden');
      images = [
        for (final img in imageRows)
          PlaceImage(
            storagePath: img['ruta_storage'] as String,
            order: (img['orden'] as num?)?.toInt() ?? 1,
            description: img['descripcion'] as String?,
          ),
      ];
    } catch (_) {
      // Continuar si lugares_imagenes no está configurada o en ambiente de pruebas
    }

    List<PlaceChallengeItem> challenges = const [];
    List<PlaceArMarkerItem> arMarkers = const [];
    try {
      challenges = await loadChallenges(id);
      arMarkers = await loadArMarkers(id);
    } catch (_) {}

    if (!includeHistory) {
      return ManagedPlaceDetail(
        place: _placeFrom(row, categories),
        history: const [],
        images: images,
        challenges: challenges,
        arMarkers: arMarkers,
      );
    }
    final historyRows = await client
        .from('lugares_publicacion_historial')
        .select('actor_id,publicado_nuevo,motivo,creado_en')
        .eq('id_lugar', id)
        .order('creado_en', ascending: false);
    final actorIds = <String>{
      for (final event in historyRows) event['actor_id'] as String,
    };
    final actors = actorIds.isEmpty
        ? <Map<String, dynamic>>[]
        : await client
              .from('perfiles')
              .select('id,nombre_completo,email')
              .inFilter('id', actorIds.toList());
    final actorNames = {
      for (final actor in actors)
        actor['id'] as String:
            ((actor['nombre_completo'] as String?)?.trim().isNotEmpty == true
            ? actor['nombre_completo'] as String
            : (actor['email'] as String?) ?? 'Administrador'),
    };
    return ManagedPlaceDetail(
      place: _placeFrom(row, categories),
      history: [
        for (final event in historyRows)
          PlacePublicationEvent(
            published: event['publicado_nuevo'] as bool,
            reason: event['motivo'] as String,
            createdAt: DateTime.parse(event['creado_en'] as String),
            actor: actorNames[event['actor_id']] ?? 'Administrador',
          ),
      ],
      images: images,
      challenges: challenges,
      arMarkers: arMarkers,
    );
  }

  @override
  Future<void> setPublished(
    String id, {
    required bool published,
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.length < 10) {
      throw ArgumentError.value(
        reason,
        'reason',
        'El motivo debe tener al menos 10 caracteres.',
      );
    }
    await client.rpc(
      'establecer_publicacion_lugar',
      params: {'p_lugar_id': id, 'p_publicado': published, 'p_motivo': trimmed},
    );
  }

  @override
  Future<List<PlaceCategory>> loadCategories() async {
    final rows = await client
        .from('categorias')
        .select('id,nombre,atributos_categorias(atributos_catalogo(codigo,tipo_dato,activo))')
        .eq('activa', true)
        .order('id', ascending: true);
    return [
      for (final row in rows)
        PlaceCategory(
          id: row['id'] as int,
          name: row['nombre'] as String,
          hasAdmission: _hasAdmission(row['atributos_categorias']),
        ),
    ];
  }

  bool _hasAdmission(Object? links) {
    if (links is! List) return false;
    final attributes = [
      for (final link in links.whereType<Map>())
        if (link['atributos_catalogo'] case final Map attribute)
          if (attribute['activo'] == true) attribute,
    ];
    return attributes.any((attribute) => attribute['codigo'] == admissionTypeKey) &&
        attributes.any((attribute) =>
            attribute['codigo'] == admissionScheduleKey &&
            attribute['tipo_dato'] == 'tarifario');
  }

  @override
  Future<List<PlaceDepartment>> loadDepartments() async {
    final rows = await client
        .from('departamentos')
        .select('codigo,nombre')
        .order('nombre', ascending: true);
    return [
      for (final row in rows)
        PlaceDepartment(
          code: row['codigo'] as String,
          name: row['nombre'] as String,
        ),
    ];
  }

  @override
  Future<Uint8List> downloadImage(String path) =>
      client.storage.from('propuestas_lugares').download(path);

  @override
  Future<String> uploadImage(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('Inicia sesión para subir la imagen.');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = '$userId/$placeId/lugar_$stamp.jpg';
    await client.storage.from('propuestas_lugares').uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(contentType: 'image/jpeg'),
    );
    return path;
  }

  @override
  Future<List<PlaceChallengeItem>> loadChallenges(String placeId) async {
    try {
      final rows = await client
          .from('lugares_desafios_fotos')
          .select('*')
          .eq('id_lugar', placeId)
          .order('orden', ascending: true);
      return [
        for (final row in rows)
          PlaceChallengeItem(
            id: row['id']?.toString(),
            placeId: (row['id_lugar'] ?? placeId).toString(),
            title: row['titulo'] as String? ?? 'Desafío de visita',
            description: row['descripcion'] as String? ?? '',
            hint: row['pista'] as String?,
            referencePhotoPath: (row['foto_referencia_url'] ?? row['foto_url']) as String?,
            referenceViews: ReferenceView.listFrom(row['vistas_referencia']),
            tolerance: (row['tolerancia_coincidencia'] as num?)?.toDouble() ??
                defaultRecognitionTolerance,
            order: (row['orden'] as num?)?.toInt() ?? 1,
            isAr: row['es_ar'] as bool? ?? true,
            isActive: row['activo'] as bool? ?? true,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<PlaceArMarkerItem>> loadArMarkers(String placeId) async {
    try {
      final rows = await client
          .from('lugares_marcadores_ar')
          .select('*')
          .eq('id_lugar', placeId)
          .order('orden', ascending: true);
      return [
        for (final row in rows)
          PlaceArMarkerItem(
            id: row['id']?.toString(),
            placeId: (row['id_lugar'] ?? placeId).toString(),
            title: row['titulo'] as String? ?? 'Marcador AR',
            description: row['descripcion'] as String? ?? '',
            referencePhotoPath: row['foto_referencia_url'] as String? ?? '',
            referenceViews: ReferenceView.listFrom(row['vistas_referencia']),
            audioPath: row['audio_url'] as String?,
            tolerance: (row['tolerancia_coincidencia'] as num?)?.toDouble() ??
                defaultRecognitionTolerance,
            iconName: row['icono'] as String? ?? 'view_in_ar',
            order: (row['orden'] as num?)?.toInt() ?? 1,
            isActive: row['activo'] as bool? ?? true,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<String> uploadChallengePhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async {
    final name = fileName ?? 'desafio_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final path = 'desafios/$placeId/$name';
    await client.storage.from('propuestas_lugares').uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(
        contentType: 'image/jpeg',
        upsert: true,
      ),
    );
    return path;
  }

  @override
  Future<String> uploadArMarkerPhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async {
    final name = fileName ?? 'marcador_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final path = 'marcadores_ar/$placeId/$name';
    await client.storage.from('propuestas_lugares').uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(
        contentType: 'image/jpeg',
        upsert: true,
      ),
    );
    return path;
  }

  @override
  Future<String> uploadArAudio(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async {
    final name = fileName ?? 'audioguia_${DateTime.now().microsecondsSinceEpoch}.mp3';
    final path = 'audios_ar/$placeId/$name';
    await client.storage.from('propuestas_lugares').uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(
        contentType: 'audio/mpeg',
        upsert: true,
      ),
    );
    return path;
  }

  @override
  Future<void> saveChallenge(PlaceChallengeItem challenge) async {
    final data = <String, dynamic>{
      'id_lugar': challenge.placeId,
      'titulo': challenge.title.trim(),
      'descripcion': challenge.description.trim(),
      'pista': challenge.hint?.trim().isEmpty == true ? null : challenge.hint?.trim(),
      'foto_referencia_url': challenge.referencePhotoPath,
      'vistas_referencia': ReferenceView.listToJson(challenge.referenceViews),
      'modelo_reconocimiento':
          challenge.referenceViews.isEmpty ? null : kRecognitionModelId,
      'es_ar': challenge.isAr,
      'tolerancia_coincidencia': challenge.tolerance,
      'orden': challenge.order,
      'activo': challenge.isActive,
      'es_desafio_visita': true,
    };
    if (challenge.id != null && challenge.id!.isNotEmpty) {
      await client
          .from('lugares_desafios_fotos')
          .update(data)
          .eq('id', challenge.id!);
    } else {
      await client.from('lugares_desafios_fotos').insert(data);
    }
  }

  @override
  Future<void> deleteStorageFiles(List<String> paths) async {
    final clean = [
      for (final p in paths)
        if (p.trim().isNotEmpty && !p.startsWith('http')) p.trim(),
    ];
    if (clean.isEmpty) return;
    try {
      await client.storage.from('propuestas_lugares').remove(clean);
    } catch (_) {
      // Limpieza opcional: si falla, solo quedan archivos huérfanos.
    }
  }

  @override
  Future<void> deleteChallenge(String challengeId) async {
    await client.from('lugares_desafios_fotos').delete().eq('id', challengeId);
  }

  @override
  Future<void> saveArMarker(PlaceArMarkerItem marker) async {
    final data = <String, dynamic>{
      'id_lugar': marker.placeId,
      'titulo': marker.title.trim(),
      'descripcion': marker.description.trim(),
      'foto_referencia_url': marker.referencePhotoPath,
      'vistas_referencia': ReferenceView.listToJson(marker.referenceViews),
      'modelo_reconocimiento':
          marker.referenceViews.isEmpty ? null : kRecognitionModelId,
      'audio_url': marker.audioPath?.trim().isEmpty == true ? null : marker.audioPath?.trim(),
      'tolerancia_coincidencia': marker.tolerance,
      'icono': marker.iconName,
      'orden': marker.order,
      'activo': marker.isActive,
      'actualizado_en': DateTime.now().toIso8601String(),
    };
    if (marker.id != null && marker.id!.isNotEmpty) {
      await client
          .from('lugares_marcadores_ar')
          .update(data)
          .eq('id', marker.id!);
    } else {
      await client.from('lugares_marcadores_ar').insert(data);
    }
  }

  @override
  Future<void> deleteArMarker(String markerId) async {
    await client.from('lugares_marcadores_ar').delete().eq('id', markerId);
  }

  @override
  Future<void> updatePlace({
    required String id,
    required String name,
    required int categoryId,
    String? description,
    String? department,
    String? departmentCode,
    String? municipality,
    required bool requiresGpsVerification,
    int? gpsRadiusMeters,
    required bool requiresQrVerification,
    String? expectedQrCode,
    required bool requiresPhotoVerification,
    required bool requiresNfcVerification,
    String? expectedNfcCode,
    String? badgeIcon,
    String? badgeTitle,
    List<PlaceImage>? images,
    AdmissionUpdate? admission,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.length < 2 || trimmedName.length > 120) {
      throw ArgumentError('El nombre debe tener entre 2 y 120 caracteres.');
    }
    final changes = <String, dynamic>{
      'nombre': trimmedName,
      'id_categoria': categoryId,
      'descripcion_breve': description?.trim().isEmpty == true
          ? null
          : description?.trim(),
      'departamento': department?.trim().isEmpty == true
          ? null
          : department?.trim(),
      'codigo_departamento': departmentCode?.trim().isEmpty == true
          ? null
          : departmentCode?.trim(),
      'municipio': municipality?.trim().isEmpty == true
          ? null
          : municipality?.trim(),
      'requiere_verificacion_gps': requiresGpsVerification,
      'radio_metros_gps': requiresGpsVerification
          ? (gpsRadiusMeters ?? 300)
          : null,
      'requiere_verificacion_qr': requiresQrVerification,
      'codigo_qr_esperado': requiresQrVerification
          ? (expectedQrCode?.trim().isNotEmpty == true
              ? expectedQrCode!.trim()
              : 'TURISTAR_QR_$id')
          : null,
      'requiere_verificacion_foto': requiresPhotoVerification,
      'requiere_verificacion_nfc': requiresNfcVerification,
      'codigo_nfc_esperado': requiresNfcVerification
          ? (expectedNfcCode?.trim().isNotEmpty == true
              ? expectedNfcCode!.trim()
              : 'TURISTAR_NFC_$id')
          : null,
      'icono_insignia': badgeIcon?.trim().isEmpty == true
          ? null
          : badgeIcon?.trim(),
      'titulo_insignia': badgeTitle?.trim().isEmpty == true
          ? null
          : badgeTitle?.trim(),
    };

    if (admission == null) {
      await client.from('lugares_turisticos').update(changes)
          .eq('id', id).select('id').single();
    } else {
      final original = admission.originalDetails;
      final values = {...placeExtraValues(original)}
        ..remove(admissionTypeKey)
        ..remove(admissionScheduleKey)
        ..addAll(admission.values);
      final updated = {
        if (original['values'] is Map<String, dynamic>) ...original,
        'schema_version': 1,
        'values': values,
      };
      final saved = await client.from('lugares_turisticos')
          .update({...changes, 'detalles_extra': updated})
          .eq('id', id)
          .eq('detalles_extra', jsonEncode(original)).select('id');
      if (saved.isEmpty) {
        // Retry after a partial save is safe if the same details already exist.
        final retried = await client.from('lugares_turisticos').update(changes)
            .eq('id', id)
            .eq('detalles_extra', jsonEncode(updated)).select('id');
        if (retried.isEmpty) {
          throw StateError('Los datos del lugar cambiaron. Vuelve a abrir la ficha.');
        }
      }
    }

    if (images == null) return;
    if (images.isEmpty) {
      await client.from('lugares_imagenes').delete().eq('id_lugar', id).select();
      return;
    }

    // Cada referencia se actualiza en la misma escritura. Si el servidor la
    // rechaza, las referencias existentes permanecen.
    await client.from('lugares_imagenes').upsert([
      for (final image in images)
        {
          'id_lugar': id,
          'ruta_storage': image.storagePath,
          'orden': image.order,
          'descripcion': image.description,
        },
    ], onConflict: 'id_lugar,orden').select('orden');
  }

  Future<Map<int, String>> _categoriesFor(
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = <int>{for (final row in rows) row['id_categoria'] as int};
    if (ids.isEmpty) return {};
    final categoryRows = await client
        .from('categorias')
        .select('id,nombre')
        .inFilter('id', ids.toList());
    return {
      for (final row in categoryRows) row['id'] as int: row['nombre'] as String,
    };
  }

  ManagedPlace _placeFrom(
    Map<String, dynamic> row,
    Map<int, String> categories,
  ) => ManagedPlace(
    id: row['id'] as String,
    name: row['nombre'] as String,
    categoryId: row['id_categoria'] as int?,
    category: categories[row['id_categoria']] ?? 'Categoría sin nombre',
    published: row['publicado'] as bool,
    description: row['descripcion_breve'] as String?,
    department: row['departamento'] as String?,
    departmentCode: row['codigo_departamento'] as String?,
    municipality: row['municipio'] as String?,
    publishedAt: DateTime.tryParse(row['publicado_en'] as String? ?? ''),
    requiresGpsVerification:
        row['requiere_verificacion_gps'] as bool? ?? false,
    gpsRadiusMeters: (row['radio_metros_gps'] as num?)?.toInt(),
    requiresQrVerification: row['requiere_verificacion_qr'] as bool? ?? false,
    expectedQrCode: row['codigo_qr_esperado'] as String?,
    requiresPhotoVerification:
        row['requiere_verificacion_foto'] as bool? ?? false,
    requiresNfcVerification:
        row['requiere_verificacion_nfc'] as bool? ?? false,
    expectedNfcCode: row['codigo_nfc_esperado'] as String?,
    badgeIcon: row['icono_insignia'] as String?,
    badgeTitle: row['titulo_insignia'] as String?,
    extraDetails: (row['detalles_extra'] as Map<String, dynamic>?) ??
        const {'schema_version': 1, 'values': <String, dynamic>{}},
  );
}
