import 'package:supabase_flutter/supabase_flutter.dart';

const attributeDataTypes = <String>[
  'texto',
  'entero',
  'decimal',
  'booleano',
  'opcion_unica',
  'opcion_multiple',
  'url',
  'horario',
];

class AttributeCategory {
  const AttributeCategory({required this.id, required this.name});
  final int id;
  final String name;
}

class AttributeDefinition {
  const AttributeDefinition({
    required this.id,
    required this.code,
    required this.label,
    required this.group,
    required this.dataType,
    required this.configuration,
    required this.active,
    required this.filterable,
    required this.featured,
    required this.order,
    required this.categoryIds,
    this.description,
    this.unit,
  });

  final String id;
  final String code;
  final String label;
  final String? description;
  final String group;
  final String dataType;
  final Map<String, dynamic> configuration;
  final String? unit;
  final bool active;
  final bool filterable;
  final bool featured;
  final int order;
  final List<int> categoryIds;
}

class AttributeInput {
  const AttributeInput({
    required this.code,
    required this.label,
    required this.group,
    required this.dataType,
    required this.configuration,
    required this.active,
    required this.filterable,
    required this.featured,
    required this.order,
    required this.categoryIds,
    this.description,
    this.unit,
  });

  final String code;
  final String label;
  final String? description;
  final String group;
  final String dataType;
  final Map<String, dynamic> configuration;
  final String? unit;
  final bool active;
  final bool filterable;
  final bool featured;
  final int order;
  final List<int> categoryIds;

  String? validate() {
    if (!RegExp(r'^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$').hasMatch(code)) {
      return 'El código debe tener formato grupo.nombre, en minúsculas.';
    }
    if (label.trim().length < 2 || label.trim().length > 120) {
      return 'La etiqueta debe tener entre 2 y 120 caracteres.';
    }
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(group)) {
      return 'El grupo debe usar letras minúsculas, números o guion bajo.';
    }
    if (code.split('.').first != group) {
      return 'El grupo debe coincidir con el inicio del código.';
    }
    if (!attributeDataTypes.contains(dataType)) {
      return 'El tipo de dato no está admitido.';
    }
    if (unit != null && unit!.trim().length > 40) {
      return 'La unidad supera 40 caracteres.';
    }
    if (order < 0) return 'El orden no puede ser negativo.';
    if (categoryIds.isEmpty) return 'Selecciona al menos una categoría.';
    if (categoryIds.any((id) => id <= 0) ||
        categoryIds.toSet().length != categoryIds.length) {
      return 'Las categorías seleccionadas no son válidas.';
    }

    final config = configuration;
    if (dataType == 'texto' || dataType == 'url') {
      final length = config['max_length'];
      if (config.length != 1 || length is! int || length < 1 || length > 2000) {
        return 'La longitud máxima debe ser un entero entre 1 y 2000.';
      }
    } else if (dataType == 'entero' || dataType == 'decimal') {
      if (config.keys.any((key) => key != 'min' && key != 'max')) {
        return 'Los límites numéricos no son válidos.';
      }
      final min = config['min'];
      final max = config['max'];
      if ((min != null && min is! num) ||
          (max != null && max is! num) ||
          (min is num && max is num && min > max) ||
          (dataType == 'entero' &&
              ((min is num && min != min.roundToDouble()) ||
                  (max is num && max != max.roundToDouble())))) {
        return 'Los límites numéricos no son válidos.';
      }
    } else if (dataType == 'opcion_unica' || dataType == 'opcion_multiple') {
      final options = config['opciones'];
      final labels = config['etiquetas'];
      if (config.length != 2 ||
          options is! List ||
          labels is! Map ||
          options.isEmpty ||
          options.toSet().length != options.length ||
          options.any(
            (option) =>
                option is! String ||
                !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(option),
          ) ||
          options.any(
            (option) =>
                labels[option] is! String ||
                (labels[option] as String).trim().length < 2,
          )) {
        return 'Cada opción necesita un código único y una etiqueta.';
      }
    } else if (dataType == 'horario') {
      final days = config['dias'];
      const allowed = {'lun', 'mar', 'mie', 'jue', 'vie', 'sab', 'dom'};
      if (config.length != 1 ||
          days is! List ||
          days.any((day) => !allowed.contains(day)) ||
          days.toSet().length != days.length) {
        return 'Los días del horario no son válidos.';
      }
    } else if (config.isNotEmpty) {
      return 'Una propiedad de sí o no no necesita configuración.';
    }
    return null;
  }
}

abstract class AttributeAdminRepository {
  Future<List<AttributeCategory>> categories();
  Future<AttributeDefinition> load(String id);
  Future<String> save(AttributeInput input, {String? id});
  Future<void> delete(String id);
}

class SupabaseAttributeAdminRepository implements AttributeAdminRepository {
  const SupabaseAttributeAdminRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<AttributeCategory>> categories() async {
    final rows = await client
        .from('categorias')
        .select('id,nombre,codigo')
        .eq('activa', true)
        .order('nombre');
    return [
      for (final row in rows)
        if (row['codigo'] != null)
          AttributeCategory(
            id: row['id'] as int,
            name: row['nombre'] as String,
          ),
    ];
  }

  @override
  Future<AttributeDefinition> load(String id) async {
    final row = await client
        .from('atributos_catalogo')
        .select(
          'id,codigo,etiqueta,descripcion,grupo,tipo_dato,configuracion,unidad,activo,filtrable,destacado,orden',
        )
        .eq('id', id)
        .single();
    final links = await client
        .from('atributos_categorias')
        .select('id_categoria')
        .eq('id_atributo', id);
    return AttributeDefinition(
      id: row['id'] as String,
      code: row['codigo'] as String,
      label: row['etiqueta'] as String,
      description: row['descripcion'] as String?,
      group: row['grupo'] as String,
      dataType: row['tipo_dato'] as String,
      configuration: Map<String, dynamic>.from(row['configuracion'] as Map),
      unit: row['unidad'] as String?,
      active: row['activo'] as bool,
      filterable: row['filtrable'] as bool,
      featured: row['destacado'] as bool,
      order: row['orden'] as int,
      categoryIds: [for (final link in links) link['id_categoria'] as int],
    );
  }

  @override
  Future<String> save(AttributeInput input, {String? id}) async {
    final error = input.validate();
    if (error != null) throw ArgumentError(error);
    final result = await client.rpc(
      'guardar_atributo_catalogo',
      params: {
        'p_id': id,
        'p_codigo': input.code,
        'p_etiqueta': input.label.trim(),
        'p_descripcion': input.description?.trim(),
        'p_grupo': input.group,
        'p_tipo_dato': input.dataType,
        'p_configuracion': input.configuration,
        'p_unidad': input.unit?.trim(),
        'p_activo': input.active,
        'p_filtrable': input.filterable,
        'p_destacado': input.featured,
        'p_orden': input.order,
        'p_categoria_ids': input.categoryIds,
      },
    );
    return result as String;
  }

  @override
  Future<void> delete(String id) async {
    await client.rpc('eliminar_atributo_catalogo', params: {'p_id': id});
  }
}
