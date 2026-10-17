import 'dart:async';

import 'package:flutter/material.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/places_repository.dart';

class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, required this.repository, required this.role});

  final PlacesRepository repository;
  final AdminRole role;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  late PlacePublicationFilter _filter = widget.role == AdminRole.admin
      ? PlacePublicationFilter.all
      : PlacePublicationFilter.published;
  List<ManagedPlace>? _places;
  bool _hasNextPage = false;
  int _page = 0;
  int _revision = 0;
  String _search = '';
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadPage(0);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadPage(int page) async {
    final revision = ++_revision;
    setState(() {
      _page = page;
      _places = null;
      _error = null;
    });
    try {
      final result = await widget.repository.list(
        page: page,
        filter: _filter,
        search: _search,
      );
      if (!mounted || revision != _revision) return;
      if (page > 0 && result.places.isEmpty) {
        await _loadPage(page - 1);
        return;
      }
      setState(() {
        _places = result.places;
        _hasNextPage = result.hasNextPage;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() => _error = 'No se pudieron cargar los lugares.');
    }
  }

  void _onSearchChanged(String value) {
    _search = value;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _loadPage(0));
  }

  Future<void> _open(ManagedPlace place) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _PlaceDetailScreen(
          placeId: place.id,
          repository: widget.repository,
          role: widget.role,
        ),
      ),
    );
    if (mounted) await _loadPage(_page);
  }

  @override
  Widget build(BuildContext context) {
    final places = _places;
    final admin = widget.role == AdminRole.admin;
    return RefreshIndicator(
      onRefresh: () => _loadPage(_page),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Text(
            'Lugares turísticos',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            admin
                ? 'Consulta el catálogo y administra su publicación.'
                : 'Consulta los lugares publicados.',
          ),
          const SizedBox(height: 20),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar lugar por nombre',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: _onSearchChanged,
          ),
          if (admin) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _filterChip('Todos', PlacePublicationFilter.all),
                _filterChip('Publicados', PlacePublicationFilter.published),
                _filterChip(
                  'Despublicados',
                  PlacePublicationFilter.unpublished,
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (_error != null)
            Card(
              child: ListTile(
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: () => _loadPage(_page),
                  child: const Text('Reintentar'),
                ),
              ),
            )
          else if (places == null)
            const Center(child: CircularProgressIndicator())
          else if (places.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay lugares que coincidan.'),
              ),
            )
          else
            for (final place in places)
              Card(
                child: ListTile(
                  title: Text(
                    place.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${place.category} · ${place.published ? 'Publicado' : 'Despublicado'}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _open(place),
                ),
              ),
          if (places != null && _error == null) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Página ${_page + 1} · ${places.length} lugares'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _page == 0 ? null : () => _loadPage(_page - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: _hasNextPage
                          ? () => _loadPage(_page + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip(String label, PlacePublicationFilter filter) => ChoiceChip(
    label: Text(label),
    selected: _filter == filter,
    onSelected: (_) {
      setState(() => _filter = filter);
      _loadPage(0);
    },
  );
}

class _PlaceDetailScreen extends StatefulWidget {
  const _PlaceDetailScreen({
    required this.placeId,
    required this.repository,
    required this.role,
  });

  final String placeId;
  final PlacesRepository repository;
  final AdminRole role;

  @override
  State<_PlaceDetailScreen> createState() => _PlaceDetailScreenState();
}

class _PlaceDetailScreenState extends State<_PlaceDetailScreen> {
  ManagedPlaceDetail? _detail;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final result = await widget.repository.detail(
        widget.placeId,
        includeHistory: widget.role == AdminRole.admin,
      );
      if (!mounted) return;
      setState(() => _detail = result);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo cargar el lugar.');
    }
  }

  Future<void> _changePublication() async {
    final place = _detail?.place;
    if (place == null) return;
    final publish = !place.published;
    var reason = '';
    final confirmedReason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AppDialog(
          icon: publish ? Icons.public_outlined : Icons.visibility_off_outlined,
          title: Text(publish ? 'Volver a publicar' : 'Despublicar lugar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                publish
                    ? 'El lugar volverá a aparecer en el catálogo público.'
                    : 'El lugar dejará de aparecer en el catálogo público.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                autofocus: true,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivo',
                  helperText:
                      'Al menos 10 caracteres. Se guardará en el historial.',
                ),
                onChanged: (value) => updateDialog(() => reason = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: reason.trim().length < 10
                  ? null
                  : () => Navigator.pop(dialogContext, reason.trim()),
              child: Text(publish ? 'Publicar' : 'Despublicar'),
            ),
          ],
        ),
      ),
    );
    if (confirmedReason == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.repository.setPublished(
        place.id,
        published: publish,
        reason: confirmedReason,
      );
      await _load();
      if (!mounted) return;
      if (_error != null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(publish ? 'Lugar publicado.' : 'Lugar despublicado.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is PostgrestException
          ? error.message
          : 'No se pudo cambiar la publicación.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final admin = widget.role == AdminRole.admin;
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del lugar')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Card(
                child: ListTile(
                  title: Text(_error!),
                  trailing: TextButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                ),
              )
            else if (detail == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text(
                detail.place.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _field(
                        'Estado',
                        detail.place.published ? 'Publicado' : 'Despublicado',
                      ),
                      _field('Categoría', detail.place.category),
                      _field(
                        'Departamento',
                        detail.place.department ?? 'No registrado',
                      ),
                      _field(
                        'Municipio',
                        detail.place.municipality ?? 'No registrado',
                      ),
                      _field(
                        'Descripción',
                        detail.place.description ?? 'No registrada',
                      ),
                      if (detail.place.publishedAt != null)
                        _field(
                          'Última publicación',
                          _date(detail.place.publishedAt!),
                        ),
                    ],
                  ),
                ),
              ),
              if (admin) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _changePublication,
                  icon: Icon(
                    detail.place.published
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  label: Text(
                    _saving
                        ? 'Guardando...'
                        : detail.place.published
                        ? 'Despublicar'
                        : 'Volver a publicar',
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Historial de publicación',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (detail.history.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No hay cambios de publicación registrados.'),
                    ),
                  )
                else
                  for (final event in detail.history)
                    Card(
                      child: ListTile(
                        title: Text(
                          event.published ? 'Publicado' : 'Despublicado',
                        ),
                        subtitle: Text(
                          '${event.actor} · ${_date(event.createdAt)}\n${event.reason}',
                        ),
                        isThreeLine: true,
                      ),
                    ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _field(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 3),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );

  String _date(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }
}
