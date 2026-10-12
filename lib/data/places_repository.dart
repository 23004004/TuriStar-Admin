import 'package:supabase_flutter/supabase_flutter.dart';

enum PlacePublicationFilter { all, published, unpublished }

class ManagedPlace {
  const ManagedPlace({
    required this.id,
    required this.name,
    required this.category,
    required this.published,
    this.description,
    this.department,
    this.municipality,
    this.publishedAt,
  });

  final String id;
  final String name;
  final String category;
  final bool published;
  final String? description;
  final String? department;
  final String? municipality;
  final DateTime? publishedAt;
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
  const ManagedPlaceDetail({required this.place, required this.history});

  final ManagedPlace place;
  final List<PlacePublicationEvent> history;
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
}

class SupabasePlacesRepository implements PlacesRepository {
  const SupabasePlacesRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;
  static const _placeColumns =
      'id,nombre,id_categoria,descripcion_breve,departamento,municipio,publicado,publicado_en';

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
        .select(_placeColumns)
        .eq('id', id)
        .single();
    final categories = await _categoriesFor([row]);
    if (!includeHistory) {
      return ManagedPlaceDetail(
        place: _placeFrom(row, categories),
        history: const [],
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
    category: categories[row['id_categoria']] ?? 'Categoría sin nombre',
    published: row['publicado'] as bool,
    description: row['descripcion_breve'] as String?,
    department: row['departamento'] as String?,
    municipality: row['municipio'] as String?,
    publishedAt: DateTime.tryParse(row['publicado_en'] as String? ?? ''),
  );
}
