import 'package:flutter/material.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/excursion_moderation_repository.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';
import 'package:turistar_admin/widgets/review_status_badge.dart';

class ExcursionModerationScreen extends StatefulWidget {
  const ExcursionModerationScreen({
    required this.repository,
    required this.canUnpublish,
    super.key,
  });

  final ExcursionModerationRepository repository;
  final bool canUnpublish;

  @override
  State<ExcursionModerationScreen> createState() =>
      _ExcursionModerationScreenState();
}

class _ExcursionModerationScreenState extends State<ExcursionModerationScreen> {
  final _trips = <Map<String, dynamic>>[];
  bool _loading = false;
  bool _failed = false;
  bool _more = false;
  String? _unpublishing;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.repository.list(reset ? 0 : _trips.length);
      if (!mounted) return;
      setState(() {
        if (reset) _trips.clear();
        _trips.addAll(page);
        _more = page.length == SupabaseExcursionModerationRepository.pageSize;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unpublish(Map<String, dynamic> trip) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _UnpublishDialog(title: trip['titulo'] as String),
    );
    if (!mounted || reason == null) return;
    final id = trip['id'] as String;
    setState(() => _unpublishing = id);
    try {
      await widget.repository.unpublish(id, reason);
      if (!mounted) return;
      setState(() {
        trip['estado'] = 'despublicada';
        trip['motivo'] = reason;
      });
    } catch (_) {
      if (mounted) _message('No se pudo despublicar la salida.');
      return;
    } finally {
      if (mounted) setState(() => _unpublishing = null);
    }
    _message('Salida despublicada.');
    await _load(reset: true);
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _date(String value) {
    final date = DateTime.parse(value)
        .toUtc()
        .subtract(const Duration(hours: 6));
    String twoDigits(int part) => part.toString().padLeft(2, '0');
    return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}, '
        '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.medium),
        children: [
          for (final trip in _trips)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.small),
              child: ExpansionTile(
                leading: const Icon(
                  Icons.directions_bus_outlined,
                  color: AppColors.blue,
                ),
                title: Text(
                  trip['titulo'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.xSmall,
                  ),
                  child: Wrap(
                    spacing: AppSpacing.xSmall,
                    runSpacing: AppSpacing.xSmall,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(trip['organizador'] as String),
                      ReviewStatusBadge(
                        label: trip['estado'] == 'publicada'
                            ? 'Publicada'
                            : 'Despublicada',
                        tone: trip['estado'] == 'publicada'
                            ? ReviewStatusTone.approved
                            : ReviewStatusTone.rejected,
                      ),
                    ],
                  ),
                ),
                children: [
                  ListTile(
                    title: const Text('Destino'),
                    subtitle: Text(trip['destino'] as String),
                  ),
                  ListTile(
                    title: const Text('Salida (Guatemala)'),
                    subtitle: Text(_date(trip['salida_en'] as String)),
                  ),
                  ListTile(
                    title: const Text('Aforo total'),
                    subtitle: Text('${trip['aforo']}'),
                  ),
                  if (trip['motivo'] case final String reason)
                    ListTile(
                      title: const Text('Motivo de despublicación'),
                      subtitle: Text(reason),
                    ),
                  if (widget.canUnpublish && trip['estado'] == 'publicada')
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.small),
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: _unpublishing == null
                            ? () => _unpublish(trip)
                            : null,
                        icon: const Icon(Icons.visibility_off_outlined),
                        label: const Text('Despublicar'),
                      ),
                    ),
                ],
              ),
            ),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_failed)
            ListTile(
              title: const Text('No se pudieron consultar las excursiones.'),
              trailing: TextButton(
                onPressed: () => _load(reset: true),
                child: const Text('Reintentar'),
              ),
            ),
          if (_trips.isEmpty && !_loading && !_failed)
            const ListTile(
              title: Text('Aún no hay salidas publicadas o despublicadas.'),
            ),
          if (_more && !_loading && !_failed)
            TextButton(
              onPressed: () => _load(reset: false),
              child: const Text('Cargar más'),
            ),
        ],
      ),
    );
  }
}

class _UnpublishDialog extends StatefulWidget {
  const _UnpublishDialog({required this.title});
  final String title;

  @override
  State<_UnpublishDialog> createState() => _UnpublishDialogState();
}

class _UnpublishDialogState extends State<_UnpublishDialog> {
  final _form = GlobalKey<FormState>();
  String _reason = '';

  @override
  Widget build(BuildContext context) => AppDialog(
    title: const Text('Despublicar salida'),
    subtitle: widget.title,
    icon: Icons.visibility_off_outlined,
    destructive: true,
    content: Form(
      key: _form,
      child: TextFormField(
        decoration: const InputDecoration(labelText: 'Motivo'),
        maxLength: 500,
        maxLines: 3,
        onChanged: (text) => _reason = text.trim(),
        validator: (_) => _reason.isEmpty ? 'Ingresa un motivo.' : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.of(context).pop(_reason);
          }
        },
        child: const Text('Despublicar'),
      ),
    ],
  );
}
