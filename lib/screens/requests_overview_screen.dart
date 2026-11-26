import 'package:flutter/material.dart';
import 'package:turistar_admin/data/requests_overview_repository.dart';
import 'package:turistar_admin/widgets/review_status_badge.dart';

class RequestsOverviewScreen extends StatelessWidget {
  const RequestsOverviewScreen({
    super.key,
    required this.repository,
    required this.openPlaces,
    required this.openExcursions,
  });

  final RequestsOverviewRepository repository;
  final VoidCallback openPlaces;
  final VoidCallback openExcursions;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
    children: [
      Text(
        '¿Qué deseas revisar?',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 16),
      _RequestsCard(
        title: 'Lugares turísticos',
        icon: Icons.place_outlined,
        loadCounts: repository.places,
        onTap: openPlaces,
      ),
      const SizedBox(height: 12),
      _RequestsCard(
        title: 'Excursiones',
        icon: Icons.hiking_rounded,
        loadCounts: repository.excursions,
        onTap: openExcursions,
      ),
    ],
  );
}

class _RequestsCard extends StatefulWidget {
  const _RequestsCard({
    required this.title,
    required this.icon,
    required this.loadCounts,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Future<RequestCounts> Function() loadCounts;
  final VoidCallback onTap;

  @override
  State<_RequestsCard> createState() => _RequestsCardState();
}

class _RequestsCardState extends State<_RequestsCard> {
  late Future<RequestCounts> _counts = widget.loadCounts();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(widget.icon, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              const SizedBox(height: 12),
              FutureBuilder<RequestCounts>(
                future: _counts,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.data case final counts?) {
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ReviewStatusBadge(
                          label:
                              '${counts.pending} ${counts.pending == 1 ? 'pendiente' : 'pendientes'}',
                          tone: ReviewStatusTone.pending,
                        ),
                        ReviewStatusBadge(
                          label:
                              '${counts.approved} ${counts.approved == 1 ? 'aprobada' : 'aprobadas'}',
                          tone: ReviewStatusTone.approved,
                        ),
                        ReviewStatusBadge(
                          label:
                              '${counts.rejected} ${counts.rejected == 1 ? 'rechazada' : 'rechazadas'}',
                          tone: ReviewStatusTone.rejected,
                        ),
                      ],
                    );
                  }
                  return Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('No se pudieron cargar los conteos.'),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _counts = widget.loadCounts();
                          });
                        },
                        child: const Text('Reintentar'),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
