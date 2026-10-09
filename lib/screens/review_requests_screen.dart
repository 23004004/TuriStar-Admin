import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

class ReviewRequestsScreen extends StatefulWidget {
  const ReviewRequestsScreen({super.key, required this.repository});

  final ReviewProposalsRepository repository;

  @override
  State<ReviewRequestsScreen> createState() => _ReviewRequestsScreenState();
}

class _ReviewRequestsScreenState extends State<ReviewRequestsScreen> {
  static const filters = <String, String?>{
    'Todas': null,
    'Pendiente': 'pendiente_revision',
    'En revisión': 'en_revision',
    'Cambios solicitados': 'cambios_solicitados',
    'Rechazada': 'rechazada',
    'Publicada': 'aprobada_publicada',
  };

  String _filter = 'Todas';
  List<ReviewProposalSummary> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _error = false;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    final version = reset ? ++_requestVersion : _requestVersion;
    if (reset) {
      setState(() {
        _items = [];
        _loading = true;
        _error = false;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final page = await widget.repository.list(
        status: filters[_filter],
        offset: reset ? 0 : _items.length,
      );
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _items = reset ? page : [..._items, ...page];
        _hasMore = page.length == ReviewProposalsRepository.pageSize;
        _loading = false;
        _loadingMore = false;
        _error = false;
      });
    } catch (_) {
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () => _load(reset: true),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
      children: [
        Text(
          'Solicitudes de lugares',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        const Text(
          'Propuestas reales disponibles para revisión. Consulta sin cambios.',
        ),
        const SizedBox(height: 18),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final label in filters.keys)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _filter == label,
                    onSelected: (_) {
                      if (_filter == label) return;
                      _filter = label;
                      _load(reset: true);
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(34),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error && _items.isEmpty)
          _MessageCard(
            'No se pudieron cargar las solicitudes.',
            onRetry: () => _load(reset: true),
          )
        else if (_items.isEmpty)
          const _MessageCard('No hay solicitudes en este estado.')
        else ...[
          for (final proposal in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Text(
                    proposal.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      '${proposal.category}\n${statusLabel(proposal.status)} · ${formatDate(proposal.createdAt)}',
                    ),
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _ReviewProposalDetailScreen(
                        id: proposal.id,
                        repository: widget.repository,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_error)
            _MessageCard(
              'No se pudieron cargar más solicitudes.',
              onRetry: () => _load(reset: false),
            ),
          if (_hasMore && !_error)
            Center(
              child: TextButton(
                onPressed: _loadingMore ? null : () => _load(reset: false),
                child: Text(_loadingMore ? 'Cargando…' : 'Cargar más'),
              ),
            ),
        ],
      ],
    ),
  );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard(this.message, {this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    ),
  );
}

class _ReviewProposalDetailScreen extends StatefulWidget {
  const _ReviewProposalDetailScreen({
    required this.id,
    required this.repository,
  });

  final String id;
  final ReviewProposalsRepository repository;

  @override
  State<_ReviewProposalDetailScreen> createState() =>
      _ReviewProposalDetailScreenState();
}

class _ReviewProposalDetailScreenState
    extends State<_ReviewProposalDetailScreen> {
  late Future<ReviewProposalDetail> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _future = widget.repository.detail(widget.id);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detalle de solicitud'),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: () => setState(_reload),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: FutureBuilder<ReviewProposalDetail>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Center(
            child: _MessageCard(
              'No se pudo cargar esta solicitud.',
              onRetry: () => setState(_reload),
            ),
          );
        }
        return _content(snapshot.data!);
      },
    ),
  );

  Widget _content(ReviewProposalDetail detail) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
    children: [
      Text(
        detail.summary.name,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 6),
      Text(
        '${statusLabel(detail.summary.status)} · ${formatDate(detail.summary.createdAt)}',
      ),
      const SizedBox(height: 16),
      _section('Información recibida', [
        _field('Categoría', detail.summary.category),
        _field('Tipos', detail.types.join(', ')),
        _field('Departamento', detail.department),
        if (detail.municipality?.isNotEmpty == true)
          _field('Municipio', detail.municipality!),
        _field('Descripción', detail.description),
        if (detail.source?.isNotEmpty == true)
          _field('Procedencia de los datos', detail.source!),
      ]),
      if (detail.fields.isNotEmpty) ...[
        const SizedBox(height: 14),
        _section('Información adicional', [
          for (final field in detail.fields) _field(field.label, field.value),
        ]),
      ],
      const SizedBox(height: 14),
      _section('Imágenes', [
        if (detail.imagePaths.isEmpty)
          const Text('No hay imágenes vinculadas a esta solicitud.')
        else
          for (final path in detail.imagePaths) ...[
            _ProposalImage(repository: widget.repository, path: path),
            const SizedBox(height: 10),
          ],
      ]),
      const SizedBox(height: 14),
      _section('Ubicación', [
        if (detail.location == null)
          const Text('No se pudo mostrar el punto guardado.')
        else
          _LocationMap(point: detail.location!),
      ]),
      const SizedBox(height: 14),
      _section('Historial', [
        if (detail.history.isEmpty)
          const Text('Aún no hay decisiones registradas.')
        else
          for (final event in detail.history)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusLabel(event.status),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(formatDate(event.createdAt)),
                  if (event.reason?.isNotEmpty == true)
                    Text('Motivo: ${event.reason}'),
                ],
              ),
            ),
      ]),
      const SizedBox(height: 18),
      const Text(
        'Vista de consulta. Las decisiones de revisión se incorporarán en otra etapa.',
        textAlign: TextAlign.center,
      ),
    ],
  );

  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );

  Widget _field(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Text(value),
      ],
    ),
  );
}

class _ProposalImage extends StatefulWidget {
  const _ProposalImage({required this.repository, required this.path});

  final ReviewProposalsRepository repository;
  final String path;

  @override
  State<_ProposalImage> createState() => _ProposalImageState();
}

class _ProposalImageState extends State<_ProposalImage> {
  late Future<Uint8List> _future = widget.repository.downloadImage(widget.path);

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: double.infinity,
      height: 210,
      child: FutureBuilder<Uint8List>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _future = widget.repository.downloadImage(widget.path);
                }),
                child: const Text('No se pudo cargar la imagen. Reintentar'),
              ),
            );
          }
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                const Center(child: Text('No se pudo mostrar la imagen.')),
          );
        },
      ),
    ),
  );
}

class _LocationMap extends StatelessWidget {
  const _LocationMap({required this.point});

  final LatLng point;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Material(
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _ExpandedLocationMap(point: point),
          ),
        ),
        child: SizedBox(
          height: 210,
          child: Stack(
            children: [
              IgnorePointer(child: _proposalMap(point, interactive: false)),
              const Positioned(top: 8, right: 8, child: _MapBadge()),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MapBadge extends StatelessWidget {
  const _MapBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
    ),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.open_in_full_rounded, size: 16),
          SizedBox(width: 5),
          Text('Explorar mapa', style: TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

class _ExpandedLocationMap extends StatefulWidget {
  const _ExpandedLocationMap({required this.point});

  final LatLng point;

  @override
  State<_ExpandedLocationMap> createState() => _ExpandedLocationMapState();
}

class _ExpandedLocationMapState extends State<_ExpandedLocationMap> {
  final MapController _controller = MapController();

  void _zoom(double change) {
    final camera = _controller.camera;
    final zoom = (camera.zoom + change).clamp(3.0, 19.0);
    _controller.move(camera.center, zoom);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ubicación de la solicitud')),
    body: Stack(
      children: [
        _proposalMap(widget.point, interactive: true, controller: _controller),
        Positioned(
          right: 16,
          bottom: 36,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'zoom_in',
                tooltip: 'Acercar',
                onPressed: () => _zoom(1),
                child: const Icon(Icons.add),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.small(
                heroTag: 'zoom_out',
                tooltip: 'Alejar',
                onPressed: () => _zoom(-1),
                child: const Icon(Icons.remove),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.small(
                heroTag: 'center_point',
                tooltip: 'Volver al punto',
                onPressed: () => _controller.move(widget.point, 15),
                child: const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _proposalMap(
  LatLng point, {
  required bool interactive,
  MapController? controller,
}) => FlutterMap(
  mapController: controller,
  options: MapOptions(
    initialCenter: point,
    initialZoom: 15,
    minZoom: 3,
    maxZoom: 19,
    interactionOptions: InteractionOptions(
      flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
    ),
  ),
  children: [
    TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.litos.turistar_admin',
    ),
    MarkerLayer(
      markers: [
        Marker(
          point: point,
          width: 44,
          height: 44,
          child: const Icon(Icons.location_on, size: 42, color: Colors.red),
        ),
      ],
    ),
    Positioned(
      bottom: 4,
      left: 4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white70,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(fontSize: 10),
          ),
        ),
      ),
    ),
  ],
);

String statusLabel(String status) => switch (status) {
  'pendiente_revision' => 'Pendiente de revisión',
  'en_revision' => 'En revisión',
  'cambios_solicitados' => 'Cambios solicitados',
  'rechazada' => 'Rechazada',
  'aprobada_publicada' => 'Aprobada y publicada',
  _ => status,
};

String formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/${local.year}';
}
