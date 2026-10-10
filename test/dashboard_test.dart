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
