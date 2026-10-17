import 'package:supabase_flutter/supabase_flutter.dart';

const catalogDescriptionMaxLength = 500;

String? normalizeCatalogDescription(String? description) {
  final normalized = description?.trim();
  if (normalized == null || normalized.isEmpty) return null;
  if (normalized.runes.length > catalogDescriptionMaxLength) {
    throw ArgumentError(
      'La descripción admite hasta $catalogDescriptionMaxLength caracteres.',
    );
  }
  return normalized;
}

enum CatalogKind { categories, types, attributes, aliases }

enum CatalogStatusFilter { all, active, inactive }

class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.name,
    required this.active,
    this.code,
    this.description,
    this.parent,
    this.dataType,
    this.isLegacyCategory = false,
    this.order,
  });

  final Object id;
  final String name;
  final bool active;
  final String? code;
  final String? description;
  final String? parent;
  final String? dataType;
  final bool isLegacyCategory;
  final int? order;
}

class CatalogPage {
  const CatalogPage({required this.entries, required this.hasNextPage});

  final List<CatalogEntry> entries;
  final bool hasNextPage;
}

class CatalogImpact {
  const CatalogImpact({
    required this.places,
    required this.proposals,
    this.types = 0,
    this.attributes = 0,
    this.suggestions = 0,
  });

  final int places;
  final int proposals;
  final int types;
  final int attributes;
  final int suggestions;

  bool canDelete(CatalogKind kind, CatalogEntry entry) {
    if (entry.isLegacyCategory || places != 0 || proposals != 0) {
      return false;
    }
    return switch (kind) {
      CatalogKind.types => !entry.active,
      CatalogKind.categories =>
        types == 0 && attributes == 0 && suggestions == 0,
      _ => false,
    };
  }
}

abstract class CatalogRepository {
  Future<CatalogPage> list({
    required CatalogKind kind,
    required CatalogStatusFilter status,
    required int page,
    String? search,
    int? categoryId,
  });

  Future<void> createCategory({required String name, String? description});

  Future<void> createType({
    required CatalogEntry category,
    required String name,
    String? description,
  });

  Future<void> save({
    required CatalogKind kind,
    required CatalogEntry entry,
    required String name,
    required String? description,
    required bool active,
  });

  Future<CatalogImpact> impact({
    required CatalogKind kind,
    required CatalogEntry entry,
  });

  Future<void> delete({required CatalogKind kind, required CatalogEntry entry});
}

class SupabaseCatalogRepository implements CatalogRepository {
  const SupabaseCatalogRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;
  static const typePageSize = 6;

  static String _table(CatalogKind kind) => switch (kind) {
    CatalogKind.categories => 'categorias',
    CatalogKind.types => 'tipos_sitio',
    CatalogKind.attributes => 'atributos_catalogo',
    CatalogKind.aliases => 'atributos_alias',
  };

  static String _nameColumn(CatalogKind kind) => switch (kind) {
    CatalogKind.categories => 'nombre',
    CatalogKind.types => 'etiqueta',
    CatalogKind.attributes => 'etiqueta',
    CatalogKind.aliases => 'alias',
  };

  static String _activeColumn(CatalogKind kind) =>
      kind == CatalogKind.categories ? 'activa' : 'activo';

  @override
  Future<CatalogPage> list({
    required CatalogKind kind,
    required CatalogStatusFilter status,
    required int page,
    String? search,
    int? categoryId,
  }) async {
    if (page < 0) throw ArgumentError.value(page, 'page');
    final table = _table(kind);
    final nameColumn = _nameColumn(kind);
    final activeColumn = _activeColumn(kind);
    var query = client.from(table).select();
    if (categoryId != null) {
      if (kind != CatalogKind.types) {
        throw ArgumentError('categoryId solo se usa con tipos.');
      }
      query = query.eq('id_categoria', categoryId);
    }
    if (status != CatalogStatusFilter.all) {
      query = query.eq(activeColumn, status == CatalogStatusFilter.active);
    }
    final trimmed = search?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      final escaped = trimmed
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      query = query.ilike(nameColumn, '%$escaped%');
    }
    final limit = kind == CatalogKind.types ? typePageSize : pageSize;
    final offset = page * limit;
    final rows =
        await (kind == CatalogKind.types
                ? query.order('orden', ascending: true)
                : query)
            .order(nameColumn, ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + limit);
    final visible = rows.take(limit).toList();
    final parents = await _parents(kind, visible);
    return CatalogPage(
      entries: [for (final row in visible) _entry(kind, row, parents)],
      hasNextPage: rows.length > limit,
    );
  }

  Future<Map<String, String>> _parents(
    CatalogKind kind,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return {};
    if (kind == CatalogKind.types) {
      final ids = <int>{for (final row in rows) row['id_categoria'] as int};
      final categories = await client
          .from('categorias')
          .select('id,nombre')
          .inFilter('id', ids.toList());
      return {
        for (final row in categories) '${row['id']}': row['nombre'] as String,
      };
    }
    if (kind == CatalogKind.aliases) {
      final ids = <String>{
        for (final row in rows) row['id_atributo'] as String,
      };
      final attributes = await client
          .from('atributos_catalogo')
          .select('id,etiqueta')
          .inFilter('id', ids.toList());
      return {
        for (final row in attributes)
          row['id'] as String: row['etiqueta'] as String,
      };
    }
    return {};
  }

  CatalogEntry _entry(
    CatalogKind kind,
    Map<String, dynamic> row,
    Map<String, String> parents,
  ) => CatalogEntry(
    id: row['id'] as Object,
    name: row[_nameColumn(kind)] as String,
    active: row[_activeColumn(kind)] as bool,
    code: row['codigo'] as String?,
    description: row['descripcion'] as String?,
    parent: switch (kind) {
      CatalogKind.types => parents['${row['id_categoria']}'],
      CatalogKind.aliases => parents[row['id_atributo']],
      _ => null,
    },
    dataType: row['tipo_dato'] as String?,
    isLegacyCategory: kind == CatalogKind.categories && row['codigo'] == null,
    order: row['orden'] as int?,
  );

  @override
  Future<void> createCategory({
    required String name,
    String? description,
  }) async {
    final normalizedName = name.trim();
    final normalizedDescription = normalizeCatalogDescription(description);
    if (normalizedName.length < 2 || normalizedName.length > 120) {
      throw ArgumentError('El nombre debe tener entre 2 y 120 caracteres.');
    }
    await client.from('categorias').insert({
      'nombre': normalizedName,
      'descripcion': normalizedDescription,
      'activa': true,
    });
  }

  @override
  Future<void> createType({
    required CatalogEntry category,
    required String name,
    String? description,
  }) async {
    final prefix = category.code;
    final normalizedName = name.trim();
    final normalizedDescription = normalizeCatalogDescription(description);
    if (category.isLegacyCategory || prefix == null) {
      throw ArgumentError('Esta categoría no admite tipos nuevos.');
    }
    if (!category.active) {
      throw ArgumentError('Active la categoría antes de crear un tipo.');
    }
    if (normalizedName.length < 2 || normalizedName.length > 100) {
      throw ArgumentError('La etiqueta debe tener entre 2 y 100 caracteres.');
    }
    await client.from('tipos_sitio').insert({
      'id_categoria': category.id,
      'etiqueta': normalizedName,
      'descripcion': normalizedDescription,
      'activo': true,
    });
  }

  @override
  Future<void> save({
    required CatalogKind kind,
    required CatalogEntry entry,
    required String name,
    required String? description,
    required bool active,
  }) async {
    if (entry.isLegacyCategory) {
      throw StateError('Esta categoría histórica se conserva sin cambios.');
    }
    final trimmed = name.trim();
    final normalizedDescription = normalizeCatalogDescription(description);
    final maxLength = kind == CatalogKind.types ? 100 : 120;
    if (trimmed.length < 2 || trimmed.length > maxLength) {
      throw ArgumentError(
        'El nombre debe tener entre 2 y $maxLength caracteres.',
      );
    }
    final changes = <String, dynamic>{
      _nameColumn(kind): trimmed,
      _activeColumn(kind): active,
      if (kind != CatalogKind.aliases) 'descripcion': normalizedDescription,
    };
    await client
        .from(_table(kind))
        .update(changes)
        .eq('id', entry.id)
        .select('id')
        .single();
  }

  @override
  Future<CatalogImpact> impact({
    required CatalogKind kind,
    required CatalogEntry entry,
  }) async {
    if (kind == CatalogKind.types) {
      final code = entry.code;
      if (code == null) throw ArgumentError('El tipo no tiene código.');
      final counts = await Future.wait<int>([
        client.from('lugares_tipos').count().eq('id_tipo', entry.id),
        client.from('propuestas_lugares').count().contains('tipos_codigos', [
          code,
        ]),
      ]);
      return CatalogImpact(places: counts[0], proposals: counts[1]);
    }
    if (kind != CatalogKind.categories) {
      throw ArgumentError(
        'El impacto solo se consulta para categorías y tipos.',
      );
    }
    final counts = await Future.wait<int>([
      client.from('lugares_turisticos').count().eq('id_categoria', entry.id),
      client.from('propuestas_lugares').count().eq('id_categoria', entry.id),
      client.from('tipos_sitio').count().eq('id_categoria', entry.id),
      client.from('atributos_categorias').count().eq('id_categoria', entry.id),
      client.from('sugerencias_atributos').count().eq('id_categoria', entry.id),
    ]);
    return CatalogImpact(
      places: counts[0],
      proposals: counts[1],
      types: counts[2],
      attributes: counts[3],
      suggestions: counts[4],
    );
  }

  @override
  Future<void> delete({
    required CatalogKind kind,
    required CatalogEntry entry,
  }) async {
    if (kind != CatalogKind.categories && kind != CatalogKind.types) {
      throw ArgumentError('Solo se pueden eliminar categorías y tipos.');
    }
    if (entry.isLegacyCategory || (kind == CatalogKind.types && entry.active)) {
      throw StateError('Esta definición no se puede eliminar.');
    }
    final deleted = await client
        .from(_table(kind))
        .delete()
        .eq('id', entry.id)
        .select('id');
    if (deleted.isEmpty) {
      throw StateError(
        'No se eliminó la definición. Revisa su estado y sus usos.',
      );
    }
  }
}
