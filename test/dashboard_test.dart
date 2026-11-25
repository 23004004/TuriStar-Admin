import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/dashboard_repository.dart';
import 'package:turistar_admin/screens/dashboard_screen.dart';

void main() {
  test('Inicio consulta recuentos y solo cinco propuestas recientes', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'HEAD') {
          final status = request.url.queryParameters['estado'];
          final count = switch (status) {
            'eq.pendiente_revision' => 2,
            'eq.en_revision' => 3,
            'eq.cambios_solicitados' => 4,
            _ => 5,
          };
          return http.Response(
            '',
            200,
            headers: {'content-range': '0-0/$count'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/propuestas_lugares')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'proposal',
                'nombre': 'Parque Berlin',
                'estado': 'aprobada_publicada',
                'actualizado_en': '2026-10-09T12:00:00Z',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        throw StateError('Consulta inesperada: ${request.url}');
      }),
    );
    final snapshot = await SupabaseDashboardRepository(client).load();
    expect(
      (
        snapshot.pending,
        snapshot.inReview,
        snapshot.awaitingChanges,
        snapshot.publishedPlaces,
      ),
      (2, 3, 4, 5),
    );
    expect(snapshot.recent.single.name, 'Parque Berlin');
    expect(requests.where((request) => request.method == 'HEAD'), hasLength(4));
    final recent = requests.singleWhere((request) => request.method == 'GET');
    expect(recent.url.queryParameters['limit'], '5');
    expect(
      recent.url.queryParameters['order'],
      contains('actualizado_en.desc'),
    );
    client.dispose();
  });

  testWidgets('Inicio presenta métricas reales y una solicitud reciente', (
    tester,
  ) async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          role: AdminRole.admin,
          client: client,
          onSignOut: () async {},
          dashboardRepository: _FakeDashboardRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('Parque Berlin'), findsOneWidget);
    expect(find.text('Solicitud de ejemplo'), findsNothing);
    client.dispose();
  });
  testWidgets('Solicitudes muestra tres estados y abre ambas bandejas', (
    tester,
  ) async {
    final countRequests = <String>[];
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.method == 'HEAD') {
            final status = request.url.queryParameters['estado']!;
            countRequests.add(status);
            final total = switch (status) {
              'eq.aprobada_publicada' => 7,
              'eq.rechazada' => 3,
              _ => 12,
            };
            return http.Response(
              '',
              200,
              headers: {'content-range': '0-0/$total'},
              request: request,
            );
          }
          final json =
              request.url.path.endsWith('/resumen_expedientes_organizador')
              ? '{"pendientes":4,"aprobadas":2,"rechazadas":1}'
              : '[]';
          return http.Response(
            json,
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          client: client,
          role: AdminRole.reviewer,
          onSignOut: () async {},
          dashboardRepository: _FakeDashboardRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Solicitudes'));
    await tester.pumpAndSettle();
    expect(find.text('12 pendientes'), findsOneWidget);
    expect(find.text('7 aprobadas'), findsOneWidget);
    expect(find.text('4 pendientes'), findsOneWidget);
    expect(find.text('2 aprobadas'), findsOneWidget);
    expect(find.text('3 rechazadas'), findsOneWidget);
    expect(find.text('1 rechazada'), findsOneWidget);
    expect(
      countRequests,
      unorderedEquals([
        'in.("pendiente_revision","en_revision","cambios_solicitados")',
        'eq.aprobada_publicada',
        'eq.rechazada',
      ]),
    );

    await tester.tap(find.text('Excursiones'));
    await tester.pumpAndSettle();
    expect(find.text('Sin responsable'), findsOneWidget);
    expect(find.text('Aprobadas'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver a Solicitudes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lugares turísticos'));
    await tester.pumpAndSettle();
    expect(find.text('Todo en curso'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Publicadas'), 160);
    expect(find.text('Publicadas'), findsOneWidget);
    await tester.runAsync(client.dispose);
  });

  for (final isAdmin in [false, true]) {
    testWidgets(
      'Configuración consulta cobertura y restringe auditoría (admin: $isAdmin)',
      (tester) async {
        final requests = <http.Request>[];
        final client = (await tester.runAsync(
          () async => SupabaseClient(
            'https://example.supabase.co',
            'test-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
            httpClient: MockClient((request) async {
              requests.add(request);
              if (request.url.path.endsWith('/cupo_revision_organizador')) {
                final payload =
                    jsonDecode(request.body) as Map<String, dynamic>;
                return http.Response(
                  jsonEncode({'limite': payload['p_nuevo'] ?? 1, 'activas': 0}),
                  200,
                  headers: {'content-type': 'application/json'},
                  request: request,
                );
              }
              return http.Response(
                request.url.path.endsWith('/departamentos')
                    ? '[{"codigo":"010","nombre":"Guatemala"}]'
                    : '[]',
                200,
                headers: {'content-type': 'application/json'},
                request: request,
              );
            }),
          ),
        ))!;
        await tester.pumpWidget(
          MaterialApp(
            home: DashboardScreen(
              client: client,
              role: isAdmin ? AdminRole.admin : AdminRole.reviewer,
              onSignOut: () async {},
              dashboardRepository: _FakeDashboardRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Más'));
        await tester.pumpAndSettle();
        expect(find.textContaining('PROTOTIPO'), findsNothing);
        await tester.tap(find.text('Configuración'));
        await tester.pumpAndSettle();

        expect(find.textContaining('PROTOTIPO'), findsNothing);
        expect(find.text('Guatemala'), findsOneWidget);
        expect(find.text('De 1 a 3 tipos por propuesta'), findsOneWidget);
        expect(find.text('Cambiar cobertura'), findsNothing);
        expect(
          find.text('Registro de cambios'),
          isAdmin ? findsOneWidget : findsNothing,
        );
        final quotaRequests = requests.where(
          (request) => request.url.path.endsWith('/cupo_revision_organizador'),
        );
        expect(quotaRequests, hasLength(isAdmin ? 1 : 0));
        expect(
          requests.where((request) => request.method == 'GET'),
          hasLength(isAdmin ? 4 : 1),
        );
        expect(
          find.text('Cupo por persona: 1'),
          isAdmin ? findsOneWidget : findsNothing,
        );
        if (isAdmin) {
          await tester.tap(find.text('Cambiar cupo'));
          await tester.pumpAndSettle();
          final save = find.widgetWithText(FilledButton, 'Guardar');
          await tester.enterText(find.byType(TextFormField), '0');
          await tester.pump();
          expect(tester.widget<FilledButton>(save).onPressed, isNull);
          await tester.enterText(find.byType(TextFormField), '2');
          await tester.pump();
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(find.text('Cupo por persona: 2'), findsOneWidget);
          expect(jsonDecode(quotaRequests.last.body), {'p_nuevo': 2});
        }
        final coverage = requests.singleWhere(
          (request) => request.url.path.endsWith('/departamentos'),
        );
        expect(
          coverage.url.queryParameters['habilitado_propuestas'],
          'eq.true',
        );
        await tester.runAsync(client.dispose);
      },
    );
  }
}

class _FakeDashboardRepository implements DashboardDataRepository {
  @override
  Future<DashboardSnapshot> load() async => DashboardSnapshot(
    pending: 2,
    inReview: 3,
    awaitingChanges: 4,
    publishedPlaces: 5,
    recent: [
      DashboardRecentProposal(
        id: 'proposal',
        name: 'Parque Berlin',
        status: 'aprobada_publicada',
        updatedAt: DateTime.utc(2026, 10, 9),
      ),
    ],
  );
}
