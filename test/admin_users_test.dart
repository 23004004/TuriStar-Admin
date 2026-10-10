import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_users_repository.dart';
import 'package:turistar_admin/screens/admin_users_screen.dart';

void main() {
  test('Usuarios consulta perfiles y guarda únicamente id_rol', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' && request.url.path.endsWith('/roles')) {
          return http.Response(
            '[{"id":1,"nombre":"normal"},{"id":3,"nombre":"revisor_lugares"}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.method == 'GET' && request.url.path.endsWith('/perfiles')) {
          return http.Response(
            '[{"id":"other","nombre_completo":"Ana","email":"ana@example.com","id_rol":1,"desactivado_en":null}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/perfiles')) {
          return http.Response(
            '[{"id":"other"}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        throw StateError(
          'Consulta inesperada: ${request.method} ${request.url}',
        );
      }),
    );
    final repository = SupabaseAdminUsersRepository(client);
    final roles = await repository.listRoles();
    final page = await repository.listProfiles(page: 0, name: 'Ana', roleId: 1);
    expect(roles.last.label, 'Revisor de lugares');
    expect(page.profiles.single.displayName, 'Ana');
    expect(page.hasNextPage, isFalse);
    final listing = requests.singleWhere(
      (request) =>
          request.method == 'GET' && request.url.path.endsWith('/perfiles'),
    );
    expect(listing.url.queryParameters['nombre_completo'], 'ilike.%Ana%');
    expect(listing.url.queryParameters['id_rol'], 'eq.1');
    expect(listing.url.queryParameters['offset'], '0');
    expect(listing.url.queryParameters['limit'], '21');
    await repository.changeRole('other', 3);
    final change = requests.singleWhere((request) => request.method == 'PATCH');
    expect(change.url.path, '/rest/v1/perfiles');
    expect(change.url.queryParameters['id'], 'eq.other');
    expect(jsonDecode(change.body), {'id_rol': 3});
    client.dispose();
  });

  test('la paginación pide 21 registros y conserva solo 20', () async {
    http.Request? listing;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        listing = request;
        final rows = List.generate(
          21,
          (index) => {
            'id': 'id-$index',
            'nombre_completo': 'Persona $index',
            'email': 'persona$index@example.com',
            'id_rol': 1,
            'desactivado_en': null,
          },
        );
        return http.Response(
          jsonEncode(rows),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final page = await SupabaseAdminUsersRepository(client)
        .listProfiles(page: 1);
    expect(page.profiles, hasLength(20));
    expect(page.hasNextPage, isTrue);
    expect(listing!.url.queryParameters['offset'], '20');
    expect(listing!.url.queryParameters['limit'], '21');
    client.dispose();
  });

  testWidgets(
    'el administrador confirma un cambio de rol y ve el nuevo valor',
    (tester) async {
      final repository = _FakeUsersRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminUsersScreen(repository: repository)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ana'), findsOneWidget);
      await tester.tap(find.text('Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar rol'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cuenta normal').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisor de lugares').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar cambio'));
      await tester.pumpAndSettle();
      expect(repository.savedRole, 3);
      expect(find.text('Revisor de lugares'), findsOneWidget);
    },
  );

  testWidgets('edita nombre y desactiva una cuenta conservando el detalle', (
    tester,
  ) async {
    final repository = _FakeUsersRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminUsersScreen(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ana María');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar nombre'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Guardar nombre'));
    await tester.pumpAndSettle();
    expect(repository.savedName, 'Ana María');
    expect(find.text('Ana María'), findsOneWidget);

    await tester.tap(find.text('Desactivar cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desactivar'));
    await tester.pumpAndSettle();
    expect(repository.savedActive, isFalse);
    expect(find.text('Desactivada'), findsOneWidget);
    expect(find.text('Reactivar cuenta'), findsOneWidget);
  });
}

class _FakeUsersRepository implements AdminUsersRepository {
  int? savedRole;
  String? savedName;
  bool? savedActive;

  @override
  String? get currentUserId => 'admin';

  @override
  Future<AdminUsersPage> listProfiles({
    required int page,
    String? name,
    int? roleId,
  }) async => AdminUsersPage(
    profiles: [
      AdminUserProfile(
        id: 'other',
        name: savedName ?? 'Ana',
        email: 'ana@example.com',
        roleId: savedRole ?? 1,
        deactivatedAt: savedActive == false ? DateTime(2026) : null,
      ),
    ],
    hasNextPage: false,
  );

  @override
  Future<List<AdminUserRole>> listRoles() async => const [
    AdminUserRole(id: 1, code: 'normal'),
    AdminUserRole(id: 3, code: 'revisor_lugares'),
  ];

  @override
  Future<void> changeRole(String profileId, int roleId) async {
    expect(profileId, 'other');
    savedRole = roleId;
  }

  @override
  Future<void> changeName(String profileId, String name) async {
    expect(profileId, 'other');
    savedName = name;
  }

  @override
  Future<void> setActive(String profileId, bool active) async {
    expect(profileId, 'other');
    savedActive = active;
  }
}
