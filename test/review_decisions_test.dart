import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';
import 'package:turistar_admin/screens/review_requests_screen.dart';

class _ReviewRepositoryFake extends ReviewProposalsRepository {
  _ReviewRepositoryFake({this.assignedTo = 'reviewer'})
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  String? assignedTo;
  String status = 'en_revision';
  String? lastDecision;
  String? lastReason;
  int decisions = 0;
  int unassignments = 0;
  List<ReviewHistoryEntry> events = [];
  String? lastListStatus;
  String? lastListAssignee;
  bool lastListUnassigned = false;
  bool lastListStrictAssignment = false;

  @override
  String? get currentUserId => 'reviewer';

  @override
  Future<List<ReviewStaffMember>> reviewers() async => const [
    ReviewStaffMember(
      id: 'reviewer',
      name: 'Revisor de prueba',
      role: 'Revisor',
      active: 1,
    ),
    ReviewStaffMember(
      id: 'another',
      name: 'Otra revisora',
      role: 'Revisor',
      active: 0,
    ),
  ];

  ReviewProposalSummary get summary => ReviewProposalSummary(
    id: 'proposal',
    name: 'Sitio de prueba',
    status: status,
    createdAt: DateTime(2026, 10, 8),
    category: 'Naturaleza',
    authorId: 'author',
    assignedTo: assignedTo,
  );

  @override
  Future<List<ReviewProposalSummary>> list({
    String? status,
    String? assignedTo,
    bool unassigned = false,
    bool strictAssignment = false,
    int offset = 0,
  }) async {
    lastListStatus = status;
    lastListAssignee = assignedTo;
    lastListUnassigned = unassigned;
    lastListStrictAssignment = strictAssignment;
    return [summary];
  }

  @override
  Future<ReviewProposalDetail> detail(String id) async => ReviewProposalDetail(
    summary: summary,
    description: 'Descripción de prueba',
    department: 'Guatemala',
    types: const [],
    fields: const [],
    imagePaths: const [],
    history: events,
  );

  @override
  Future<void> decide(
    String proposalId, {
    required String status,
    String? reason,
  }) async {
    decisions++;
    lastDecision = status;
    lastReason = reason;
    this.status = status;
    events = [
      ...events,
      ReviewHistoryEntry(
        status: status,
        createdAt: DateTime(2026, 10, 9),
        actorId: 'reviewer',
      ),
    ];
  }

  @override
  Future<void> unassign(String proposalId) async {
    unassignments++;
    assignedTo = null;
  }
}

Future<void> _openDetail(
  WidgetTester tester,
  _ReviewRepositoryFake repository, {
  bool scrollToDecision = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ReviewRequestsScreen(
          repository: repository,
          role: AdminRole.reviewer,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Sitio de prueba'));
  await tester.pumpAndSettle();
  if (scrollToDecision) {
    await tester.scrollUntilVisible(
      find.text('Decisión de revisión'),
      260,
      scrollable: find.byType(Scrollable).last,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Decisión de revisión')),
      alignment: 0.1,
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('las decisiones están antes del historial y centradas', (
    tester,
  ) async {
    await _openDetail(tester, _ReviewRepositoryFake());

    final change = find.widgetWithText(OutlinedButton, 'Solicitar cambios');
    final reject = find.widgetWithText(OutlinedButton, 'Rechazar');
    final approve = find.widgetWithText(FilledButton, 'Aprobar y publicar');
    final width = tester.getSize(change).width;
    expect(tester.getSize(reject).width, width);
    expect(tester.getSize(approve).width, width);
    expect(
      tester.widget<OutlinedButton>(change).style?.alignment,
      Alignment.center,
    );
    expect(
      tester.widget<OutlinedButton>(reject).style?.alignment,
      Alignment.center,
    );
    expect(
      tester.widget<FilledButton>(approve).style?.alignment,
      Alignment.center,
    );
    expect(
      tester.getTopLeft(find.text('Decisión de revisión')).dy,
      lessThan(tester.getTopLeft(find.text('Historial')).dy),
    );
  });

  for (final (button, status) in [
    ('Solicitar cambios', 'cambios_solicitados'),
    ('Rechazar', 'rechazada'),
  ]) {
    testWidgets('$button exige motivo y registra la decisión', (tester) async {
      final repository = _ReviewRepositoryFake();
      await _openDetail(tester, repository);

      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      final submitLabel = status == 'rechazada'
          ? 'Rechazar'
          : 'Enviar solicitud';
      final submit = find.widgetWithText(FilledButton, submitLabel);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'corto');
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      await tester.enterText(
        find.byType(TextField),
        '  Hace falta corregir la descripción.  ',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(repository.decisions, 1);
      expect(repository.lastDecision, status);
      expect(repository.lastReason, 'Hace falta corregir la descripción.');
      expect(find.text('Decisión de revisión'), findsNothing);
      expect(repository.assignedTo, 'reviewer');
      if (status == 'rechazada') {
        expect(find.text('Rechazada por mí. Asignada a mí.'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Rechazada por mí'),
          240,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Rechazada por mí'), findsOneWidget);
      }
    });
  }

  testWidgets('publicar requiere confirmación y solo ejecuta al confirmar', (
    tester,
  ) async {
    final repository = _ReviewRepositoryFake();
    await _openDetail(tester, repository);

    await tester.tap(find.widgetWithText(FilledButton, 'Aprobar y publicar'));
    await tester.pumpAndSettle();
    expect(repository.decisions, 0);
    await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
    await tester.pumpAndSettle();
    expect(repository.decisions, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'Aprobar y publicar'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Aprobar y publicar').last,
    );
    await tester.pumpAndSettle();

    expect(repository.decisions, 1);
    expect(repository.lastDecision, 'aprobada_publicada');
    expect(repository.lastReason, isNull);
    expect(find.text('Decisión de revisión'), findsNothing);
    expect(repository.assignedTo, 'reviewer');
  });

  testWidgets('el historial distingue el reenvío del regreso a revisión', (
    tester,
  ) async {
    final repository = _ReviewRepositoryFake()
      ..events = [
        ReviewHistoryEntry(
          status: 'cambios_solicitados',
          createdAt: DateTime(2026, 10, 9),
        ),
        ReviewHistoryEntry(
          status: 'correcciones_enviadas',
          createdAt: DateTime(2026, 10, 9, 1),
        ),
        ReviewHistoryEntry(
          status: 'en_revision',
          createdAt: DateTime(2026, 10, 9, 2),
        ),
      ];
    await _openDetail(tester, repository, scrollToDecision: false);
    await tester.scrollUntilVisible(
      find.text('Cambios realizados por el solicitante'),
      280,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Cambios realizados por el solicitante'), findsOneWidget);
  });

  testWidgets('el administrador desasigna solo una revisión en curso', (
    tester,
  ) async {
    final repository = _ReviewRepositoryFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewRequestsScreen(
            repository: repository,
            role: AdminRole.admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sitio de prueba'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desasignar revisión'));
    await tester.pumpAndSettle();
    expect(repository.unassignments, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Desasignar'));
    await tester.pumpAndSettle();
    expect(repository.unassignments, 1);
    expect(repository.assignedTo, isNull);
  });

  for (final status in ['rechazada', 'aprobada_publicada']) {
    testWidgets('el administrador no puede desasignar una $status', (
      tester,
    ) async {
      final repository = _ReviewRepositoryFake()..status = status;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReviewRequestsScreen(
              repository: repository,
              role: AdminRole.admin,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sitio de prueba'));
      await tester.pumpAndSettle();
      expect(find.text('Desasignar revisión'), findsNothing);
      expect(
        find.text(
          'La persona asignada sigue registrada. Esta solicitud no cuenta entre las tres revisiones en curso.',
        ),
        findsOneWidget,
      );
      expect(repository.assignedTo, 'reviewer');
    });
  }

  testWidgets('las bandejas se abren de una en una y consultan su alcance', (
    tester,
  ) async {
    final repository = _ReviewRepositoryFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewRequestsScreen(
            repository: repository,
            role: AdminRole.admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¿Qué deseas revisar?'), findsOneWidget);
    expect(
      find.text('Elige una tarjeta para ver las solicitudes.'),
      findsOneWidget,
    );
    expect(find.text('Tienes 1 de 3 revisiones en curso'), findsOneWidget);
    expect(repository.lastListAssignee, 'reviewer');
    expect(repository.lastListStrictAssignment, isTrue);
    expect(find.text('Sitio de prueba'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('queue-unassigned')));
    await tester.pumpAndSettle();
    expect(repository.lastListUnassigned, isTrue);
    expect(repository.lastListStrictAssignment, isTrue);
    expect(find.text('Sitio de prueba'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('queue-team')),
      250,
    );
    await tester.tap(find.byKey(const ValueKey('queue-team')));
    await tester.pumpAndSettle();
    expect(find.text('Sitio de prueba'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('member-another')));
    await tester.pumpAndSettle();
    expect(repository.lastListAssignee, 'another');
    expect(repository.lastListStrictAssignment, isTrue);
    expect(find.text('Sitio de prueba'), findsOneWidget);

    repository.status = 'aprobada_publicada';
    await tester.ensureVisible(find.byKey(const ValueKey('queue-published')));
    await tester.tap(find.byKey(const ValueKey('queue-published')));
    await tester.pumpAndSettle();
    expect(repository.lastListStatus, 'aprobada_publicada');
    expect(repository.lastListAssignee, isNull);
    expect(repository.lastListStrictAssignment, isFalse);
    expect(find.text('Sitio de prueba'), findsOneWidget);
    expect(find.textContaining('Aprobada por mí · A mi cargo'), findsNothing);
  });

  testWidgets('Inicio abre la bandeja de su estado', (tester) async {
    final repository = _ReviewRepositoryFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewRequestsScreen(
            repository: repository,
            role: AdminRole.admin,
            initialStatus: 'pendiente_revision',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.lastListStatus, 'pendiente_revision');
    await tester.tap(find.text('Ver todo'));
    await tester.pumpAndSettle();
    expect(repository.lastListStatus, isNull);
  });

  testWidgets('las tarjetas caben con texto ampliado en pantalla estrecha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: MaterialApp(
          home: Scaffold(
            body: ReviewRequestsScreen(
              repository: _ReviewRepositoryFake(),
              role: AdminRole.admin,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mis revisiones'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sin responsable'), 180);
    expect(find.text('Sin responsable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('otra cuenta asignada no puede decidir desde la pantalla', (
    tester,
  ) async {
    await _openDetail(
      tester,
      _ReviewRepositoryFake(assignedTo: 'another'),
      scrollToDecision: false,
    );
    expect(find.text('Decisión de revisión'), findsNothing);
  });
}
