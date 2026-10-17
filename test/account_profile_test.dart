import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/account_profile_repository.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/dashboard_repository.dart';
import 'package:turistar_admin/screens/account_profile_screen.dart';
import 'package:turistar_admin/screens/dashboard_screen.dart';

void main() {
  test('perfil consulta solo la cuenta y cuenta sus asignaciones', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/perfiles')) {
          return http.Response(
            jsonEncode([
              {
                'nombre_completo': 'Ana Morales',
                'email': 'ana@example.com',
                'id_rol': 2,
                'desactivado_en': null,
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/roles')) {
          return http.Response(
            '[{"nombre":"revisor_lugares"}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/propuestas_lugares') &&
            request.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: {'content-range': '0-0/2'},
            request: request,
          );
        }
        throw StateError('Consulta inesperada: ${request.url}');
      }),
    );

    final profile = await SupabaseAccountProfileRepository(client)
        .load('cuenta-1');
    expect(profile.name, 'Ana Morales');
    expect(profile.email, 'ana@example.com');
    expect(profile.role, AdminRole.reviewer);
    expect(profile.active, isTrue);
    expect(profile.assignedProposals, 2);
    expect(requests, hasLength(3));
    expect(requests[0].url.queryParameters['id'], 'eq.cuenta-1');
    expect(requests[1].url.queryParameters['id'], 'eq.2');
    expect(requests[2].url.queryParameters['asignado_a'], 'eq.cuenta-1');
    expect(
      requests[2].url.queryParameters['estado'],
      'in.("pendiente_revision","en_revision","cambios_solicitados")',
    );
    client.dispose();
  });

  testWidgets('administrador ve sus datos y carga de revisión', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfileScreen(
          userId: 'cuenta-1',
          repository: _FakeProfileRepository(
            const AccountProfile(
              name: 'Ana Morales',
              email: 'ana@example.com',
              role: AdminRole.admin,
              active: true,
              assignedProposals: 2,
            ),
          ),
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(find.text('Ana Morales'), findsOneWidget);
    expect(find.text('ana@example.com'), findsOneWidget);
    expect(find.text('Administrador'), findsNWidgets(2));
    expect(find.text('Cuenta activa'), findsOneWidget);
    expect(find.text('2 de 3 cupos ocupados'), findsOneWidget);
    expect(find.text('1 cupo disponible'), findsOneWidget);
  });

  testWidgets('revisor ve su rol, estado y puede reintentar la carga', (
    tester,
  ) async {
    final repository = _FakeProfileRepository(
      const AccountProfile(
        name: null,
        email: null,
        role: AdminRole.reviewer,
        active: false,
        assignedProposals: 0,
      ),
    )..failNext = true;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountProfileScreen(
          userId: 'cuenta-2',
          authEmail: 'revisor@example.com',
          repository: repository,
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo cargar el perfil. Reintenta.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Nombre no registrado'), findsOneWidget);
    expect(find.text('Revisor de lugares'), findsNWidgets(2));
    expect(find.text('revisor@example.com'), findsOneWidget);
    expect(find.text('Cuenta inactiva'), findsOneWidget);
    expect(repository.calls, 2);
  });

  testWidgets('perfil cierra sesión y vuelve a la pantalla anterior', (
    tester,
  ) async {
    var signOuts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AccountProfileScreen(
                    userId: 'cuenta-1',
                    repository: _FakeProfileRepository(
                      const AccountProfile(
                        name: 'Ana',
                        email: 'ana@example.com',
                        role: AdminRole.admin,
                        active: true,
                        assignedProposals: 0,
                      ),
                    ),
                    onSignOut: () async => signOuts++,
                  ),
                ),
              ),
              child: const Text('Abrir perfil'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir perfil'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(signOuts, 1);
    expect(find.text('Abrir perfil'), findsOneWidget);
  });

  testWidgets('botón de cuenta de Gestión abre una pantalla de perfil', (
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
    await tester.tap(find.byTooltip('Ver cuenta actual'));
    await tester.pumpAndSettle();
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(
      find.text('No hay una sesión activa para consultar el perfil.'),
      findsOneWidget,
    );
    client.dispose();
  });

  testWidgets('Inicio también abre Mi perfil', (tester) async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          role: AdminRole.reviewer,
          client: client,
          onSignOut: () async {},
          dashboardRepository: _FakeDashboardRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mi perfil'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(
      find.text('No hay una sesión activa para consultar el perfil.'),
      findsOneWidget,
    );
    client.dispose();
  });
}

class _FakeProfileRepository implements AccountProfileRepository {
  _FakeProfileRepository(this.profile);

  final AccountProfile profile;
  bool failNext = false;
  int calls = 0;

  @override
  Future<AccountProfile> load(String userId) async {
    calls++;
    if (failNext) {
      failNext = false;
      throw StateError('Fallo de prueba');
    }
    return profile;
  }
}

class _FakeDashboardRepository implements DashboardDataRepository {
  @override
  Future<DashboardSnapshot> load() async => const DashboardSnapshot(
    pending: 0,
    inReview: 0,
    awaitingChanges: 0,
    publishedPlaces: 0,
    recent: [],
  );
}
