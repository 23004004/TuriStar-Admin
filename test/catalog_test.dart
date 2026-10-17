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

  test('alta delega código y orden al servidor', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('', 201, request: request);
      }),
    );
    final repository = SupabaseCatalogRepository(client);
    await repository.createCategory(
      name: ' Gastronomía ',
      description: 'Comida local',
    );
    await repository.createType(
      category: const CatalogEntry(
        id: 8,
        name: 'Gastronomía',
        code: 'gastronomia',
        active: true,
      ),
      name: 'Mercado',
    );
    expect(requests.map((request) => request.method), ['POST', 'POST']);
    expect(requests.map((request) => request.url.path), [
      '/rest/v1/categorias',
      '/rest/v1/tipos_sitio',
    ]);
    expect(jsonDecode(requests.first.body), {
      'nombre': 'Gastronomía',
      'descripcion': 'Comida local',
      'activa': true,
    });
    expect(jsonDecode(requests.last.body), {
      'id_categoria': 8,
      'etiqueta': 'Mercado',
      'descripcion': null,
      'activo': true,
    });
    client.dispose();
  });

  test(
    'alta rechaza nombres inválidos y categoría histórica o inactiva',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
          (request) async => fail('No debe llegar a Supabase'),
        ),
      );
      final repository = SupabaseCatalogRepository(client);
      await expectLater(
        repository.createCategory(name: ''),
        throwsArgumentError,
      );
      await expectLater(
        repository.createCategory(name: '   '),
        throwsArgumentError,
      );
      await expectLater(
        repository.createCategory(name: 'A'),
        throwsArgumentError,
      );
      await expectLater(
        repository.createType(
          category: const CatalogEntry(
            id: 2,
            name: 'Naturaleza',
            code: 'naturaleza',
            active: true,
          ),
          name: '   ',
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.createType(
          category: const CatalogEntry(
            id: 1,
            name: 'Histórica',
            active: true,
            isLegacyCategory: true,
          ),
          name: 'Sitio',
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.createType(
          category: const CatalogEntry(
            id: 2,
            name: 'Naturaleza',
            code: 'naturaleza',
            active: false,
          ),
          name: 'Sitio',
        ),
        throwsArgumentError,
      );
      client.dispose();
    },
  );

  test('tipos se consultan dentro de su categoría y por orden', () async {
    http.Request? request;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((value) async {
        request = value;
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
          request: value,
        );
      }),
    );
    await SupabaseCatalogRepository(client).list(
      kind: CatalogKind.types,
      status: CatalogStatusFilter.active,
      categoryId: 2,
      page: 0,
    );
    expect(request!.url.queryParameters['id_categoria'], 'eq.2');
    expect(request!.url.queryParameters['activo'], 'eq.true');
    expect(request!.url.queryParameters['order'], startsWith('orden.asc'));
    expect(request!.url.queryParameters['limit'], '7');
    client.dispose();
  });

  test('impacto consulta lugares y propuestas asociados al tipo', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final count = request.url.path.endsWith('/lugares_tipos') ? 2 : 3;
        return http.Response(
          '',
          200,
          headers: {'content-range': '0-0/$count'},
          request: request,
        );
      }),
    );
    final impact = await SupabaseCatalogRepository(client).impact(
      kind: CatalogKind.types,
      entry: const CatalogEntry(
        id: 9,
        name: 'Monumento',
        code: 'patrimonio.monumento',
        active: false,
      ),
    );
    expect((impact.places, impact.proposals), (2, 3));
    expect(requests, hasLength(2));
    expect(requests.every((request) => request.method == 'HEAD'), isTrue);
    expect(
      requests
          .firstWhere((request) => request.url.path.endsWith('/lugares_tipos'))
          .url
          .queryParameters['id_tipo'],
      'eq.9',
    );
    expect(
      requests
          .firstWhere(
            (request) => request.url.path.endsWith('/propuestas_lugares'),
          )
          .url
          .queryParameters['tipos_codigos'],
      contains('patrimonio.monumento'),
    );
    client.dispose();
  });

  test('reglas de eliminación consideran estado y todos los vínculos', () {
    const inactiveType = CatalogEntry(id: 1, name: 'Antiguo', active: false);
    const activeType = CatalogEntry(id: 2, name: 'Actual', active: true);
    const category = CatalogEntry(
      id: 3,
      name: 'Nueva',
      code: 'nueva',
      active: true,
    );
    const empty = CatalogImpact(places: 0, proposals: 0);
    expect(empty.canDelete(CatalogKind.types, inactiveType), isTrue);
    expect(empty.canDelete(CatalogKind.types, activeType), isFalse);
    expect(
      const CatalogImpact(
        places: 1,
        proposals: 0,
      ).canDelete(CatalogKind.types, inactiveType),
      isFalse,
    );
    expect(
      const CatalogImpact(
        places: 0,
        proposals: 1,
      ).canDelete(CatalogKind.types, inactiveType),
      isFalse,
    );
    expect(empty.canDelete(CatalogKind.categories, category), isTrue);
    expect(
      const CatalogImpact(
        places: 0,
        proposals: 0,
        types: 1,
      ).canDelete(CatalogKind.categories, category),
      isFalse,
    );
    expect(
      const CatalogImpact(
        places: 0,
        proposals: 0,
        attributes: 1,
      ).canDelete(CatalogKind.categories, category),
      isFalse,
    );
  });

  test(
    'borrado exige tipo inactivo y detecta política que no eliminó filas',
    () async {
      var response = '[]';
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            response,
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      final repository = SupabaseCatalogRepository(client);
      await expectLater(
        repository.delete(
          kind: CatalogKind.types,
          entry: const CatalogEntry(id: 1, name: 'Activo', active: true),
        ),
        throwsStateError,
      );
      expect(requests, isEmpty);
      await expectLater(
        repository.delete(
          kind: CatalogKind.types,
          entry: const CatalogEntry(id: 2, name: 'Inactivo', active: false),
        ),
        throwsStateError,
      );
      response = '[{"id":2}]';
      await repository.delete(
        kind: CatalogKind.types,
        entry: const CatalogEntry(id: 2, name: 'Inactivo', active: false),
      );
      expect(requests, hasLength(2));
      expect(requests.last.method, 'DELETE');
      expect(requests.last.url.queryParameters['id'], 'eq.2');
      client.dispose();
    },
  );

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
    await tester.tap(find.text('Editar categoría'));
    await tester.pumpAndSettle();
    expect(find.text('Código: naturaleza'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar cambios'),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Paisajes naturales',
    );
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

  testWidgets('administrador crea una categoría y un tipo dentro de otra', (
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
    expect(find.text('Propiedades'), findsNothing);
    expect(find.text('Alias'), findsNothing);
    await tester.tap(find.text('Nueva categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Gastronomía',
    );
    expect(find.textContaining('La clave se genera'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Descripción'))
          .maxLength,
      catalogDescriptionMaxLength,
    );
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdCategoryName, 'Gastronomía');
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo tipo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Añade un nuevo tipo dentro de la categoría Naturaleza.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Etiqueta'),
      'Bosque',
    );
    expect(find.textContaining('La clave y el orden se generan'), findsNothing);
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdTypeName, 'Bosque');
    expect(repository.createdTypeCategory?.code, 'naturaleza');
  });

  testWidgets('formularios no guardan nombres vacíos y marcan lo opcional', (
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

    await tester.tap(find.text('Nueva categoría'));
    await tester.pumpAndSettle();
    expect(find.text('Obligatorio · mínimo 2 caracteres'), findsOneWidget);
    expect(find.text('Opcional'), findsOneWidget);
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(
      find.text('El nombre debe tener entre 2 y 120 caracteres.'),
      findsOneWidget,
    );
    expect(repository.createdCategoryName, isNull);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Gastronomía',
    );
    await tester.pump();
    expect(
      find.text('El nombre debe tener entre 2 y 120 caracteres.'),
      findsNothing,
    );
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), '   ');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdCategoryName, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'A');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdCategoryName, isNull);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo tipo'));
    await tester.pumpAndSettle();
    expect(find.text('Opcional'), findsOneWidget);
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(
      find.text('La etiqueta debe tener entre 2 y 100 caracteres.'),
      findsOneWidget,
    );
    expect(repository.createdTypeName, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Etiqueta'), '   ');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdTypeName, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Etiqueta'), 'A');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.createdTypeName, isNull);
  });

  testWidgets('revisor no dispone de altas ni ediciones', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(
            repository: _FakeCatalogRepository(),
            role: AdminRole.reviewer,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nueva categoría'), findsNothing);
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo tipo'), findsNothing);
    expect(find.text('Editar categoría'), findsNothing);
  });

  testWidgets('admin ve impacto y solo confirma borrado de tipo inactivo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeCatalogRepository()..inactiveType = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(repository: repository, role: AdminRole.admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sendero'));
    await tester.tap(find.text('Sendero'));
    await tester.pumpAndSettle();
    expect(find.text('Lugares turísticos: 0'), findsOneWidget);
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('Eliminar Sendero'), findsOneWidget);
    expect(repository.deletedEntry, isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(repository.deletedEntry?.name, 'Sendero');
  });

  testWidgets(
    'categoría con lugares muestra el alcance y bloquea eliminación',
    (tester) async {
      final repository = _FakeCatalogRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatalogScreen(repository: repository, role: AdminRole.admin),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Naturaleza'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar categoría'));
      await tester.pumpAndSettle();
      expect(find.text('Lugares turísticos: 1'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Eliminar'))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('búsqueda de tipos queda dentro de la categoría', (tester) async {
    final repository = _FakeCatalogRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(repository: repository, role: AdminRole.admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar tipo en esta categoría'),
      'Sendero',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(repository.lastTypeSearch, 'Sendero');
  });

  testWidgets('abrir otra categoría cierra la anterior', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreen(
            repository: _FakeCatalogRepository(),
            role: AdminRole.admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naturaleza'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo tipo'), findsOneWidget);
    await tester.tap(find.text('Categoria de Prueba'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo tipo'), findsNothing);
    expect(find.text('Editar categoría'), findsNothing);
  });

  testWidgets('alta compacta conserva la fila con texto ampliado', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: CatalogScreen(
              repository: _FakeCatalogRepository(),
              role: AdminRole.admin,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nueva'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('descripción de catálogo limita a 500 caracteres', () {
    expect(normalizeCatalogDescription(' a '), 'a');
    expect(normalizeCatalogDescription('   '), isNull);
    expect(normalizeCatalogDescription('a' * 500), hasLength(500));
    expect(() => normalizeCatalogDescription('a' * 501), throwsArgumentError);
  });
}

class _FakeCatalogRepository implements CatalogRepository {
  CatalogStatusFilter? lastStatus;
  CatalogKind? savedKind;
  String? savedName;
  int saves = 0;
  String? createdCategoryName;
  String? createdTypeName;
  CatalogEntry? createdTypeCategory;
  CatalogImpact categoryImpact = const CatalogImpact(
    places: 1,
    proposals: 0,
    types: 1,
  );
  CatalogImpact typeImpact = const CatalogImpact(places: 0, proposals: 0);
  CatalogEntry? deletedEntry;
  bool inactiveType = false;
  String? lastTypeSearch;

  @override
  Future<CatalogPage> list({
    required CatalogKind kind,
    required CatalogStatusFilter status,
    required int page,
    String? search,
    int? categoryId,
  }) async {
    lastStatus = status;
    if (kind == CatalogKind.types) {
      lastTypeSearch = search;
      return CatalogPage(
        entries: [
          CatalogEntry(
            id: 3,
            name: 'Sendero',
            code: 'naturaleza.sendero',
            active: !inactiveType,
          ),
        ],
        hasNextPage: false,
      );
    }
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
  Future<void> createCategory({
    required String name,
    String? description,
  }) async {
    createdCategoryName = name;
  }

  @override
  Future<void> createType({
    required CatalogEntry category,
    required String name,
    String? description,
  }) async {
    createdTypeCategory = category;
    createdTypeName = name;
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

  @override
  Future<CatalogImpact> impact({
    required CatalogKind kind,
    required CatalogEntry entry,
  }) async => kind == CatalogKind.types ? typeImpact : categoryImpact;

  @override
  Future<void> delete({
    required CatalogKind kind,
    required CatalogEntry entry,
  }) async {
    deletedEntry = entry;
  }
}
