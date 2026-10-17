import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/attribute_admin_repository.dart';
import 'package:turistar_admin/screens/attribute_editor_screen.dart';

const _id = '11111111-1111-4111-8111-111111111111';

AttributeInput _input({
  String code = 'visita.precio',
  String label = 'Precio',
  String group = 'visita',
  String type = 'decimal',
  Map<String, dynamic> config = const {'min': 0},
  String? unit = 'GTQ',
  int order = 1,
  List<int> categories = const [2],
}) => AttributeInput(
  code: code,
  label: label,
  group: group,
  dataType: type,
  configuration: config,
  unit: unit,
  active: false,
  filterable: false,
  featured: false,
  order: order,
  categoryIds: categories,
);

void main() {
  group('validación de propiedades', () {
    test('acepta una propiedad decimal', () {
      expect(_input().validate(), isNull);
    });
    test('rechaza código sin grupo', () {
      expect(_input(code: 'precio').validate(), contains('código'));
    });
    test('rechaza mayúsculas en el código', () {
      expect(_input(code: 'Visita.precio').validate(), contains('código'));
    });
    test('rechaza etiqueta vacía', () {
      expect(_input(label: ' ').validate(), contains('etiqueta'));
    });
    test('rechaza grupo no canónico', () {
      expect(_input(group: 'Mi Grupo').validate(), contains('grupo'));
    });
    test('rechaza grupo distinto del código', () {
      expect(_input(group: 'acceso').validate(), contains('coincidir'));
    });
    test('rechaza tipo desconocido', () {
      expect(_input(type: 'archivo').validate(), contains('tipo'));
    });
    test('rechaza orden negativo', () {
      expect(_input(order: -1).validate(), contains('orden'));
    });
    test('exige categoría', () {
      expect(_input(categories: []).validate(), contains('categoría'));
    });
    test('rechaza categorías repetidas', () {
      expect(_input(categories: [2, 2]).validate(), contains('categorías'));
    });
    test('rechaza límites invertidos', () {
      expect(
        _input(config: const {'min': 10, 'max': 1}).validate(),
        contains('límites'),
      );
    });
    test('rechaza decimales para entero', () {
      expect(
        _input(type: 'entero', config: const {'min': 1.5}).validate(),
        contains('límites'),
      );
    });
    test('rechaza longitud no entera', () {
      expect(
        _input(type: 'texto', config: const {'max_length': 2.5}).validate(),
        contains('longitud'),
      );
    });
    test('acepta opciones con códigos y etiquetas', () {
      expect(
        _input(
          type: 'opcion_unica',
          config: const {
            'opciones': ['gratuita', 'de_pago'],
            'etiquetas': {'gratuita': 'Gratis', 'de_pago': 'De pago'},
          },
        ).validate(),
        isNull,
      );
    });
    test('rechaza opciones duplicadas', () {
      expect(
        _input(
          type: 'opcion_multiple',
          config: const {
            'opciones': ['uno', 'uno'],
            'etiquetas': {'uno': 'Primero'},
          },
        ).validate(),
        contains('opción'),
      );
    });
    test('rechaza opción sin etiqueta', () {
      expect(
        _input(
          type: 'opcion_unica',
          config: const {
            'opciones': ['uno'],
            'etiquetas': <String, String>{},
          },
        ).validate(),
        contains('etiqueta'),
      );
    });
    test('rechaza día desconocido', () {
      expect(
        _input(
          type: 'horario',
          config: const {
            'dias': ['lunes'],
          },
        ).validate(),
        contains('días'),
      );
    });
    test('booleano no admite configuración', () {
      expect(
        _input(type: 'booleano', config: const {'min': 1}).validate(),
        contains('no necesita'),
      );
    });
  });

  test('envía el alta completa en un RPC atómico', () async {
    http.Request? saved;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        saved = request;
        return http.Response(
          '"$_id"',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final result = await SupabaseAttributeAdminRepository(client)
        .save(_input());
    expect(result, _id);
    expect(saved?.url.path, '/rest/v1/rpc/guardar_atributo_catalogo');
    expect(saved?.method, 'POST');
    final body = jsonDecode(saved!.body) as Map<String, dynamic>;
    expect(body['p_id'], isNull);
    expect(body['p_codigo'], 'visita.precio');
    expect(body['p_configuracion'], {'min': 0});
    expect(body['p_categoria_ids'], [2]);
    expect(body['p_activo'], false);
    client.dispose();
  });

  test('edición envía el identificador y conserva código y tipo', () async {
    http.Request? saved;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        saved = request;
        return http.Response(
          '"$_id"',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    await SupabaseAttributeAdminRepository(client).save(_input(), id: _id);
    final body = jsonDecode(saved!.body) as Map<String, dynamic>;
    expect(body['p_id'], _id);
    expect(body['p_codigo'], 'visita.precio');
    expect(body['p_tipo_dato'], 'decimal');
    client.dispose();
  });

  test('no llama a Supabase si la entrada es inválida', () async {
    var requests = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      SupabaseAttributeAdminRepository(client).save(_input(categories: [])),
      throwsArgumentError,
    );
    expect(requests, 0);
    client.dispose();
  });

  test('consulta categorías activas y excluye la histórica', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response(
          '[{"id":1,"nombre":"Categoria de Prueba","codigo":null},'
          '{"id":2,"nombre":"Naturaleza","codigo":"naturaleza"}]',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    final categories = await SupabaseAttributeAdminRepository(client)
        .categories();
    expect(categories.map((category) => category.name), ['Naturaleza']);
    client.dispose();
  });

  test('carga la definición y sus categorías', () async {
    final paths = <String>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('atributos_catalogo')) {
          return http.Response(
            jsonEncode({
              'id': _id,
              'codigo': 'visita.precio',
              'etiqueta': 'Precio',
              'descripcion': null,
              'grupo': 'visita',
              'tipo_dato': 'decimal',
              'configuracion': {'min': 0},
              'unidad': 'GTQ',
              'activo': true,
              'filtrable': true,
              'destacado': false,
              'orden': 2,
            }),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response(
          '[{"id_categoria":2}]',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final definition = await SupabaseAttributeAdminRepository(client).load(_id);
    expect(paths, [
      '/rest/v1/atributos_catalogo',
      '/rest/v1/atributos_categorias',
    ]);
    expect(definition.code, 'visita.precio');
    expect(definition.configuration, {'min': 0});
    expect(definition.categoryIds, [2]);
    expect(definition.filterable, isTrue);
    client.dispose();
  });

  testWidgets('alta exige categoría antes de guardar', (tester) async {
    final repository = _FakeAttributeRepository();
    await tester.pumpWidget(
      MaterialApp(home: AttributeEditorScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Código'),
      'visita.precio',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Etiqueta visible'),
      'Precio',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Grupo'), 'visita');
    tester.testTextInput.hide();
    await tester.scrollUntilVisible(
      find.text('Guardar propiedad'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Guardar propiedad'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 1400));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona al menos una categoría.'), findsOneWidget);
    expect(repository.saves, 0);
  });

  testWidgets('alta guarda una propiedad con categoría', (tester) async {
    final repository = _FakeAttributeRepository();
    await tester.pumpWidget(
      MaterialApp(home: AttributeEditorScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Código'),
      'visita.precio',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Etiqueta visible'),
      'Precio',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Grupo'), 'visita');
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naturaleza'));
    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar propiedad'));
    await tester.pumpAndSettle();
    expect(repository.saves, 1);
    expect(repository.saved?.categoryIds, [2]);
    expect(repository.saved?.configuration, {'max_length': 500});
  });

  testWidgets('edición bloquea código y tipo', (tester) async {
    final repository = _FakeAttributeRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: AttributeEditorScreen(repository: repository, id: _id),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Código'))
          .enabled,
      false,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .onChanged,
      isNull,
    );
    expect(find.text('Editar propiedad'), findsOneWidget);
  });

  testWidgets(
    'un fallo del servidor conserva el formulario y permite reintentar',
    (tester) async {
      final repository = _FakeAttributeRepository()..fail = true;
      await tester.pumpWidget(
        MaterialApp(home: AttributeEditorScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Código'),
        'visita.precio',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Etiqueta visible'),
        'Precio',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Grupo'), 'visita');
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Naturaleza'));
      await tester.drag(find.byType(ListView), const Offset(0, -450));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar propiedad'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo guardar la propiedad.'), findsOneWidget);
      expect(find.text('Crear propiedad'), findsOneWidget);
      expect(repository.saves, 1);
    },
  );
}

class _FakeAttributeRepository implements AttributeAdminRepository {
  int saves = 0;
  AttributeInput? saved;
  bool fail = false;

  @override
  Future<void> delete(String id) async {}

  @override
  Future<List<AttributeCategory>> categories() async => const [
    AttributeCategory(id: 2, name: 'Naturaleza'),
  ];

  @override
  Future<AttributeDefinition> load(String id) async =>
      const AttributeDefinition(
        id: _id,
        code: 'visita.precio',
        label: 'Precio',
        group: 'visita',
        dataType: 'decimal',
        configuration: {'min': 0},
        active: true,
        filterable: false,
        featured: false,
        order: 1,
        categoryIds: [2],
      );

  @override
  Future<String> save(AttributeInput input, {String? id}) async {
    saves++;
    saved = input;
    if (fail) throw StateError('Fallo simulado');
    return id ?? _id;
  }
}
