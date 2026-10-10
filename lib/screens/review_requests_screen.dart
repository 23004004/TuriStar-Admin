import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

class ReviewRequestsScreen extends StatefulWidget {
  const ReviewRequestsScreen({
    super.key,
    required this.repository,
    required this.role,
    this.initialStatus,
  });

  final ReviewProposalsRepository repository;
  final AdminRole role;
  final String? initialStatus;

  @override
  State<ReviewRequestsScreen> createState() => _ReviewRequestsScreenState();
}

class _ReviewRequestsScreenState extends State<ReviewRequestsScreen> {
  static const filters = <String, String?>{
    'No publicadas': null,
    'Pendiente': 'pendiente_revision',
    'En revisión': 'en_revision',
    'Cambios solicitados': 'cambios_solicitados',
    'Rechazada': 'rechazada',
    'Publicadas': 'aprobada_publicada',
  };

  String _filter = 'No publicadas';
  String _assigneeFilter = 'all';
  List<ReviewStaffMember> _reviewers = [];
  List<ReviewProposalSummary> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _error = false;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    final requestedStatus = widget.initialStatus;
    if (requestedStatus != null) {
      for (final entry in filters.entries) {
        if (entry.value == requestedStatus) {
          _filter = entry.key;
          break;
        }
      }
    }
    _load(reset: true);
    _loadReviewers();
  }

  Future<void> _loadReviewers() async {
    try {
      final reviewers = await widget.repository.reviewers();
      if (mounted) setState(() => _reviewers = reviewers);
    } catch (_) {
      // La lista de solicitudes conserva su funcionamiento si falla este filtro.
    }
  }

  String _responsibleLabel(ReviewProposalSummary proposal) {
    final published = proposal.status == 'aprobada_publicada';
    final waiting = proposal.status == 'cambios_solicitados';
    final rejected = proposal.status == 'rechazada';
    final id = proposal.responsibleId;
    if (id == null) {
      return published
          ? 'Sin aprobador registrado'
          : waiting
          ? 'Sin revisor preferente'
          : 'Sin asignar';
    }
    if (id == widget.repository.currentUserId) {
      if (published) {
        return proposal.assignedTo == null
            ? 'Aprobada por mí'
            : 'Aprobada por mí · Asignada a mí';
      }
      if (waiting) {
        return proposal.assignedTo == null
            ? 'Revisor preferente: yo'
            : 'Asignada a mí · Esperando correcciones';
      }
      if (rejected) {
        return 'Rechazada por mí · Asignada a mí';
      }
      return 'Asignada a mí';
    }
    for (final reviewer in _reviewers) {
      if (reviewer.id == id) {
        if (published) {
          return proposal.assignedTo == null
              ? 'Aprobada por ${reviewer.name}'
              : 'Aprobada por ${reviewer.name} · Asignada a ${reviewer.name}';
        }
        if (waiting) {
          return proposal.assignedTo == null
              ? 'Revisor preferente: ${reviewer.name}'
              : 'Asignada a ${reviewer.name} · Esperando correcciones';
        }
        if (rejected) {
          return 'Rechazada por ${reviewer.name} · Asignada a ${reviewer.name}';
        }
        return 'Asignada a ${reviewer.name}';
      }
    }
    if (published) {
      return proposal.assignedTo == null
          ? 'Aprobada por otro revisor'
          : 'Aprobada por otro revisor · Asignada a otro revisor';
    }
    if (waiting) {
      return proposal.assignedTo == null
          ? 'Revisor preferente: otro revisor'
          : 'Asignada a otro revisor · Esperando correcciones';
    }
    if (rejected) {
      return 'Rechazada por otro revisor · Asignada a otro revisor';
    }
    return 'Asignada a otro revisor';
  }

  void _refresh() {
    _load(reset: true);
    _loadReviewers();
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
        assignedTo: _assigneeFilter == 'mine'
            ? widget.repository.currentUserId
            : _assigneeFilter != 'all' && _assigneeFilter != 'unassigned'
            ? _assigneeFilter
            : null,
        unassigned: _assigneeFilter == 'unassigned',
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
    onRefresh: () async {
      await _load(reset: true);
      await _loadReviewers();
    },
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
          'Aquí aparecen las solicitudes pendientes, en revisión o esperando correcciones. Consulta las rechazadas en Rechazada y las aprobadas en Publicadas. Cada cuenta puede tener hasta tres revisiones asignadas.',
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
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _assigneeFilter,
          decoration: InputDecoration(
            labelText: _filter == 'Publicadas' ? 'Aprobada por' : 'Responsable',
          ),
          items: [
            const DropdownMenuItem(value: 'all', child: Text('Todas')),
            DropdownMenuItem(
              value: 'unassigned',
              child: Text(
                _filter == 'Publicadas' ? 'Sin aprobador' : 'Sin asignar',
              ),
            ),
            DropdownMenuItem(
              value: 'mine',
              child: Text(
                _filter == 'Publicadas' ? 'Aprobadas por mí' : 'Asignadas a mí',
              ),
            ),
            if (widget.role == AdminRole.admin)
              for (final reviewer in _reviewers)
                if (reviewer.id != widget.repository.currentUserId)
                  DropdownMenuItem(
                    value: reviewer.id,
                    child: Text(
                      '${reviewer.name} · ${reviewer.role} (${reviewer.active}/3)',
                    ),
                  ),
          ],
          onChanged: (value) {
            if (value == null || value == _assigneeFilter) return;
            setState(() => _assigneeFilter = value);
            _load(reset: true);
          },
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
                      '${proposal.category}\n${statusLabel(proposal.status)} · ${formatDate(proposal.createdAt)}\n${_responsibleLabel(proposal)}',
                    ),
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _ReviewProposalDetailScreen(
                        id: proposal.id,
                        repository: widget.repository,
                        role: widget.role,
                        onUpdated: _refresh,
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
    required this.role,
    required this.onUpdated,
  });

  final String id;
  final ReviewProposalsRepository repository;
  final AdminRole role;
  final VoidCallback onUpdated;

  @override
  State<_ReviewProposalDetailScreen> createState() =>
      _ReviewProposalDetailScreenState();
}

class _ReviewProposalDetailScreenState
    extends State<_ReviewProposalDetailScreen> {
  late Future<ReviewProposalDetail> _future;
  bool _assigning = false;
  bool _deciding = false;
  List<ReviewStaffMember> _reviewers = [];

  @override
  void initState() {
    super.initState();
    _reload();
    _loadReviewers();
  }

  void _reload() {
    _future = widget.repository.detail(widget.id);
  }

  Future<void> _loadReviewers() async {
    try {
      final reviewers = await widget.repository.reviewers();
      if (mounted) setState(() => _reviewers = reviewers);
    } catch (_) {
      // El detalle sigue disponible si falla la lista de personal.
    }
  }

  String _reviewerName(String id) {
    if (id == widget.repository.currentUserId) return 'mí';
    for (final reviewer in _reviewers) {
      if (reviewer.id == id) return reviewer.name;
    }
    return 'otro revisor';
  }

  String _responsibleLabel(ReviewProposalSummary proposal) {
    final id = proposal.responsibleId;
    if (proposal.status == 'aprobada_publicada') {
      return id == null
          ? 'Sin aprobador registrado'
          : proposal.assignedTo == null
          ? 'Aprobada por ${_reviewerName(id)}'
          : 'Aprobada por ${_reviewerName(id)}. Asignada a ${_reviewerName(proposal.assignedTo!)}.';
    }
    if (proposal.status == 'cambios_solicitados') {
      return id == null
          ? 'Sin revisor preferente'
          : proposal.assignedTo == null
          ? 'Revisor preferente: ${_reviewerName(id)}. No ocupa cupo mientras espera cambios.'
          : 'Asignada a ${_reviewerName(proposal.assignedTo!)}. Esperando correcciones.';
    }
    if (proposal.status == 'rechazada' && proposal.assignedTo != null) {
      return 'Rechazada por ${_reviewerName(proposal.assignedTo!)}. Asignada a ${_reviewerName(proposal.assignedTo!)}.';
    }
    if (id == null) return 'Sin responsable';
    return 'Asignada a ${_reviewerName(id)}';
  }

  String _historyLabel(ReviewHistoryEntry event) {
    if (event.status == 'correcciones_enviadas') {
      return 'Cambios realizados por el solicitante';
    }
    if (event.status == 'rechazada' && event.actorId != null) {
      return 'Rechazada por ${_reviewerName(event.actorId!)}';
    }
    if (event.status != 'asignacion') return statusLabel(event.status);
    if (event.reviewerId == null) return 'Revisión liberada';
    if (event.previousReviewerId != null) {
      return 'Reasignada a ${_reviewerName(event.reviewerId!)}';
    }
    return 'Asignada a ${_reviewerName(event.reviewerId!)}';
  }

  Future<void> _unassign(ReviewProposalDetail detail) async {
    if (_assigning ||
        _deciding ||
        widget.role != AdminRole.admin ||
        detail.summary.assignedTo == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desasignar revisión'),
        content: Text(
          '¿Quitar a ${_reviewerName(detail.summary.assignedTo!)} de «${detail.summary.name}»?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desasignar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _assigning = true);
    try {
      await widget.repository.unassign(widget.id);
      if (!mounted) return;
      setState(_reload);
      _loadReviewers();
      widget.onUpdated();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Revisión desasignada.')));
    } catch (error) {
      if (!mounted) return;
      final message = error is PostgrestException
          ? error.message
          : 'No se pudo desasignar la revisión.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _assign(ReviewProposalDetail detail) async {
    if (_assigning || _deciding) return;
    final isAdmin = widget.role == AdminRole.admin;
    String? reviewerId;
    if (isAdmin) {
      try {
        final reviewers = await widget.repository.reviewers();
        if (!mounted) return;
        reviewerId = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Asignar revisión'),
            children: [
              for (final reviewer in reviewers)
                if (reviewer.id != detail.summary.authorId)
                  SimpleDialogOption(
                    onPressed:
                        reviewer.active >= 3 &&
                            reviewer.id != detail.summary.assignedTo
                        ? null
                        : () => Navigator.pop(context, reviewer.id),
                    child: Text(
                      '${reviewer.name} · ${reviewer.role} · ${reviewer.active}/3 asignadas',
                    ),
                  ),
            ],
          ),
        );
        if (reviewerId == null) return;
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No se pudo cargar el personal de revisión.'),
            ),
          );
        }
        return;
      }
    }
    setState(() => _assigning = true);
    try {
      await widget.repository.assign(widget.id, reviewerId: reviewerId);
      if (!mounted) return;
      setState(_reload);
      if (isAdmin) _loadReviewers();
      widget.onUpdated();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Revisión asignada.')));
    } catch (error) {
      if (!mounted) return;
      final message = error is PostgrestException
          ? error.message
          : 'No se pudo asignar la revisión.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<String?> _askReason(String status) async {
    var reason = '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            status == 'cambios_solicitados'
                ? 'Solicitar cambios'
                : 'Rechazar propuesta',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'El motivo será visible para quien envió la propuesta.',
              ),
              const SizedBox(height: 12),
              TextField(
                autofocus: true,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Motivo',
                  helperText: 'Mínimo 10 caracteres',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => setDialogState(() => reason = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: reason.trim().length < 10
                  ? null
                  : () => Navigator.pop(context, reason.trim()),
              child: Text(
                status == 'cambios_solicitados'
                    ? 'Enviar solicitud'
                    : 'Rechazar',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decide(ReviewProposalDetail detail, String status) async {
    if (_assigning ||
        _deciding ||
        detail.summary.status != 'en_revision' ||
        detail.summary.assignedTo != widget.repository.currentUserId ||
        detail.summary.authorId == widget.repository.currentUserId) {
      return;
    }

    String? reason;
    if (status == 'aprobada_publicada') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Aprobar y publicar'),
          content: Text(
            '«${detail.summary.name}» aparecerá como lugar público si se completa la aprobación.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aprobar y publicar'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else {
      reason = await _askReason(status);
      if (reason == null) return;
    }
    if (!mounted) return;

    setState(() => _deciding = true);
    try {
      await widget.repository.decide(widget.id, status: status, reason: reason);
      if (!mounted) return;
      setState(_reload);
      widget.onUpdated();
      final message = switch (status) {
        'cambios_solicitados' => 'Se solicitaron cambios.',
        'rechazada' => 'Propuesta rechazada.',
        _ => 'Propuesta aprobada y publicada.',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      final message = error is PostgrestException
          ? error.message
          : 'No se pudo registrar la decisión.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _deciding = false);
    }
  }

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
      const SizedBox(height: 6),
      Text(_responsibleLabel(detail.summary)),
      if (detail.summary.status == 'pendiente_revision' ||
          (widget.role == AdminRole.admin &&
              (detail.summary.status == 'en_revision' ||
                  detail.summary.status == 'cambios_solicitados'))) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              _assigning ||
                  _deciding ||
                  (widget.role != AdminRole.admin &&
                      detail.summary.authorId ==
                          widget.repository.currentUserId)
              ? null
              : () => _assign(detail),
          icon: const Icon(Icons.assignment_ind_outlined),
          label: Text(
            _assigning
                ? 'Asignando...'
                : widget.role == AdminRole.admin
                ? 'Asignar o reasignar'
                : 'Reclamar revisión',
          ),
        ),
      ],
      if (widget.role == AdminRole.admin &&
          detail.summary.assignedTo != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _assigning || _deciding ? null : () => _unassign(detail),
          child: const Text('Desasignar revisión'),
        ),
      ],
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
      if (detail.summary.status == 'en_revision' &&
          detail.summary.assignedTo == widget.repository.currentUserId &&
          detail.summary.authorId != widget.repository.currentUserId) ...[
        const SizedBox(height: 18),
        _decisionSection(detail),
      ],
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
                    _historyLabel(event),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(formatDate(event.createdAt)),
                  if (event.reason?.isNotEmpty == true)
                    Text('Motivo: ${event.reason}'),
                ],
              ),
            ),
      ]),
    ],
  );

  Widget _decisionSection(ReviewProposalDetail detail) {
    final colors = Theme.of(context).colorScheme;
    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      alignment: Alignment.center,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Decisión de revisión',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Después de revisar los datos, las imágenes y la ubicación, elige una acción.',
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              style: buttonStyle,
              onPressed: _deciding
                  ? null
                  : () => _decide(detail, 'cambios_solicitados'),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Solicitar cambios'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: buttonStyle.copyWith(
                foregroundColor: WidgetStatePropertyAll(colors.error),
                side: WidgetStatePropertyAll(BorderSide(color: colors.error)),
              ),
              onPressed: _deciding ? null : () => _decide(detail, 'rechazada'),
              icon: const Icon(Icons.block_outlined),
              label: const Text('Rechazar'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                alignment: Alignment.center,
              ),
              onPressed: _deciding
                  ? null
                  : () => _decide(detail, 'aprobada_publicada'),
              icon: const Icon(Icons.publish_outlined),
              label: Text(
                _deciding ? 'Guardando decisión...' : 'Aprobar y publicar',
              ),
            ),
          ],
        ),
      ),
    );
  }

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
