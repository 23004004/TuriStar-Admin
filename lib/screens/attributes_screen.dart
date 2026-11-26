import 'package:flutter/material.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/attribute_admin_repository.dart';
import 'package:turistar_admin/data/catalog_repository.dart';
import 'package:turistar_admin/screens/attribute_editor_screen.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';

class AttributesScreen extends StatefulWidget {
  const AttributesScreen({
    super.key,
    required this.repository,
    required this.catalog,
    required this.role,
  });

  final AttributeAdminRepository repository;
  final CatalogRepository catalog;
  final AdminRole role;

  @override
  State<AttributesScreen> createState() => _AttributesScreenState();
}

class _AttributesScreenState extends State<AttributesScreen> {
  CatalogPage? _page;
  CatalogStatusFilter _status = CatalogStatusFilter.active;
  int _pageIndex = 0;
  int _revision = 0;
  String? _error;
  bool _busy = false;

  bool get _admin => widget.role == AdminRole.admin;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int page) async {
    final revision = ++_revision;
    setState(() {
      _pageIndex = page;
      _page = null;
      _error = null;
    });
    try {
      final result = await widget.catalog.list(
        kind: CatalogKind.attributes,
        status: _status,
        page: page,
      );
      if (!mounted || revision != _revision) return;
      if (page > 0 && result.entries.isEmpty) {
        await _load(page - 1);
      } else {
        setState(() => _page = result);
      }
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _error = 'No se pudieron cargar las propiedades.');
      }
    }
  }

  Future<void> _edit([CatalogEntry? entry]) async {
    if (!_admin) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AttributeEditorScreen(
          repository: widget.repository,
          id: entry?.id as String?,
        ),
      ),
    );
    if (changed == true && mounted) await _load(_pageIndex);
  }

  Future<void> _remove(CatalogEntry entry) async {
    if (!_admin || entry.active || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        title: const Text('Eliminar propiedad'),
        content: Text(
          '¿Eliminar "${entry.name}"? Solo se permite si no tiene datos guardados en lugares o propuestas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.delete(entry.id as String);
      if (mounted) await _load(_pageIndex);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'No se pudo eliminar: $error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return RefreshIndicator(
      onRefresh: () => _load(_pageIndex),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Propiedades',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (_admin)
                TextButton.icon(
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Nueva'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Datos adicionales que se pueden completar al proponer un lugar. Selecciona las categorías donde aparecerán.',
          ),
          const SizedBox(height: 16),
          if (_admin)
            Wrap(
              spacing: 8,
              children: [
                for (final (label, status) in [
                  ('Activas', CatalogStatusFilter.active),
                  ('Inactivas', CatalogStatusFilter.inactive),
                  ('Todas', CatalogStatusFilter.all),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _status == status,
                    onSelected: (_) {
                      setState(() => _status = status);
                      _load(0);
                    },
                  ),
              ],
            ),
          const SizedBox(height: 16),
          if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!),
              ),
            ),
          if (page == null && _error == null)
            const Center(child: CircularProgressIndicator()),
          if (page != null && page.entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay propiedades en este estado.'),
              ),
            ),
          if (page != null)
            for (final entry in page.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.name,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(entry.active ? 'Activa' : 'Inactiva'),
                        if (entry.description?.isNotEmpty == true) ...[
                          const SizedBox(height: 8),
                          Text(entry.description!),
                        ],
                        if (_admin && entry.dataType != 'tarifario') ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: _busy ? null : () => _edit(entry),
                                child: const Text('Editar'),
                              ),
                              if (!entry.active)
                                TextButton(
                                  onPressed: _busy ? null : () => _remove(entry),
                                  child: const Text('Eliminar'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          if (page != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Página ${_pageIndex + 1}'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _pageIndex == 0 ? null : () => _load(_pageIndex - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: page.hasNextPage ? () => _load(_pageIndex + 1) : null,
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
