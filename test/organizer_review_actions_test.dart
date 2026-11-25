import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turistar_admin/screens/organizer_review_actions.dart';

void main() {
  for (final decision in OrganizerReviewDecision.values) {
    testWidgets('${decision.label} requiere un motivo', (tester) async {
      final recorded = <(OrganizerReviewDecision, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganizerReviewActions(
              canDecide: true,
              onDecision: (decision, reason) async {
                recorded.add((decision, reason));
              },
            ),
          ),
        ),
      );

      await tester.tap(find.widgetWithText(OutlinedButton, decision.label));
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(FilledButton, decision.confirmLabel);

      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  breve  ');
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.enterText(
        find.byType(TextField),
        '  Motivo del expediente ficticio.  ',
      );
      await tester.pump();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(recorded, [(decision, 'Motivo del expediente ficticio.')]);
    });
  }

  testWidgets('oculta las decisiones cuando falta autorización', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerReviewActions(
            canDecide: false,
            onDecision: (_, _) async => fail('No debe registrar una decisión'),
          ),
        ),
      ),
    );
    expect(find.byType(OutlinedButton), findsNothing);
  });
}
