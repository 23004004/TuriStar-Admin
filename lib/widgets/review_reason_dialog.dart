import 'package:flutter/material.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';

Future<String?> showReviewReasonDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String confirmLabel,
  required String description,
}) {
  var reason = '';
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AppDialog(
        icon: icon,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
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
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
}
