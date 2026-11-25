import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:turistar_admin/data/organizer_review_repository.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';

class OrganizerReviewQuotaSettings extends StatefulWidget {
  const OrganizerReviewQuotaSettings({required this.repository, super.key});
  final OrganizerReviewRepository repository;

  @override
  State<OrganizerReviewQuotaSettings> createState() =>
      _OrganizerReviewQuotaSettingsState();
}

class _OrganizerReviewQuotaSettingsState
    extends State<OrganizerReviewQuotaSettings> {
  late Future<OrganizerReviewQuota> _quota = widget.repository.quota();
  bool _saving = false;

  Future<void> _edit(int limit) async {
    int? nextLimit = limit;
    final updated = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AppDialog(
          title: const Text('Cambiar cupo de excursiones'),
          icon: Icons.assignment_outlined,
          content: TextFormField(
            initialValue: '$limit',
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 10,
            decoration: const InputDecoration(
              labelText: 'Revisiones activas por persona',
              helperText: 'Mínimo 1',
            ),
            onChanged: (value) => setDialogState(() {
              nextLimit = int.tryParse(value);
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed:
                  (nextLimit ?? 0) < 1 ||
                      (nextLimit ?? 0) > 2147483647 ||
                      nextLimit == limit
                  ? null
                  : () => Navigator.of(context).pop(nextLimit),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _saving = true);
    try {
      final quota = await widget.repository.quota(newLimit: updated);
      if (mounted) {
        setState(() {
          _quota = Future.value(quota);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo actualizar el cupo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<OrganizerReviewQuota>(
    future: _quota,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snapshot.data case final quota?) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cupo por persona: ${quota.limit}'),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _saving ? null : () => _edit(quota.limit),
              child: const Text('Cambiar cupo'),
            ),
            if (_saving) const LinearProgressIndicator(),
          ],
        );
      }
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('No se pudo consultar el cupo.'),
        trailing: TextButton(
          onPressed: () => setState(() {
            _quota = widget.repository.quota();
          }),
          child: const Text('Reintentar'),
        ),
      );
    },
  );
}
