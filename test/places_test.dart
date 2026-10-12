import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/places_repository.dart';
import 'package:turistar_admin/screens/places_screen.dart';

void main() {
  test('Lugares filtra y pagina desde Supabase', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/categorias')) {
          return http.Response(
            '[{"id":2,"nombre":"Naturaleza"}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/lugares_turisticos')) {
          return http.Response(
            jsonEncode(
              List.generate(
                21,
                (index) => {
                  'id': 'place-$index',
                  'nombre': 'Parque $index',
                  'id_categoria': 2,
                  'descripcion_breve': null,
                  'departamento': null,
                  'municipio': null,
                  'publicado': false,
                  'publicado_en': null,
                },
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        throw StateError('Consulta inesperada: ${request.url}');
      }),
    );
    final page = await SupabasePlacesRepository(client).list(
      page: 1,
      filter: PlacePublicationFilter.unpublished,
      search: ' Parque ',
    );
    expect(page.places, hasLength(20));
    expect(page.hasNextPage, isTrue);
    expect(page.places.first.category, 'Naturaleza');
    final listing = requests.singleWhere(
      (request) => request.url.path.endsWith('/lugares_turisticos'),
    );
    expect(listing.url.queryParameters['publicado'], 'eq.false');
    expect(listing.url.queryParameters['nombre'], 'ilike.%Parque%');
    expect(listing.url.queryParameters['offset'], '20');
    expect(listing.url.queryParameters['limit'], '21');
    expect(
      listing.url.queryParameters['order'],
      'nombre.asc.nullslast,id.asc.nullslast',
    );
    client.dispose();
  });

  test(
    'el detalle consulta historial y el cambio usa el RPC protegido',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          final body = path.endsWith('/lugares_turisticos')
              ? jsonEncode({
                  'id': 'place',
                  'nombre': 'Parque Berlin',
                  'id_categoria': 2,
                  'descripcion_breve': 'Un parque',
                  'departamento': 'Guatemala',
                  'municipio': null,
                  'publicado': false,
                  'publicado_en': null,
                })
              : path.endsWith('/categorias')
              ? '[{"id":2,"nombre":"Naturaleza"}]'
              : path.endsWith('/lugares_publicacion_historial')
              ? '[{"actor_id":"admin","publicado_nuevo":false,"motivo":"En mantenimiento","creado_en":"2026-10-10T12:00:00Z"}]'
              : path.endsWith('/perfiles')
              ? '[{"id":"admin","nombre_completo":"Ana","email":"ana@example.com"}]'
              : path.endsWith('/rpc/establecer_publicacion_lugar')
              ? ''
              : throw StateError('Consulta inesperada: $path');
          return http.Response(
            body,
            path.endsWith('/rpc/establecer_publicacion_lugar') ? 204 : 200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      final repository = SupabasePlacesRepository(client);
      final detail = await repository.detail('place', includeHistory: true);
      expect(detail.place.category, 'Naturaleza');
      expect(detail.history.single.actor, 'Ana');
      expect(detail.history.single.reason, 'En mantenimiento');
      await repository.setPublished(
        'place',
        published: true,
        reason: '  Ya terminamos el mantenimiento.  ',
      );
      final rpc = requests.singleWhere(
        (request) =>
            request.url.path.endsWith('/rpc/establecer_publicacion_lugar'),
      );
      expect(jsonDecode(rpc.body), {
        'p_lugar_id': 'place',
        'p_publicado': true,
        'p_motivo': 'Ya terminamos el mantenimiento.',
      });
      client.dispose();
    },
  );

  testWidgets('administrador cambia publicación tras motivo y ve historial', (
    tester,
  ) async {
    final repository = _FakePlacesRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlacesScreen(repository: repository, role: AdminRole.admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Parque Berlin'), findsOneWidget);
    await tester.tap(find.text('Parque Berlin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Despublicar'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Despublicar').last,
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byType(TextFormField),
      'Obras de mantenimiento',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Despublicar').last);
    await tester.pumpAndSettle();
    expect(repository.savedPublished, isFalse);
    expect(repository.savedReason, 'Obras de mantenimiento');
    expect(find.text('Despublicado'), findsWidgets);
    expect(find.text('Volver a publicar'), findsOneWidget);
    expect(find.text('Historial de publicación'), findsOneWidget);
  });

  testWidgets('revisor solo consulta lugares publicados', (tester) async {
    final repository = _FakePlacesRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlacesScreen(repository: repository, role: AdminRole.reviewer),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.lastFilter, PlacePublicationFilter.published);
    expect(find.text('Despublicados'), findsNothing);
    await tester.tap(find.text('Parque Berlin'));
    await tester.pumpAndSettle();
    expect(find.text('Despublicar'), findsNothing);
    expect(find.text('Historial de publicación'), findsNothing);
    expect(repository.includeHistory, isFalse);
  });
}

class _FakePlacesRepository implements PlacesRepository {
  bool published = true;
  bool? savedPublished;
  String? savedReason;
  bool? includeHistory;
  PlacePublicationFilter? lastFilter;

  ManagedPlace get place => ManagedPlace(
    id: 'place',
    name: 'Parque Berlin',
    category: 'Naturaleza',
    published: published,
    description: 'Un parque',
    department: 'Guatemala',
  );

  @override
  Future<ManagedPlacesPage> list({
    required int page,
    required PlacePublicationFilter filter,
    String? search,
  }) async {
    lastFilter = filter;
    return ManagedPlacesPage(places: [place], hasNextPage: false);
  }

  @override
  Future<ManagedPlaceDetail> detail(
    String id, {
    required bool includeHistory,
  }) async {
    this.includeHistory = includeHistory;
    return ManagedPlaceDetail(
      place: place,
      history: published
          ? []
          : [
              PlacePublicationEvent(
                published: false,
                reason: 'Obras de mantenimiento',
                createdAt: DateTime.utc(2026, 10, 10),
                actor: 'Ana',
              ),
            ],
    );
  }

  @override
  Future<void> setPublished(
    String id, {
    required bool published,
    required String reason,
  }) async {
    this.published = published;
    savedPublished = published;
    savedReason = reason;
  }
}
