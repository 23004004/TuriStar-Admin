import 'package:supabase_flutter/supabase_flutter.dart';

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
  });

  final Object id;
  final String name;
  final bool active;
  final String? code;
  final String? description;
  final String? parent;
  final String? dataType;
  final bool isLegacyCategory;
}

class CatalogPage {
  const CatalogPage({required this.entries, required this.hasNextPage});

  final List<CatalogEntry> entries;
  final bool hasNextPage;
}

abstract class CatalogRepository {
  Future<CatalogPage> list({
    required CatalogKind kind,
    required CatalogStatusFilter status,
    required int page,
    String? search,
  });

  Future<void> save({
    required CatalogKind kind,
    required CatalogEntry entry,
    required String name,
    required String? description,
    required bool active,
  });
}

class SupabaseCatalogRepository implements CatalogRepository {
  const SupabaseCatalogRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;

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
  }) async {
    if (page < 0) throw ArgumentError.value(page, 'page');
    final table = _table(kind);
    final nameColumn = _nameColumn(kind);
    final activeColumn = _activeColumn(kind);
    var query = client.from(table).select();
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
    final offset = page * pageSize;
    final rows = await query
        .order(nameColumn, ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + pageSize);
    final visible = rows.take(pageSize).toList();
    final parents = await _parents(kind, visible);
    return CatalogPage(
      entries: [for (final row in visible) _entry(kind, row, parents)],
      hasNextPage: rows.length > pageSize,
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
  );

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
    final maxLength = kind == CatalogKind.types ? 100 : 120;
    if (trimmed.length < 2 || trimmed.length > maxLength) {
      throw ArgumentError(
        'El nombre debe tener entre 2 y $maxLength caracteres.',
      );
    }
    final changes = <String, dynamic>{
      _nameColumn(kind): trimmed,
      _activeColumn(kind): active,
      if (kind != CatalogKind.aliases)
        'descripcion': description?.trim().isEmpty == true
            ? null
            : description?.trim(),
    };
    await client
        .from(_table(kind))
        .update(changes)
        .eq('id', entry.id)
        .select('id')
        .single();
  }
}
