import 'package:flutter/material.dart';
import 'package:turistar_admin/widgets/review_reason_dialog.dart';

enum OrganizerReviewDecision {
  requestChanges(
    'cambios_solicitados',
    'Solicitar cambios',
    'Enviar solicitud',
    Icons.edit_note_outlined,
  ),
  approve('aprobada', 'Aprobar', 'Aprobar', Icons.verified_outlined),
  reject('rechazada', 'Rechazar', 'Rechazar', Icons.block_outlined);

  const OrganizerReviewDecision(
    this.status,
    this.label,
    this.confirmLabel,
    this.icon,
  );

  final String status;
  final String label;
  final String confirmLabel;
  final IconData icon;
}

class OrganizerReviewActions extends StatefulWidget {
  const OrganizerReviewActions({
    super.key,
    required this.onDecision,
    required this.canDecide,
  });

  final Future<void> Function(OrganizerReviewDecision decision, String reason)
  onDecision;
  final bool canDecide;

  @override
  State<OrganizerReviewActions> createState() => _OrganizerReviewActionsState();
}

class _OrganizerReviewActionsState extends State<OrganizerReviewActions> {
  bool _busy = false;
  bool _error = false;

  Future<void> _decide(OrganizerReviewDecision decision) async {
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      final reason = await showReviewReasonDialog(
        context,
        icon: decision.icon,
        title: decision.label,
        confirmLabel: decision.confirmLabel,
        description: 'El motivo será visible para quien envió la solicitud.',
      );
      if (mounted && widget.canDecide && reason != null) {
        await widget.onDecision(decision, reason);
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canDecide) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final decision in OrganizerReviewDecision.values)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _decide(decision),
                icon: Icon(decision.icon),
                label: Text(decision.label),
              ),
          ],
        ),
        if (_error)
          Text(
            'No se pudo registrar la decisión. Vuelve a intentarlo.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
