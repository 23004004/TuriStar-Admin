import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';

void main() {
  testWidgets(
    'modal compartido separa subtítulo y contenido en pantalla estrecha',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const subtitle =
          'Añade un nuevo tipo dentro de la categoría Museos y centros culturales.';
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AppDialog(
                    title: Text('Nuevo tipo'),
                    subtitle: subtitle,
                    content: Text('Contenido del formulario'),
                    actions: [
                      TextButton(onPressed: null, child: Text('Cancelar')),
                    ],
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.text(subtitle)).dy,
        lessThan(tester.getTopLeft(find.text('Contenido del formulario')).dy),
      );
    },
  );
}
