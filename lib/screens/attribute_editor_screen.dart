import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/core/forms/numeric_input_format.dart';
import 'package:turistar_admin/data/attribute_admin_repository.dart';

class AttributeEditorScreen extends StatefulWidget {
  const AttributeEditorScreen({super.key, required this.repository, this.id});

  final AttributeAdminRepository repository;
  final String? id;

  @override
  State<AttributeEditorScreen> createState() => _AttributeEditorScreenState();
}

class _AttributeEditorScreenState extends State<AttributeEditorScreen> {
  final _scroll = ScrollController();
  final _code = TextEditingController();
  final _label = TextEditingController();
  final _description = TextEditingController();
  final _group = TextEditingController();
  final _unit = TextEditingController();
  final _order = TextEditingController(text: '0');
  final _maxLength = TextEditingController(text: '500');
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _options = TextEditingController();
  List<AttributeCategory> _categories = [];
  final Set<int> _selectedCategories = {};
  final Set<String> _days = {};
  String _dataType = 'texto';
  bool _active = false;
  bool _filterable = false;
  bool _featured = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _dayNames = <String, String>{
    'lun': 'Lun',
    'mar': 'Mar',
    'mie': 'Mié',
    'jue': 'Jue',
    'vie': 'Vie',
    'sab': 'Sáb',
    'dom': 'Dom',
  };

  NumericInputFormat get _numericLimits =>
      NumericInputFormat(decimal: _dataType == 'decimal', signed: true);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = await widget.repository.categories();
      final definition = widget.id == null
          ? null
          : await widget.repository.load(widget.id!);
      if (!mounted) return;
      if (definition != null) _fill(definition);
      setState(() {
        _categories = categories;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo cargar la definición.';
          _loading = false;
        });
      }
    }
  }

  void _fill(AttributeDefinition value) {
    _code.text = value.code;
    _label.text = value.label;
    _description.text = value.description ?? '';
    _group.text = value.group;
    _unit.text = value.unit ?? '';
    _order.text = '${value.order}';
    _dataType = value.dataType;
    _active = value.active;
    _filterable = value.filterable;
    _featured = value.featured;
    _selectedCategories.addAll(value.categoryIds);
    final config = value.configuration;
    _maxLength.text = '${config['max_length'] ?? 500}';
    _min.text = '${config['min'] ?? ''}';
    _max.text = '${config['max'] ?? ''}';
    final options = (config['opciones'] as List?)?.whereType<String>() ?? [];
    final labels = Map<String, dynamic>.from(config['etiquetas'] as Map? ?? {});
    _options.text = options
        .map((code) => '$code|${labels[code] ?? code}')
        .join('\n');
    _days.addAll((config['dias'] as List?)?.whereType<String>() ?? []);
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final controller in [
      _code,
      _label,
      _description,
      _group,
      _unit,
      _order,
      _maxLength,
      _min,
      _max,
      _options,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _configuration() {
    if (_dataType == 'texto' || _dataType == 'url') {
      final value = const NumericInputFormat().parse(_maxLength.text);
      if (value == null) {
        throw const FormatException('Indica una longitud máxima válida.');
      }
      return {'max_length': value};
    }
    if (_dataType == 'entero' || _dataType == 'decimal') {
      final result = <String, dynamic>{};
      for (final item in [(_min, 'min'), (_max, 'max')]) {
        final raw = item.$1.text.trim();
        if (raw.isEmpty) continue;
        final number = _numericLimits.parse(raw);
        if (number == null) {
          throw const FormatException('Los límites deben ser numéricos.');
        }
        result[item.$2] = number;
      }
      return result;
    }
    if (_dataType == 'opcion_unica' || _dataType == 'opcion_multiple') {
      final codes = <String>[];
      final labels = <String, String>{};
      for (final raw in _options.text.split('\n')) {
        if (raw.trim().isEmpty) continue;
        final parts = raw.split('|');
        if (parts.length != 2) {
          throw const FormatException(
            'Escribe cada opción como codigo|Etiqueta.',
          );
        }
        final code = parts[0].trim();
        codes.add(code);
        labels[code] = parts[1].trim();
      }
      return {'opciones': codes, 'etiquetas': labels};
    }
    if (_dataType == 'horario') {
      return {
        'dias': [
          for (final day in _dayNames.keys)
            if (_days.contains(day)) day,
        ],
      };
    }
    return {};
  }

  Future<void> _save() async {
    if (_saving) return;
    try {
      final order = int.tryParse(_order.text.trim());
      if (order == null) {
        throw const FormatException('El orden debe ser un entero.');
      }
      final input = AttributeInput(
        code: _code.text.trim(),
        label: _label.text.trim(),
        description: _description.text.trim(),
        group: _group.text.trim(),
        dataType: _dataType,
        configuration: _configuration(),
        unit: _unit.text.trim(),
        active: _active,
        filterable: _filterable,
        featured: _featured,
        order: order,
        categoryIds: _selectedCategories.toList()..sort(),
      );
      final validation = input.validate();
      if (validation != null) throw FormatException(validation);
      setState(() {
        _saving = true;
        _error = null;
      });
      await widget.repository.save(input, id: widget.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error) {
          FormatException() => error.message,
          ArgumentError() => error.message?.toString() ?? 'Datos no válidos.',
          PostgrestException() => error.message,
          _ => 'No se pudo guardar la propiedad.',
        };
      });
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    bool enabled = true,
    int maxLines = 1,
    String? helper,
    NumericInputFormat? numeric,
  }) => TextField(
    controller: controller,
    enabled: enabled && !_saving,
    maxLines: maxLines,
    keyboardType: numeric?.keyboard,
    inputFormatters: numeric == null ? null : [numeric],
    decoration: InputDecoration(labelText: label, helperText: helper),
  );

  Widget _configurationFields() {
    if (_dataType == 'texto' || _dataType == 'url') {
      return _textField(
        _maxLength,
        'Longitud máxima',
        helper: 'Entre 1 y 2000 caracteres',
        numeric: const NumericInputFormat(),
      );
    }
    if (_dataType == 'entero' || _dataType == 'decimal') {
      return Row(
        children: [
          Expanded(child: _textField(_min, 'Mínimo opcional', numeric: _numericLimits)),
          const SizedBox(width: 12),
          Expanded(child: _textField(_max, 'Máximo opcional', numeric: _numericLimits)),
        ],
      );
    }
    if (_dataType == 'opcion_unica' || _dataType == 'opcion_multiple') {
      return _textField(
        _options,
        'Opciones',
        maxLines: 5,
        helper: 'Una por línea: codigo|Etiqueta visible',
      );
    }
    if (_dataType == 'horario') {
      return Wrap(
        spacing: 8,
        children: [
          for (final entry in _dayNames.entries)
            FilterChip(
              label: Text(entry.value),
              selected: _days.contains(entry.key),
              onSelected: _saving
                  ? null
                  : (selected) => setState(() {
                      if (selected) {
                        _days.add(entry.key);
                      } else {
                        _days.remove(entry.key);
                      }
                    }),
            ),
        ],
      );
    }
    return const Text('Sin configuración adicional.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.id == null ? 'Crear propiedad' : 'Editar propiedad'),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(20),
            children: [
              if (_error != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_categories.isEmpty)
                  TextButton(
                    onPressed: _load,
                    child: const Text('Reintentar carga'),
                  ),
              ],
              if (_categories.isEmpty)
                const Text('No hay categorías turísticas activas disponibles.'),
              _textField(
                _code,
                'Código',
                enabled: widget.id == null,
                helper: 'Ejemplo: visita.precio_desde_gtq. No se puede cambiar después.',
              ),
              const SizedBox(height: 12),
              _textField(_label, 'Etiqueta visible'),
              const SizedBox(height: 12),
              _textField(_description, 'Descripción', maxLines: 3),
              const SizedBox(height: 12),
              _textField(_group, 'Grupo', helper: 'Ejemplo: visita'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _dataType,
                decoration: const InputDecoration(labelText: 'Tipo de dato'),
                items: [
                  for (final type in attributeDataTypes)
                    DropdownMenuItem(value: type, child: Text(type)),
                ],
                onChanged: widget.id != null || _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _dataType = value);
                      },
              ),
              const SizedBox(height: 16),
              Text(
                'Configuración',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _configurationFields(),
              const SizedBox(height: 12),
              _textField(_unit, 'Unidad opcional'),
              const SizedBox(height: 12),
              _textField(
                _order,
                'Orden',
                helper: 'Cero o un entero positivo',
                numeric: const NumericInputFormat(),
              ),
              const SizedBox(height: 16),
              Text(
                'Categorías aplicables',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in _categories)
                    FilterChip(
                      label: Text(category.name),
                      selected: _selectedCategories.contains(category.id),
                      onSelected: _saving
                          ? null
                          : (selected) => setState(() {
                              if (selected) {
                                _selectedCategories.add(category.id);
                              } else {
                                _selectedCategories.remove(category.id);
                              }
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                title: const Text('Activa'),
                value: _active,
                onChanged: _saving ? null : (v) => setState(() => _active = v),
              ),
              SwitchListTile.adaptive(
                title: const Text('Destacada'),
                value: _featured,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _featured = v),
              ),
              SwitchListTile.adaptive(
                title: const Text('Filtrable'),
                value: _filterable,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _filterable = v),
              ),
              const SizedBox(height: 12),
              Text(
                'El código y el tipo son permanentes. El servidor puede impedir cambios de configuración o unidad si la propiedad ya tiene valores.',
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving || _categories.isEmpty ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Guardando...' : 'Guardar propiedad'),
              ),
            ],
          ),
  );
}
