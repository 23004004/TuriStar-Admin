import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/organizer_review_repository.dart';
import 'package:turistar_admin/screens/organizer_review_actions.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';
import 'package:turistar_admin/widgets/review_queue_card.dart';
import 'package:turistar_admin/widgets/review_status_badge.dart';

String _stateName(String state) => switch (state) {
  'pendiente_revision' => 'Pendiente de revisión',
  'en_revision' => 'En revisión',
  'cambios_solicitados' => 'Cambios solicitados',
  'aprobada' => 'Aprobada',
  'rechazada' => 'Rechazada',
  'enviada' => 'Enviada',
  'reenviada' => 'Reenviada',
  'asignada' => 'Revisión asignada',
  'reasignada' => 'Revisión reasignada',
  'desasignada' => 'Revisión desasignada',
  _ => 'Estado desconocido',
};

ReviewStatusTone _reviewTone(String status) => switch (status) {
  'aprobada' => ReviewStatusTone.approved,
  'rechazada' => ReviewStatusTone.rejected,
  'en_revision' => ReviewStatusTone.inReview,
  _ => ReviewStatusTone.pending,
};

String _kindName(String kind) =>
    kind == 'organizacion' ? 'Organización' : 'Persona independiente';

class OrganizerReviewScreen extends StatefulWidget {
  const OrganizerReviewScreen({
    required this.repository,
    required this.role,
    super.key,
  });

  final OrganizerReviewRepository repository;
  final AdminRole role;

  @override
  State<OrganizerReviewScreen> createState() => _OrganizerReviewScreenState();
}

enum _AssignmentAction { assign, unassign }

class _OrganizerReviewScreenState extends State<OrganizerReviewScreen> {
  static const _cards = {
    OrganizerReviewQueue.mine: (
      'Mis revisiones',
      'Expedientes en curso a tu cargo',
      Icons.assignment_ind_outlined,
    ),
    OrganizerReviewQueue.unassigned: (
      'Sin responsable',
      'Expedientes disponibles para revisar',
      Icons.assignment_outlined,
    ),
    OrganizerReviewQueue.all: (
      'Todo en curso',
      'Expedientes sin decisión final',
      Icons.pending_actions_outlined,
    ),
    OrganizerReviewQueue.team: (
      'Equipo',
      'Revisiones en curso por persona',
      Icons.groups_outlined,
    ),
    OrganizerReviewQueue.approved: (
      'Aprobadas',
      'Expedientes con habilitación aprobada',
      Icons.verified_outlined,
    ),
    OrganizerReviewQueue.rejected: (
      'Rechazadas',
      'Expedientes con decisión de rechazo',
      Icons.block_outlined,
    ),
  };

  OrganizerReviewQueue? _queue = OrganizerReviewQueue.mine;
  String? _teamReviewer;
  bool _loading = true;
  bool _mutating = false;
  bool _more = false;
  String? _error;
  int _requestVersion = 0;
  List<Map<String, dynamic>> _rows = [];
  late Future<OrganizerReviewQuota> _quota = widget.repository.quota();
  Future<List<Map<String, dynamic>>>? _team;

  bool get _admin => widget.role == AdminRole.admin;

  String _reviewerLabel(Map<String, dynamic> reviewer) {
    final name = reviewer['nombre'] as String;
    return _admin && reviewer['id'] == widget.repository.currentUserId
        ? '$name (Yo)'
        : name;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _selectQueue(OrganizerReviewQueue queue) {
    setState(() {
      _queue = _queue == queue ? null : queue;
      _rows = [];
      _loading = false;
      _more = false;
      _error = null;
      if (_queue == OrganizerReviewQueue.team) {
        _team = widget.repository.team();
        _teamReviewer = null;
      }
      if (_queue == OrganizerReviewQueue.mine) {
        _quota = widget.repository.quota();
      }
    });
    _load();
  }

  Future<void> _refresh() async {
    setState(() {
      if (_queue == OrganizerReviewQueue.mine) {
        _quota = widget.repository.quota();
      }
      if (_queue == OrganizerReviewQueue.team) _team = widget.repository.team();
    });
    await _load();
  }

  Future<void> _load({bool append = false}) async {
    final version = ++_requestVersion;
    final queue = _queue;
    if (!mounted ||
        queue == null ||
        (queue == OrganizerReviewQueue.team && _teamReviewer == null)) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      if (!append) {
        _rows = [];
        _more = false;
      }
    });
    try {
      final rows = await widget.repository.queue(
        queue: queue,
        offset: _rows.length,
        reviewerId: queue == OrganizerReviewQueue.team ? _teamReviewer : null,
      );
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _rows = [..._rows, ...rows];
        _more = rows.length == OrganizerReviewRepository.pageSize;
      });
    } catch (_) {
      if (mounted && version == _requestVersion) {
        setState(() => _error = 'No se pudo cargar la bandeja.');
      }
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _loading = false);
      }
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AppDialog(
          icon: Icons.assignment_ind_outlined,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(title),
            ),
          ],
        ),
      ) ==
      true;

  Future<bool> _changeAssignment(Future<void> Function() action) async {
    if (_mutating || !mounted) return false;
    setState(() => _mutating = true);
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) {
        final message = error is PostgrestException
            ? error.message
            : 'No se pudo actualizar la asignación.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
      return false;
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    if (row['puede_reclamar'] == true) {
      final confirmed = await _confirm(
        'Tomar revisión',
        'El expediente quedará asignado a tu cuenta.',
      );
      if (!confirmed || !mounted) return;
      final claimed = await _changeAssignment(
        () => widget.repository.claim(id),
      );
      if (!mounted) return;
      if (!claimed) {
        await _refresh();
        return;
      }
      setState(() => _queue = OrganizerReviewQueue.mine);
    } else if (row['puede_abrir'] != true) {
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _OrganizerReviewDetail(id: id, repository: widget.repository),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _manageAssignment(
    Map<String, dynamic> row,
    _AssignmentAction action,
  ) async {
    final id = row['id'] as String;
    if (action == _AssignmentAction.unassign) {
      final confirmed = await _confirm(
        'Desasignar revisión',
        'Se liberará el cupo de la persona asignada.',
      );
      if (!confirmed || !mounted) return;
      await _changeAssignment(() => widget.repository.assign(id, null));
    } else {
      final reviewer = await _chooseReviewer(row['revisor_id'] as String?);
      if (reviewer == null || !mounted) return;
      await _changeAssignment(() => widget.repository.assign(id, reviewer));
    }
    if (mounted) await _refresh();
  }

  Future<String?> _chooseReviewer(String? assignedId) {
    final choices = (widget.repository.team(), widget.repository.quota()).wait;
    return showDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.groups_outlined,
        title: const Text('Asignar o reasignar'),
        content: FutureBuilder(
          future: choices,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final data = snapshot.data;
            if (data == null) {
              return const Text('No se pudo consultar el equipo.');
            }
            final (members, limit) = data;
            if (members.isEmpty) {
              return const Text('No hay personas revisoras activas.');
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final member in members)
                  ListTile(
                    title: Text(_reviewerLabel(member)),
                    subtitle: Text(
                      '${member['activas']} de ${limit.limit} revisiones en curso',
                    ),
                    enabled:
                        member['id'] != assignedId &&
                        (member['activas'] as int) < limit.limit,
                    onTap: () => Navigator.pop(context, member['id'] as String),
                  ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      if (!_loading && !_mutating) await _refresh();
    },
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        for (final entry in _cards.entries)
          if (_admin || entry.key != OrganizerReviewQueue.team)
            ReviewQueueCard(
              title: entry.value.$1,
              subtitle: entry.value.$2,
              icon: entry.value.$3,
              selected: _queue == entry.key,
              onTap: () {
                if (!_mutating) _selectQueue(entry.key);
              },
              contents: _queue == entry.key
                  ? _queueContents(entry.key)
                  : const [],
            ),
      ],
    ),
  );

  List<Widget> _queueContents(OrganizerReviewQueue queue) => [
    if (queue == OrganizerReviewQueue.mine) ...[
      FutureBuilder<OrganizerReviewQuota>(
        future: _quota,
        builder: (context, snapshot) {
          if (snapshot.data case final quota?) {
            return Text(
              'Revisiones en curso: ${quota.active} de ${quota.limit}',
            );
          }
          return snapshot.hasError
              ? const Text('No se pudo consultar el cupo.')
              : const LinearProgressIndicator();
        },
      ),
      const SizedBox(height: 12),
    ],
    if (queue == OrganizerReviewQueue.team) _teamPicker(),
    if (_loading) const LinearProgressIndicator(),
    if (_error case final error?)
      ListTile(
        title: Text(error),
        trailing: TextButton(
          onPressed: () => _load(),
          child: const Text('Reintentar'),
        ),
      ),
    if (!_loading &&
        _error == null &&
        _rows.isEmpty &&
        (queue != OrganizerReviewQueue.team || _teamReviewer != null))
      const ListTile(title: Text('No hay expedientes en esta bandeja.')),
    for (final row in _rows) _queueRow(row, queue),
    if (_more && !_loading)
      TextButton(
        onPressed: () => _load(append: true),
        child: const Text('Cargar más'),
      ),
  ];

  Widget _teamPicker() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _team,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      final members = snapshot.data;
      if (members == null) {
        return ListTile(
          title: const Text('No se pudo consultar el equipo.'),
          trailing: TextButton(
            onPressed: _refresh,
            child: const Text('Reintentar'),
          ),
        );
      }
      if (members.isEmpty) {
        return const Text('No hay personas revisoras activas.');
      }
      return DropdownButtonFormField<String>(
        key: ValueKey(_teamReviewer),
        initialValue: members.any((member) => member['id'] == _teamReviewer)
            ? _teamReviewer
            : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Persona revisora'),
        items: [
          for (final member in members)
            DropdownMenuItem(
              value: member['id'] as String,
              child: Text(
                '${_reviewerLabel(member)} · ${member['activas']} en curso',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _loading || _mutating
            ? null
            : (id) {
                setState(() => _teamReviewer = id);
                _load();
              },
      );
    },
  );

  Widget _queueRow(Map<String, dynamic> row, OrganizerReviewQueue queue) {
    final actionable =
        row['puede_abrir'] == true || row['puede_reclamar'] == true;
    final canAssign =
        _admin &&
        queue != OrganizerReviewQueue.approved &&
        queue != OrganizerReviewQueue.rejected;
    final name = row['nombre_revisor'] as String?;
    final status = row['estado'] as String;
    return Card(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(_kindName(row['modalidad'] as String)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            ReviewStatusBadge(
              label: _stateName(status),
              tone: _reviewTone(status),
            ),
            const SizedBox(height: 4),
            Text('Expediente ${(row['id'] as String).substring(0, 8)}'),
            if (name != null && name.isNotEmpty) Text('Responsable: $name'),
          ],
        ),
        trailing: canAssign
            ? PopupMenuButton<_AssignmentAction>(
                tooltip: 'Gestionar asignación',
                enabled: !_loading && !_mutating,
                onSelected: (action) => _manageAssignment(row, action),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _AssignmentAction.assign,
                    child: Text('Asignar o reasignar'),
                  ),
                  if (row['revisor_id'] != null)
                    const PopupMenuItem(
                      value: _AssignmentAction.unassign,
                      child: Text('Desasignar revisión'),
                    ),
                ],
              )
            : actionable
            ? const Icon(Icons.chevron_right_rounded)
            : null,
        onTap: _loading || _mutating || !actionable ? null : () => _open(row),
      ),
    );
  }
}

const _reviewFields = {
  'responsable': 'Responsable',
  'departamento_codigo': 'Departamento',
  'direccion_exacta': 'Dirección exacta',
  'municipio_operacion': 'Municipio y departamento',
  'direccion_comercial': 'Dirección comercial',
  'telefono': 'Teléfono de contacto',
  'nit': 'NIT de la organización',
  'experiencia': 'Experiencia',
  'referencias': 'Referencias',
  'transporte': 'Transporte',
  'emergencias': 'Emergencias',
  'representacion': 'Representación',
  'acreditacion': 'Registro, permiso o acreditación',
};

String _evidenceLabel(String path) {
  final category = path.split('/').last.split('-').first;
  return switch (category) {
    'identidad' => 'Documento de identidad anterior',
    'dpi_frente' => 'Frente del DPI',
    'dpi_reverso' => 'Reverso del DPI',
    'pasaporte' => 'Pasaporte',
    'registro' => 'Registro, acreditación o RTU',
    'representacion' => 'Patente o nombramiento',
    'otra' || 'otra_descrita' => 'Otra evidencia',
    _ => 'Evidencia',
  };
}

class _OrganizerReviewDetail extends StatefulWidget {
  const _OrganizerReviewDetail({required this.id, required this.repository});

  final String id;
  final OrganizerReviewRepository repository;

  @override
  State<_OrganizerReviewDetail> createState() => _OrganizerReviewDetailState();
}

class _OrganizerReviewDetailState extends State<_OrganizerReviewDetail> {
  late Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _detail =
      _fetch();

  Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _fetch() async {
    final detail = await widget.repository.detail(widget.id);
    final history = await widget.repository.history(widget.id);
    return (detail, history);
  }

  Future<void> _decide(
    int version,
    OrganizerReviewDecision decision,
    String reason,
  ) async {
    await widget.repository.decide(widget.id, version, decision.status, reason);
    if (mounted) _reloadDetail();
  }

  void _reloadDetail() {
    setState(() {
      _detail = _fetch();
    });
  }

  void _viewFile(String path, String label) {
    showDialog<void>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.description_outlined,
        title: Text(label),
        content: FutureBuilder<Uint8List>(
          future: widget.repository.download(path),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('No se pudo abrir el archivo.');
            }
            final data = snapshot.data;
            if (data == null) return const LinearProgressIndicator();
            return Image.memory(
              data,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('La imagen no se puede mostrar.'),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Expediente de organizador')),
    body: FutureBuilder(
      future: _detail,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data;
        if (data == null) {
          return Center(
            child: TextButton(
              onPressed: _reloadDetail,
              child: const Text('No se pudo cargar. Reintentar'),
            ),
          );
        }
        final (detail, history) = data;
        final submitted = detail['ultimo_envio'] as Map<String, dynamic>;
        final fields = submitted['datos'] as Map<String, dynamic>;
        final files = List<String>.from(submitted['archivos'] as List);
        final evidenceDescriptions = Map<String, String>.from(
          submitted['descripciones_evidencia'] as Map? ?? const {},
        );
        final status = detail['estado'] as String;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              fields['nombre'] as String,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              '${_kindName(submitted['modalidad'] as String)} · ${_stateName(status)}',
            ),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('Correo verificado'),
              subtitle: Text(submitted['correo_verificado'] as String),
            ),
            for (final email in List<String>.from(
              submitted['correos_adicionales'] as List? ?? const [],
            ))
              ListTile(
                title: const Text('Correo adicional'),
                subtitle: Text(email),
              ),
            for (final entry in _reviewFields.entries)
              if (fields[entry.key] case final String value
                  when value.isNotEmpty)
                ListTile(
                  title: Text(entry.value),
                  subtitle: Text(switch (entry.key) {
                    'telefono' => '+502 $value',
                    'departamento_codigo' when value == '010' =>
                      '$value · Guatemala',
                    _ => value,
                  }),
                ),
            const Divider(),
            for (var index = 0; index < files.length; index++)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(
                  evidenceDescriptions[files[index]] ??
                      _evidenceLabel(files[index]),
                ),
                onTap: () => _viewFile(
                  files[index],
                  evidenceDescriptions[files[index]] ??
                      _evidenceLabel(files[index]),
                ),
              ),
            OrganizerReviewActions(
              canDecide: status == 'en_revision',
              onDecision: (decision, reason) =>
                  _decide(detail['version'] as int, decision, reason),
            ),
            const Divider(),
            Text('Historial', style: Theme.of(context).textTheme.titleMedium),
            for (final entry in history)
              ListTile(
                title: Text(_stateName(entry['accion'] as String)),
                subtitle: Text(
                  [
                    MaterialLocalizations.of(context).formatShortDate(
                      DateTime.parse(entry['creado_en'] as String).toLocal(),
                    ),
                    if (entry['motivo'] case final String reason) reason,
                  ].join('\n'),
                ),
              ),
          ],
        );
      },
    ),
  );
}
