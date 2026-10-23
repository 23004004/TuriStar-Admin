import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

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
  const PlaceCategory({required this.id, required this.name});
  final int id;
  final String name;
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

class ManagedPlaceDetail {
  const ManagedPlaceDetail({
    required this.place,
    required this.history,
    this.images = const [],
  });

  final ManagedPlace place;
  final List<PlacePublicationEvent> history;
  final List<PlaceImage> images;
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
  });
}

class SupabasePlacesRepository implements PlacesRepository {
  const SupabasePlacesRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;
  static const _placeColumns =
      'id,nombre,id_categoria,descripcion_breve,departamento,municipio,publicado,publicado_en';
  static const _detailColumns =
      'id,nombre,id_categoria,descripcion_breve,departamento,municipio,publicado,publicado_en,codigo_departamento,requiere_verificacion_gps,radio_metros_gps,requiere_verificacion_foto,requiere_verificacion_qr,codigo_qr_esperado,requiere_verificacion_nfc,codigo_nfc_esperado,icono_insignia,titulo_insignia';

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

    if (!includeHistory) {
      return ManagedPlaceDetail(
        place: _placeFrom(row, categories),
        history: const [],
        images: images,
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
        .select('id,nombre')
        .eq('activa', true)
        .order('id', ascending: true);
    return [
      for (final row in rows)
        PlaceCategory(
          id: row['id'] as int,
          name: row['nombre'] as String,
        ),
    ];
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
    final name =
        fileName ?? 'lugar_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final path = userId != null
        ? '$userId/$placeId/$name'
        : 'lugares/$placeId/$name';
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

    await client.from('lugares_turisticos').update(changes).eq('id', id);

    if (images != null) {
      try {
        await client.from('lugares_imagenes').delete().eq('id_lugar', id);
        if (images.isNotEmpty) {
          await client.from('lugares_imagenes').insert([
            for (var i = 0; i < images.length; i++)
              {
                'id_lugar': id,
                'ruta_storage': images[i].storagePath,
                'orden': i + 1,
                'descripcion': images[i].description,
              },
          ]);
        }
      } catch (_) {
        // En caso de políticas RLS específicas en imagenes
      }
    }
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
  );
}
