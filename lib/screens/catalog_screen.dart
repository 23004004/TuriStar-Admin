import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/catalog_repository.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    super.key,
    required this.repository,
    required this.role,
  });

  final CatalogRepository repository;
  final AdminRole role;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  CatalogStatusFilter _status = CatalogStatusFilter.all;
  CatalogPage? _categories;
  int _page = 0;
  int _revision = 0;
  String _search = '';
  String? _error;
  int? _expandedCategoryId;
  Timer? _debounce;

  bool get _admin => widget.role == AdminRole.admin;

  @override
  void initState() {
    super.initState();
    if (!_admin) _status = CatalogStatusFilter.active;
    _load(0);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load(int page) async {
    final revision = ++_revision;
    setState(() {
      _page = page;
      _categories = null;
      _error = null;
      _expandedCategoryId = null;
    });
    try {
      final result = await widget.repository.list(
        kind: CatalogKind.categories,
        status: _status,
        page: page,
        search: _search,
      );
      if (!mounted || revision != _revision) return;
      if (page > 0 && result.entries.isEmpty) {
        await _load(page - 1);
        return;
      }
      setState(() => _categories = result);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _error = 'No se pudieron cargar las categorías.');
      }
    }
  }

  void _changeSearch(String value) {
    _search = value;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load(0));
  }

  Future<void> _createCategory() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogFormDialog(repository: widget.repository),
    );
    if (changed == true && mounted) await _load(0);
  }

  Future<void> _editCategory(CatalogEntry entry) async {
    if (!_admin || entry.isLegacyCategory) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogFormDialog(
        repository: widget.repository,
        kind: CatalogKind.categories,
        entry: entry,
      ),
    );
    if (changed == true && mounted) await _load(_page);
  }

  Widget _statusChip(String label, CatalogStatusFilter status) => ChoiceChip(
    label: Text(label),
    selected: _status == status,
    side: BorderSide(
      color: _status == status ? AppColors.blue : AppColors.outlineSoft,
    ),
    onSelected: (_) {
      setState(() => _status = status);
      _load(0);
    },
  );

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    return RefreshIndicator(
      onRefresh: () => _load(_page),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                Expanded(
                  child: Text(
                    'Catálogo',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (_admin)
                  TextButton.icon(
                    onPressed: _createCategory,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(
                      constraints.maxWidth < 320 ||
                              MediaQuery.textScalerOf(context).scale(1) > 1.3
                          ? 'Nueva'
                          : 'Nueva categoría',
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text('Explora los tipos dentro de cada categoría.'),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar categoría',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: _changeSearch,
          ),
          if (_admin) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                _statusChip('Todas', CatalogStatusFilter.all),
                _statusChip('Activas', CatalogStatusFilter.active),
                _statusChip('Inactivas', CatalogStatusFilter.inactive),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (_error != null)
            Card(
              child: ListTile(
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: () => _load(_page),
                  child: const Text('Reintentar'),
                ),
              ),
            )
          else if (categories == null)
            const Center(child: CircularProgressIndicator())
          else if (categories.entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay categorías que coincidan.'),
              ),
            )
          else
            for (final category in categories.entries)
              Card(
                key: ValueKey('category-${category.id}'),
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  key: ValueKey(
                    'expansion-${category.id}-${_expandedCategoryId == category.id}',
                  ),
                  initiallyExpanded: _expandedCategoryId == category.id,
                  onExpansionChanged: (expanded) => setState(() {
                    _expandedCategoryId = expanded ? category.id as int : null;
                  }),
                  title: Text(
                    category.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      category.active ? 'Activa' : 'Inactiva',
                      if (category.isLegacyCategory) 'Histórica',
                      if (category.description?.isNotEmpty == true)
                        category.description!,
                    ].join(' · '),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    _TypesPanel(
                      key: ValueKey('types-${category.id}-${_status.name}'),
                      repository: widget.repository,
                      category: category,
                      status: _status,
                      admin: _admin,
                      onEditCategory: _admin && !category.isLegacyCategory
                          ? () => _editCategory(category)
                          : null,
                    ),
                  ],
                ),
              ),
          if (categories != null && _error == null)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Página ${_page + 1} · ${categories.entries.length} categorías',
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _page == 0 ? null : () => _load(_page - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: categories.hasNextPage
                          ? () => _load(_page + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TypesPanel extends StatefulWidget {
  const _TypesPanel({
    super.key,
    required this.repository,
    required this.category,
    required this.status,
    required this.admin,
    this.onEditCategory,
  });

  final CatalogRepository repository;
  final CatalogEntry category;
  final CatalogStatusFilter status;
  final bool admin;
  final VoidCallback? onEditCategory;

  @override
  State<_TypesPanel> createState() => _TypesPanelState();
}

class _TypesPanelState extends State<_TypesPanel> {
  CatalogPage? _types;
  int _page = 0;
  int _revision = 0;
  String? _error;
  String _search = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _changeSearch(String value) {
    _search = value;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load(0));
  }

  Future<void> _load(int page) async {
    final revision = ++_revision;
    setState(() {
      _page = page;
      _types = null;
      _error = null;
    });
    try {
      final result = await widget.repository.list(
        kind: CatalogKind.types,
        status: widget.status,
        categoryId: widget.category.id as int,
        page: page,
        search: _search,
      );
      if (!mounted || revision != _revision) return;
      if (page > 0 && result.entries.isEmpty) {
        await _load(page - 1);
        return;
      }
      setState(() => _types = result);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _error = 'No se pudieron cargar los tipos.');
      }
    }
  }

  Future<void> _openForm([CatalogEntry? entry]) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogFormDialog(
        repository: widget.repository,
        kind: CatalogKind.types,
        category: widget.category,
        entry: entry,
      ),
    );
    if (changed == true && mounted) await _load(entry == null ? 0 : _page);
  }

  @override
  Widget build(BuildContext context) {
    final types = _types;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onEditCategory != null)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.category.active)
                OutlinedButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Nuevo tipo'),
                ),
              TextButton.icon(
                onPressed: widget.onEditCategory,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar categoría'),
              ),
            ],
          ),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Buscar tipo en esta categoría',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: _changeSearch,
        ),
        const SizedBox(height: 12),
        if (_error != null)
          TextButton(
            onPressed: () => _load(_page),
            child: Text('${_error!} Reintentar'),
          )
        else if (types == null)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(),
            ),
          )
        else if (types.entries.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Esta categoría no tiene tipos visibles.'),
          )
        else
          for (final entry in types.entries)
            Card.outlined(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                title: Text(entry.name),
                subtitle: Text(
                  [
                    entry.active ? 'Activo' : 'Inactivo',
                    if (entry.description?.isNotEmpty == true)
                      entry.description!,
                  ].join(' · '),
                ),
                trailing: widget.admin ? const Icon(Icons.edit_outlined) : null,
                onTap: widget.admin ? () => _openForm(entry) : null,
              ),
            ),
        if (types != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Página anterior de tipos',
                onPressed: _page == 0 ? null : () => _load(_page - 1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text('Página ${_page + 1} · ${types.entries.length} tipos'),
              IconButton(
                tooltip: 'Página siguiente de tipos',
                onPressed: types.hasNextPage ? () => _load(_page + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ],
    );
  }
}

class _CatalogFormDialog extends StatefulWidget {
  const _CatalogFormDialog({
    required this.repository,
    this.kind = CatalogKind.categories,
    this.category,
    this.entry,
  });

  final CatalogRepository repository;
  final CatalogKind kind;
  final CatalogEntry? category;
  final CatalogEntry? entry;

  @override
  State<_CatalogFormDialog> createState() => _CatalogFormDialogState();
}

class _CatalogFormDialogState extends State<_CatalogFormDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.entry?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.entry?.description ?? '',
  );
  late bool _active = widget.entry?.active ?? true;
  bool _saving = false;
  String? _error;
  CatalogImpact? _impact;
  bool _loadingImpact = false;

  bool get _creating => widget.entry == null;
  bool get _type => widget.kind == CatalogKind.types;
  bool get _dirty =>
      _creating ||
      _name.text.trim() != widget.entry!.name ||
      _description.text.trim() != (widget.entry!.description ?? '').trim() ||
      _active != widget.entry!.active;

  @override
  void initState() {
    super.initState();
    if (!_creating) _loadImpact();
  }

  Future<void> _loadImpact() async {
    setState(() {
      _loadingImpact = true;
    });
    try {
      final result = await widget.repository.impact(
        kind: widget.kind,
        entry: widget.entry!,
      );
      if (mounted) setState(() => _impact = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo consultar el alcance de esta definición.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingImpact = false);
    }
  }

  Future<void> _confirmDelete() async {
    final impact = _impact;
    final entry = widget.entry;
    if (_saving ||
        impact == null ||
        entry == null ||
        !impact.canDelete(widget.kind, entry)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: Text('Eliminar ${entry.name}'),
        subtitle: 'Esta acción retira la definición del catálogo.',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        content: Text(
          'Lugares turísticos: ${impact.places}\n'
          'Propuestas: ${impact.proposals}\n\n'
          'Confirma que deseas eliminar esta definición.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.delete(kind: widget.kind, entry: entry);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PostgrestException
              ? error.message
              : error is StateError
              ? error.message.toString()
              : 'No se pudo eliminar la definición.',
        );
        await _loadImpact();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final maxLength = _type ? 100 : 120;
    if (name.length < 2 || name.length > maxLength) {
      setState(
        () => _error =
            '${_type ? 'La etiqueta' : 'El nombre'} debe tener entre 2 y $maxLength caracteres.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_creating && _type) {
        await widget.repository.createType(
          category: widget.category!,
          name: _name.text,
          description: _description.text,
        );
      } else if (_creating) {
        await widget.repository.createCategory(
          name: _name.text,
          description: _description.text,
        );
      } else {
        await widget.repository.save(
          kind: widget.kind,
          entry: widget.entry!,
          name: _name.text,
          description: _description.text,
          active: _active,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PostgrestException
              ? error.message
              : error is ArgumentError
              ? error.message.toString()
              : 'No se pudo guardar el cambio.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: _type ? Icons.place_outlined : Icons.category_outlined,
    subtitle: _creating
        ? _type
              ? 'Añade un nuevo tipo dentro de la categoría ${widget.category!.name}.'
              : 'Define una nueva categoría turística.'
        : _type
        ? 'Actualiza la información de este tipo.'
        : 'Revisa esta categoría y su alcance antes de cambiarla.',
    title: Text(
      _creating
          ? _type
                ? 'Nuevo tipo'
                : 'Nueva categoría'
          : 'Editar ${widget.entry!.name}',
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _name,
          maxLength: _type ? 100 : 120,
          decoration: InputDecoration(
            labelText: _type ? 'Etiqueta' : 'Nombre',
            helperText: 'Obligatorio · mínimo 2 caracteres',
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _description,
          maxLines: 3,
          maxLength: catalogDescriptionMaxLength,
          decoration: const InputDecoration(
            labelText: 'Descripción',
            helperText: 'Opcional',
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        if (!_creating)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(_active ? 'Activo' : 'Inactivo'),
            subtitle: const Text(
              'El estado controla la disponibilidad en nuevas propuestas.',
            ),
            value: _active,
            onChanged: _saving
                ? null
                : (value) => setState(() => _active = value),
          ),
        if (!_creating) ...[
          const SizedBox(height: 12),
          if (_loadingImpact)
            const Center(child: CircularProgressIndicator())
          else if (_impact != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Alcance actual',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text('Lugares turísticos: ${_impact!.places}'),
                  Text('Propuestas: ${_impact!.proposals}'),
                  if (!_type) ...[
                    Text('Tipos: ${_impact!.types}'),
                    Text('Propiedades vinculadas: ${_impact!.attributes}'),
                    Text('Sugerencias: ${_impact!.suggestions}'),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    _impact!.canDelete(widget.kind, widget.entry!)
                        ? 'Puede eliminarse.'
                        : _type && widget.entry!.active
                        ? 'Desactiva y guarda este tipo antes de eliminarlo.'
                        : 'No puede eliminarse mientras tenga registros vinculados.',
                  ),
                ],
              ),
            ),
          if (_impact != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed:
                    _saving || !_impact!.canDelete(widget.kind, widget.entry!)
                    ? null
                    : _confirmDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Eliminar'),
              ),
            ),
          ],
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving || !_dirty || (!_creating && _impact == null)
            ? null
            : _save,
        child: Text(
          _saving
              ? 'Guardando...'
              : _creating
              ? 'Crear'
              : 'Guardar cambios',
        ),
      ),
    ],
  );
}
