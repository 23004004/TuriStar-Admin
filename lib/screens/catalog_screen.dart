import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/catalog_repository.dart';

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
  CatalogKind _kind = CatalogKind.categories;
  CatalogStatusFilter _status = CatalogStatusFilter.all;
  List<CatalogEntry>? _entries;
  bool _hasNextPage = false;
  int _page = 0;
  int _revision = 0;
  String _search = '';
  String? _error;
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
      _entries = null;
      _error = null;
    });
    try {
      final result = await widget.repository.list(
        kind: _kind,
        status: _status,
        page: page,
        search: _search,
      );
      if (!mounted || revision != _revision) return;
      if (page > 0 && result.entries.isEmpty) {
        await _load(page - 1);
        return;
      }
      setState(() {
        _entries = result.entries;
        _hasNextPage = result.hasNextPage;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() => _error = 'No se pudo cargar el catálogo.');
    }
  }

  void _changeSearch(String value) {
    _search = value;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load(0));
  }

  Future<void> _edit(CatalogEntry entry) async {
    if (!_admin || entry.isLegacyCategory) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogEditDialog(
        repository: widget.repository,
        kind: _kind,
        entry: entry,
      ),
    );
    if (changed == true && mounted) await _load(_page);
  }

  static String _kindLabel(CatalogKind kind) => switch (kind) {
    CatalogKind.categories => 'Categorías',
    CatalogKind.types => 'Tipos',
    CatalogKind.attributes => 'Propiedades',
    CatalogKind.aliases => 'Alias',
  };

  Widget _kindChip(CatalogKind kind) => ChoiceChip(
    label: Text(_kindLabel(kind)),
    selected: _kind == kind,
    onSelected: (_) {
      setState(() => _kind = kind);
      _load(0);
    },
  );

  Widget _statusChip(String label, CatalogStatusFilter status) => ChoiceChip(
    label: Text(label),
    selected: _status == status,
    onSelected: (_) {
      setState(() => _status = status);
      _load(0);
    },
  );

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return RefreshIndicator(
      onRefresh: () => _load(_page),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Text('Catálogo', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            _admin
                ? 'Consulta y edita las etiquetas, descripciones y estados del catálogo.'
                : 'Consulta las definiciones activas del catálogo.',
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final kind in CatalogKind.values) _kindChip(kind)],
          ),
          const SizedBox(height: 14),
          TextField(
            decoration: InputDecoration(
              labelText: 'Buscar en ${_kindLabel(_kind).toLowerCase()}',
              prefixIcon: const Icon(Icons.search_rounded),
            ),
            onChanged: _changeSearch,
          ),
          if (_admin) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                _statusChip('Todos', CatalogStatusFilter.all),
                _statusChip('Activos', CatalogStatusFilter.active),
                _statusChip('Inactivos', CatalogStatusFilter.inactive),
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
          else if (entries == null)
            const Center(child: CircularProgressIndicator())
          else if (entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay elementos que coincidan.'),
              ),
            )
          else
            for (final entry in entries)
              Card(
                child: ListTile(
                  title: Text(
                    entry.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      if (entry.code != null) entry.code!,
                      if (entry.parent != null) entry.parent!,
                      if (entry.dataType != null) entry.dataType!,
                      entry.active ? 'Activo' : 'Inactivo',
                      if (entry.description?.isNotEmpty == true)
                        entry.description!,
                    ].join(' · '),
                  ),
                  isThreeLine: entry.description?.isNotEmpty == true,
                  trailing: _admin && !entry.isLegacyCategory
                      ? const Icon(Icons.edit_outlined)
                      : null,
                  onTap: _admin && !entry.isLegacyCategory
                      ? () => _edit(entry)
                      : null,
                ),
              ),
          if (entries != null && _error == null) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Página ${_page + 1} · ${entries.length} elementos'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _page == 0 ? null : () => _load(_page - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: _hasNextPage ? () => _load(_page + 1) : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ],
          if (_kind == CatalogKind.categories && _admin)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'La categoría histórica de prueba se conserva sin cambios.',
              ),
            ),
        ],
      ),
    );
  }
}

class _CatalogEditDialog extends StatefulWidget {
  const _CatalogEditDialog({
    required this.repository,
    required this.kind,
    required this.entry,
  });

  final CatalogRepository repository;
  final CatalogKind kind;
  final CatalogEntry entry;

  @override
  State<_CatalogEditDialog> createState() => _CatalogEditDialogState();
}

class _CatalogEditDialogState extends State<_CatalogEditDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.entry.name,
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.entry.description ?? '',
  );
  late bool _active = widget.entry.active;
  bool _saving = false;
  String? _error;

  bool get _dirty =>
      _name.text.trim() != widget.entry.name ||
      (widget.kind != CatalogKind.aliases &&
          _description.text.trim() !=
              (widget.entry.description ?? '').trim()) ||
      _active != widget.entry.active;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final maxLength = widget.kind == CatalogKind.types ? 100 : 120;
    if (_name.text.trim().length < 2 || _name.text.trim().length > maxLength) {
      setState(
        () => _error = 'El nombre debe tener entre 2 y $maxLength caracteres.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.save(
        kind: widget.kind,
        entry: widget.entry,
        name: _name.text,
        description: widget.kind == CatalogKind.aliases
            ? null
            : _description.text,
        active: _active,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is PostgrestException
            ? error.message
            : 'No se pudo guardar el cambio.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Editar ${widget.entry.name}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.entry.code != null) ...[
            SelectableText('Código: ${widget.entry.code}'),
            const SizedBox(height: 12),
          ],
          if (widget.entry.parent != null) ...[
            Text('Pertenece a: ${widget.entry.parent}'),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _name,
            maxLength: widget.kind == CatalogKind.types ? 100 : 120,
            decoration: const InputDecoration(labelText: 'Nombre o etiqueta'),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.kind != CatalogKind.aliases)
            TextField(
              controller: _description,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Descripción'),
              onChanged: (_) => setState(() {}),
            ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(_active ? 'Activo' : 'Inactivo'),
            subtitle: const Text(
              'El estado controla su disponibilidad en nuevas propuestas.',
            ),
            value: _active,
            onChanged: _saving
                ? null
                : (value) => setState(() => _active = value),
          ),
          if (!_active)
            const Text('Los registros anteriores conservan esta definición.'),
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
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving || !_dirty ? null : _save,
        child: Text(_saving ? 'Guardando...' : 'Guardar cambios'),
      ),
    ],
  );
}
