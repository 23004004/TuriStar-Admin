import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/places_repository.dart';
import 'package:turistar_admin/screens/place_editor_screen.dart';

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
                Expanded(
                  child: Text('Página ${_page + 1} · ${places.length} lugares'),
                ),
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

  Future<void> _openEditor() async {
    final detail = _detail;
    if (detail == null) return;
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PlaceEditorScreen(
          place: detail.place,
          images: detail.images,
          repository: widget.repository,
        ),
      ),
    );
    if (updated == true && mounted) {
      await _load();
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
      appBar: AppBar(
        title: const Text('Detalle del lugar'),
        actions: [
          if (admin && detail != null)
            IconButton(
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'Editar sitio',
              onPressed: _openEditor,
            ),
        ],
      ),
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

              // Fotografía del lugar
              if (detail.images.isNotEmpty) ...[
                _PlaceImageView(
                  repository: widget.repository,
                  storagePath: detail.images.first.storagePath,
                ),
                const SizedBox(height: 14),
              ],

              // Tarjeta Información General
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _openEditor,
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Editar sitio turístico'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _changePublication,
                        icon: Icon(
                          detail.place.published
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18,
                        ),
                        label: Text(
                          _saving
                              ? 'Guardando...'
                              : detail.place.published
                              ? 'Despublicar'
                              : 'Volver a publicar',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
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
                const SizedBox(height: 14),
              ],

              // Tarjeta de Validaciones para Visita
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_user_outlined),
                          const SizedBox(width: 8),
                          Text(
                            'Validaciones de visita',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Métodos requeridos para validar y confirmar la visita de un turista en este sitio:',
                        style: TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                      const SizedBox(height: 14),
                      _validationItem(
                        icon: Icons.gps_fixed_rounded,
                        title: 'Ubicación / GPS',
                        subtitle: detail.place.requiresGpsVerification
                            ? 'Activa · Radio de tolerancia: ${detail.place.gpsRadiusMeters ?? 300} metros'
                            : 'Inactiva',
                        active: detail.place.requiresGpsVerification,
                      ),
                      const SizedBox(height: 10),
                      _validationItem(
                        icon: Icons.qr_code_2_rounded,
                        title: 'Código QR en el sitio',
                        subtitle: detail.place.requiresQrVerification
                            ? 'Activa · Código esperado: ${detail.place.expectedQrCode ?? "Estándar"}'
                            : 'Inactiva',
                        active: detail.place.requiresQrVerification,
                      ),
                      const SizedBox(height: 10),
                      _validationItem(
                        icon: Icons.photo_camera_rounded,
                        title: 'Fotografía en el sitio',
                        subtitle: detail.place.requiresPhotoVerification
                            ? (detail.challenges.isNotEmpty
                                ? 'Activa · Desafío AR: "${detail.challenges.first.title}" (similitud ≥ 80%)'
                                : 'Activa · Desafío fotográfico AR (similitud ≥ 80%)')
                            : 'Inactiva',
                        active: detail.place.requiresPhotoVerification,
                      ),
                      const SizedBox(height: 10),
                      _validationItem(
                        icon: Icons.nfc_rounded,
                        title: 'Etiqueta NFC en el sitio',
                        subtitle: detail.place.requiresNfcVerification
                            ? 'Activa · Código esperado: ${detail.place.expectedNfcCode ?? "Estándar"}'
                            : 'Inactiva',
                        active: detail.place.requiresNfcVerification,
                      ),
                      if (detail.place.badgeTitle != null ||
                          detail.place.badgeIcon != null) ...[
                        const Divider(height: 24),
                        Row(
                          children: [
                            Icon(
                              _badgeIconData(detail.place.badgeIcon),
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Insignia de recompensa',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  Text(
                                    detail.place.badgeTitle ??
                                        'Insignia otorgada al completar visita',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Tarjeta de Marcadores AR y Audioguías si existen
              if (detail.arMarkers.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.view_in_ar_rounded, color: Colors.deepOrange),
                            const SizedBox(width: 8),
                            Text(
                              'Marcadores AR y Audioguías (${detail.arMarkers.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final marker in detail.arMarkers)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: Colors.deepOrange.withValues(alpha: 0.15),
                              child: const Icon(Icons.view_in_ar_rounded, color: Colors.deepOrange, size: 20),
                            ),
                            title: Text(
                              marker.title,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: Text(
                              '${marker.description}\n${marker.audioPath != null ? "🎧 Audioguía MP3 registrada" : "Sin audioguía"} · Similitud AR: ${(marker.tolerance * 100).toInt()}%',
                              style: const TextStyle(fontSize: 12),
                            ),
                            isThreeLine: true,
                          ),
                      ],
                    ),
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

  Widget _validationItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool active,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        icon,
        size: 20,
        color: active
            ? Theme.of(context).colorScheme.primary
            : Colors.grey[400],
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: active ? null : Colors.grey[600],
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: active ? null : Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
    ],
  );

  IconData _badgeIconData(String? iconName) => switch (iconName) {
    'workspace_premium' => Icons.workspace_premium_rounded,
    'park' => Icons.park_rounded,
    'school' => Icons.school_rounded,
    'castle' => Icons.castle_rounded,
    'museum' => Icons.museum_rounded,
    'hiking' => Icons.hiking_rounded,
    'explore' => Icons.explore_rounded,
    'forest' => Icons.forest_rounded,
    'photo_camera' => Icons.photo_camera_rounded,
    'terrain' => Icons.terrain_rounded,
    'church' => Icons.church_rounded,
    _ => Icons.workspace_premium_rounded,
  };

  String _date(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }
}

class _PlaceImageView extends StatefulWidget {
  const _PlaceImageView({
    required this.repository,
    required this.storagePath,
  });

  final PlacesRepository repository;
  final String storagePath;

  @override
  State<_PlaceImageView> createState() => _PlaceImageViewState();
}

class _PlaceImageViewState extends State<_PlaceImageView> {
  late Future<Uint8List> _future = widget.repository.downloadImage(
    widget.storagePath,
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: double.infinity,
      height: 220,
      child: FutureBuilder<Uint8List>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(
              child: TextButton.icon(
                onPressed: () => setState(() {
                  _future = widget.repository.downloadImage(widget.storagePath);
                }),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar cargar foto'),
              ),
            );
          }
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Center(
              child: Text('No se pudo visualizar la imagen.'),
            ),
          );
        },
      ),
    ),
  );
}

