import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/catalog_repository.dart';
import 'package:turistar_admin/screens/catalog_screen.dart';

void main() {
  test('Catálogo consulta y pagina las categorías reales', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(
            List.generate(
              21,
              (index) => {
                'id': index + 1,
                'nombre': 'Categoría $index',
                'codigo': 'categoria_$index',
                'descripcion': null,
                'activa': false,
              },
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final page = await SupabaseCatalogRepository(client).list(
      kind: CatalogKind.categories,
      status: CatalogStatusFilter.inactive,
      page: 1,
      search: ' Naturaleza ',
    );
    expect(page.entries, hasLength(20));
    expect(page.hasNextPage, isTrue);
    final request = requests.single;
    expect(request.url.path, '/rest/v1/categorias');
    expect(request.url.queryParameters['activa'], 'eq.false');
    expect(request.url.queryParameters['nombre'], 'ilike.%Naturaleza%');
    expect(request.url.queryParameters['offset'], '20');
    expect(request.url.queryParameters['limit'], '21');
    client.dispose();
  });

  test('edición cambia etiqueta y estado sin modificar el código', () async {
    http.Request? saved;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        saved = request;
        return http.Response(
          '{"id":5}',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    await SupabaseCatalogRepository(client).save(
      kind: CatalogKind.types,
      entry: const CatalogEntry(
        id: 5,
        name: 'Parque',
        code: 'naturaleza.parque',
        active: true,
      ),
      name: 'Parque natural',
      description: 'Área verde',
      active: false,
    );
    expect(saved?.method, 'PATCH');
    expect(saved?.url.path, '/rest/v1/tipos_sitio');
    expect(saved?.url.queryParameters['id'], 'eq.5');
    expect(jsonDecode(saved!.body), {
      'etiqueta': 'Parque natural',
      'activo': false,
      'descripcion': 'Área verde',
    });
    client.dispose();
  });

  testWidgets('administrador edita; categoría histórica se conserva', (
    tester,
  ) async {
    final repository = _FakeCatalogRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(repository: repository, role: AdminRole.admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Categoria de Prueba'), findsOneWidget);
    expect(find.text('Naturaleza'), findsOneWidget);
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    expect(find.text('Código: naturaleza'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar cambios'),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField).at(1), 'Paisajes naturales');
    await tester.pump();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(repository.savedName, 'Paisajes naturales');
    expect(repository.savedKind, CatalogKind.categories);
    expect(repository.saves, 1);
    await tester.tap(find.text('Categoria de Prueba'));
    await tester.pumpAndSettle();
    expect(repository.saves, 1);
    expect(find.text('Guardar cambios'), findsNothing);
  });

  testWidgets('revisor ve solo activos y no edita', (tester) async {
    final repository = _FakeCatalogRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(repository: repository, role: AdminRole.reviewer),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.lastStatus, CatalogStatusFilter.active);
    expect(find.text('Inactivos'), findsNothing);
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    expect(find.text('Guardar cambios'), findsNothing);
  });
}

class _FakeCatalogRepository implements CatalogRepository {
  CatalogStatusFilter? lastStatus;
  CatalogKind? savedKind;
  String? savedName;
  int saves = 0;

  @override
  Future<CatalogPage> list({
    required CatalogKind kind,
    required CatalogStatusFilter status,
    required int page,
    String? search,
  }) async {
    lastStatus = status;
    return const CatalogPage(
      entries: [
        CatalogEntry(
          id: 1,
          name: 'Categoria de Prueba',
          active: true,
          isLegacyCategory: true,
        ),
        CatalogEntry(
          id: 2,
          name: 'Naturaleza',
          code: 'naturaleza',
          active: true,
        ),
      ],
      hasNextPage: false,
    );
  }

  @override
  Future<void> save({
    required CatalogKind kind,
    required CatalogEntry entry,
    required String name,
    required String? description,
    required bool active,
  }) async {
    savedKind = kind;
    savedName = name;
    saves++;
  }
}
