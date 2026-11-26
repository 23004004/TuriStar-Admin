import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/organizer_review_repository.dart';
import 'package:turistar_admin/screens/organizer_review_screen.dart';

class _Repository implements OrganizerReviewRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  final id = '10000000-0000-4000-8000-000000000001';
  var state = 'pendiente_revision';
  String? reviewer;
  String get otherEvidencePath => '$id/otra_descrita-prueba.png';

  @override
  String get currentUserId => 'mine';

  @override
  Future<List<Map<String, dynamic>>> queue({
    required OrganizerReviewQueue queue,
    required int offset,
    String? reviewerId,
  }) async => [
    if (switch (queue) {
      OrganizerReviewQueue.unassigned => state == 'pendiente_revision',
      OrganizerReviewQueue.mine => state == 'en_revision' && reviewer == 'mine',
      OrganizerReviewQueue.all => state != 'aprobada' && state != 'rechazada',
      OrganizerReviewQueue.team => reviewer != null && reviewer == reviewerId,
      OrganizerReviewQueue.approved => state == 'aprobada',
      OrganizerReviewQueue.rejected => state == 'rechazada',
    })
      {
        'id': id,
        'modalidad': 'organizacion',
        'estado': state,
        'revisor_id': reviewer,
        'nombre_revisor': reviewer == 'other' ? 'Revisor de prueba' : null,
        'puede_abrir': reviewer == 'mine',
        'puede_reclamar': state == 'pendiente_revision',
      },
  ];

  @override
  Future<void> claim(String id) async {
    expect(id, this.id);
    state = 'en_revision';
    reviewer = 'mine';
  }

  @override
  Future<OrganizerReviewQuota> quota({int? newLimit}) async =>
      (limit: 1, active: reviewer == 'mine' && state == 'en_revision' ? 1 : 0);

  @override
  Future<List<Map<String, dynamic>>> team() async => [
    {'id': 'mine', 'nombre': 'Administración de prueba', 'activas': 0},
    {
      'id': 'other',
      'nombre': 'Revisor de prueba',
      'activas': reviewer == 'other' ? 1 : 0,
    },
  ];

  @override
  Future<void> assign(String id, String? reviewerId) async {
    expect(id, this.id);
    reviewer = reviewerId;
    state = reviewerId == null ? 'pendiente_revision' : 'en_revision';
  }

  @override
  Future<Map<String, dynamic>> detail(String id) async => {
    'estado': state,
    'version': 2,
    'ultimo_envio': {
      'datos': {
        'nombre': 'Organización ficticia',
        'departamento_codigo': '010',
      },
      'modalidad': 'organizacion',
      'archivos': [otherEvidencePath],
      'descripciones_evidencia': {otherEvidencePath: 'Croquis ficticio'},
      'correo_verificado': 'responsable@example.invalid',
      'correos_adicionales': ['equipo@example.invalid'],
    },
  };

  @override
  Future<List<Map<String, dynamic>>> history(String id) async => [];

  @override
  Future<void> decide(
    String id,
    int version,
    String status,
    String reason,
  ) async {
    expect(id, this.id);
    expect(version, 2);
    expect(reason, 'Revisión ficticia documentada.');
    state = status;
  }
}

void main() {
  testWidgets('toma la revisión y aprueba el expediente con motivo', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerReviewScreen(
            repository: repository,
            role: AdminRole.reviewer,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revisiones en curso: 0 de 1'), findsOneWidget);
    expect(find.text('Equipo'), findsNothing);
    await tester.tap(find.text('Sin responsable'));
    await tester.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.widgetWithText(ListTile, 'Organización'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Card && widget.color == Colors.white,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Organización'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tomar revisión'));
    await tester.pumpAndSettle();
    expect(find.text('Organización ficticia'), findsOneWidget);
    expect(find.text('responsable@example.invalid'), findsOneWidget);
    expect(find.text('equipo@example.invalid'), findsOneWidget);
    expect(find.text('Croquis ficticio'), findsOneWidget);
    expect(find.text('010 · Guatemala'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Aprobar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Revisión ficticia documentada.',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Aprobar'));
    await tester.pumpAndSettle();
    expect(repository.state, 'aprobada');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<Text>(find.byType(Text)).map((label) => label.data),
      contains('Organización · Aprobada'),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Aprobadas'), 120);
    await tester.tap(find.text('Aprobadas'));
    await tester.pumpAndSettle();
    expect(find.text('Aprobada'), findsOneWidget);
  });
  testWidgets('administración asigna y libera una revisión desde la bandeja', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerReviewScreen(
            repository: repository,
            role: AdminRole.admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Equipo'), findsOneWidget);
    await tester.tap(find.text('Todo en curso'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gestionar asignación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asignar o reasignar'));
    await tester.pumpAndSettle();
    expect(find.text('Administración de prueba (Yo)'), findsOneWidget);
    expect(find.text('Revisor de prueba (Yo)'), findsNothing);
    await tester.tap(find.text('Revisor de prueba'));
    await tester.pumpAndSettle();
    expect(repository.reviewer, 'other');
    expect(
      find.textContaining('Responsable: Revisor de prueba'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Organización'))
          .onTap,
      isNull,
    );

    await tester.tap(find.byTooltip('Gestionar asignación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desasignar revisión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Desasignar revisión'));
    await tester.pumpAndSettle();
    expect(repository.reviewer, isNull);
    expect(repository.state, 'pendiente_revision');
  });
}
