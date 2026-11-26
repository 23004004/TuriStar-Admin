import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/excursion_moderation_repository.dart';
import 'package:turistar_admin/screens/excursion_moderation_screen.dart';

void main() {
  for (final isAdmin in [false, true]) {
    testWidgets(
      'consulta y aplica el permiso de moderación (admin: $isAdmin)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final repository = _ModerationRepository();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.4)),
              child: child!,
            ),
            home: Scaffold(
              body: ExcursionModerationScreen(
                repository: repository,
                canUnpublish: isAdmin,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Salida ficticia'));
        await tester.pumpAndSettle();
        expect(find.text('Destino de prueba'), findsOneWidget);
        final unpublish = find.text('Despublicar');
        if (!isAdmin) {
          expect(unpublish, findsNothing);
          return;
        }

        await tester.tap(unpublish);
        await tester.pumpAndSettle();
        final confirm = find.widgetWithText(FilledButton, 'Despublicar');
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.text('Ingresa un motivo.'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField), 'Motivo de prueba');
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(repository.reason, 'Motivo de prueba');
        expect(find.text('Despublicada'), findsOneWidget);
      },
    );
  }
}

class _ModerationRepository implements ExcursionModerationRepository {
  String? reason;

  @override
  Future<List<Map<String, dynamic>>> list(int offset) async => [
    {
      'id': 'trip',
      'titulo': 'Salida ficticia',
      'organizador': 'Organización ficticia',
      'estado': reason == null ? 'publicada' : 'despublicada',
      'destino': 'Destino de prueba',
      'salida_en': '2099-11-25T14:00:00Z',
      'aforo': 15,
      'motivo': reason,
    },
  ];

  @override
  Future<void> unpublish(String id, String reason) async {
    if (id == 'trip') this.reason = reason;
  }
}
