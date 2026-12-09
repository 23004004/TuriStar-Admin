import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/places_repository.dart';
import 'package:turistar_admin/screens/place_editor_screen.dart';
import 'package:turistar_admin/screens/places_screen.dart';

void main() {
  test('el tarifario conserva las demás propiedades y protege ediciones concurrentes', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          requests.length == 1 ? '[{"id":"place"}]' : '[]',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    const original = {
      'schema_version': 1,
      'values': {
        'visita.duracion_minutos': 45,
        'acceso.indicaciones': 'Entrada, frente al parque',
        'visita.tarifa_tipo': 'gratuita',
      },
    };
    Future<void> save() => SupabasePlacesRepository(client).updatePlace(
      id: 'place',
      name: 'Parque Berlin',
      categoryId: 2,
      requiresGpsVerification: false,
      requiresQrVerification: false,
      requiresPhotoVerification: false,
      requiresNfcVerification: false,
      admission: (
        originalDetails: original,
        values: const {
          'visita.tarifa_tipo': 'de_pago',
          'visita.tarifario': {
            'version': 1,
            'general': {'GTQ': 20},
          },
        },
      ),
    );
    await save();
    expect(requests.single.url.queryParameters['detalles_extra'], 'eq.${jsonEncode(original)}');
    final updated = jsonDecode(requests.single.body)['detalles_extra'];
    expect(updated['values']['visita.duracion_minutos'], 45);
    expect(updated['values']['acceso.indicaciones'], 'Entrada, frente al parque');
    expect(updated['values']['visita.tarifa_tipo'], 'de_pago');
    expect(updated['values']['visita.tarifario']['general'], {'GTQ': 20});

    await expectLater(save(), throwsStateError);
    expect(requests.last.url.queryParameters['detalles_extra'], 'eq.${jsonEncode(updated)}');
    expect(jsonDecode(requests.last.body).containsKey('detalles_extra'), isFalse);
  });

  test('un rechazo al reemplazar la imagen se propaga sin borrar referencias', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final imageWrite = request.url.path.endsWith('/lugares_imagenes');
        return http.Response(
          imageWrite ? '{"code":"42501","message":"Reemplazo rechazado"}' : '{"id":"place"}',
          imageWrite ? 403 : 200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    await expectLater(
      SupabasePlacesRepository(client).updatePlace(
        id: 'place',
        name: 'Parque Berlin',
        categoryId: 2,
        requiresGpsVerification: false,
        requiresQrVerification: false,
        requiresPhotoVerification: false,
        requiresNfcVerification: false,
        images: const [PlaceImage(storagePath: 'new-image.jpg', order: 2)],
      ),
      throwsA(isA<PostgrestException>()),
    );

    final imageWrite = requests.singleWhere(
      (request) => request.url.path.endsWith('/lugares_imagenes'),
    );
    expect(imageWrite.method, 'POST');
    expect(imageWrite.url.queryParameters['on_conflict'], 'id_lugar,orden');
    expect(jsonDecode(imageWrite.body).single['orden'], 2);
    expect(requests.where((request) => request.method == 'DELETE'), isEmpty);
  });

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
              : path.endsWith('/lugares_imagenes')
              ? '[]'
              : path.endsWith('/lugares_desafios_fotos')
              ? '[]'
              : path.endsWith('/lugares_marcadores_ar')
              ? '[]'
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

  testWidgets('el editor ajusta una categoría larga y el encabezado AR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const longCategory = 'Centro histórico, cultural y patrimonial';
    final repository = _FakePlacesRepository(
      extraCategory: const PlaceCategory(id: 3, name: longCategory),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PlaceEditorScreen(
          place: repository.place,
          images: const [],
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    final category = find.byType(DropdownButtonFormField<int>);
    await tester.scrollUntilVisible(category, 150, scrollable: scrollable);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.text(longCategory));
    await tester.pumpAndSettle();
    expect(tester.state<FormFieldState<int>>(category).value, 3);

    final arTitle = find.text('Marcadores AR y Audioguías (Puntos AR)');
    await tester.scrollUntilVisible(arTitle, 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(arTitle.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'administrador ve validaciones de visita, abre editor y guarda cambios',
    (tester) async {
      final repository = _FakePlacesRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlacesScreen(repository: repository, role: AdminRole.admin),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir detalle
      await tester.tap(find.text('Parque Berlin'));
      await tester.pumpAndSettle();

      // Verificar que se muestre el botón de editar
      expect(find.text('Editar sitio turístico'), findsOneWidget);

      // Desplazarse para verificar que se muestre la sección de validaciones de visita
      final validationsHeader = find.text('Validaciones de visita');
      await tester.scrollUntilVisible(validationsHeader, 200);
      expect(validationsHeader, findsOneWidget);
      expect(find.text('Ubicación / GPS'), findsOneWidget);
      expect(find.text('Código QR en el sitio'), findsOneWidget);
      expect(find.text('Fotografía en el sitio'), findsOneWidget);
      expect(find.text('Etiqueta NFC en el sitio'), findsOneWidget);

      // Abrir el editor de sitio mediante el botón del AppBar
      await tester.tap(find.byTooltip('Editar sitio'));
      await tester.pumpAndSettle();

      // Comprobar campos del editor
      expect(find.text('Editar sitio turístico'), findsWidgets);
      expect(find.text('Fotografía del sitio'), findsOneWidget);
      expect(find.text('Información general'), findsOneWidget);

      // Modificar el nombre
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del sitio *'),
        'Parque Berlin Renovado',
      );

      // Desplazarse hacia la opción de verificación QR
      final qrSwitch = find.widgetWithText(
        SwitchListTile,
        'Verificación por Código QR',
      );
      await tester.scrollUntilVisible(
        qrSwitch,
        200,
        scrollable: find.descendant(
          of: find.byType(PlaceEditorScreen),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.ensureVisible(qrSwitch);
      await tester.pumpAndSettle();
      expect(qrSwitch, findsOneWidget);
      await tester.tap(qrSwitch);
      await tester.pumpAndSettle();

      // Guardar cambios desde la barra superior
      await tester.tap(find.widgetWithText(TextButton, 'Guardar'));
      await tester.pumpAndSettle();

      // Verificar que el repositorio recibió los cambios
      expect(repository.updatedName, 'Parque Berlin Renovado');
      expect(repository.updatedRequiresQr, isTrue);
    },
  );
}

class _FakePlacesRepository implements PlacesRepository {
  _FakePlacesRepository({this.extraCategory});

  final PlaceCategory? extraCategory;
  bool published = true;
  bool? savedPublished;
  String? savedReason;
  bool? includeHistory;
  PlacePublicationFilter? lastFilter;

  String? updatedName;
  int? updatedCategoryId;
  String? updatedDescription;
  String? updatedDepartment;
  bool? updatedRequiresGps;
  int? updatedGpsRadius;
  bool? updatedRequiresQr;
  String? updatedQrCode;
  bool? updatedRequiresPhoto;
  bool? updatedRequiresNfc;
  String? updatedNfcCode;
  String? updatedBadgeIcon;
  String? updatedBadgeTitle;
  List<PlaceImage>? updatedImages;

  ManagedPlace get place => ManagedPlace(
    id: 'place',
    name: updatedName ?? 'Parque Berlin',
    categoryId: updatedCategoryId ?? 2,
    category: updatedCategoryId == 1 ? 'Categoria de Prueba' : 'Naturaleza',
    published: published,
    description: updatedDescription ?? 'Un parque',
    department: updatedDepartment ?? 'Guatemala',
    requiresGpsVerification: updatedRequiresGps ?? true,
    gpsRadiusMeters: updatedGpsRadius ?? 300,
    requiresQrVerification: updatedRequiresQr ?? false,
    expectedQrCode: updatedQrCode,
    requiresPhotoVerification: updatedRequiresPhoto ?? true,
    requiresNfcVerification: updatedRequiresNfc ?? false,
    expectedNfcCode: updatedNfcCode,
    badgeIcon: updatedBadgeIcon ?? 'workspace_premium',
    badgeTitle: updatedBadgeTitle ?? 'Explorador Berlin',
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
      images: updatedImages ?? const [],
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

  @override
  Future<List<PlaceCategory>> loadCategories() async => [
    const PlaceCategory(id: 1, name: 'Categoria de Prueba'),
    const PlaceCategory(id: 2, name: 'Naturaleza'),
    ?extraCategory,
  ];

  @override
  Future<List<PlaceDepartment>> loadDepartments() async => const [
    PlaceDepartment(code: '010', name: 'Guatemala'),
    PlaceDepartment(code: '030', name: 'Sacatepéquez'),
  ];

  @override
  Future<Uint8List> downloadImage(String path) async => Uint8List.fromList([
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
    0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137,
    0, 0, 0, 11, 73, 68, 65, 84, 120, 156, 99, 96, 0, 0, 0, 2,
    0, 1, 229, 39, 222, 250, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
  ]);

  @override
  Future<List<PlaceChallengeItem>> loadChallenges(String placeId) async => [
    const PlaceChallengeItem(
      id: 'chal-1',
      placeId: 'place',
      title: 'Monumento del Parque',
      referencePhotoPath: 'desafios/place/monumento.jpg',
    ),
  ];

  @override
  Future<List<PlaceArMarkerItem>> loadArMarkers(String placeId) async => const [];

  @override
  Future<String> uploadChallengePhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'desafios/$placeId/${fileName ?? "chal.jpg"}';

  @override
  Future<String> uploadArMarkerPhoto(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'marcadores_ar/$placeId/${fileName ?? "marker.jpg"}';

  @override
  Future<String> uploadArAudio(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'audios_ar/$placeId/${fileName ?? "audio.mp3"}';

  @override
  Future<void> saveChallenge(PlaceChallengeItem challenge) async {}

  @override
  Future<void> deleteStorageFiles(List<String> paths) async {}

  @override
  Future<void> deleteChallenge(String challengeId) async {}

  @override
  Future<void> saveArMarker(PlaceArMarkerItem marker) async {}

  @override
  Future<void> deleteArMarker(String markerId) async {}

  @override
  Future<String> uploadImage(
    String placeId,
    Uint8List bytes, {
    String? fileName,
  }) async =>
      'lugares/$placeId/${fileName ?? "test.jpg"}';

  @override
  Future<void> updatePlace({
    required String id,
    required String name,
    required int categoryId,
    String? description,
    String? department,
    String? departmentCode,
    String? municipality,
    required bool requiresGpsVerification,
    int? gpsRadiusMeters,
    required bool requiresQrVerification,
    String? expectedQrCode,
    required bool requiresPhotoVerification,
    required bool requiresNfcVerification,
    String? expectedNfcCode,
    String? badgeIcon,
    String? badgeTitle,
    List<PlaceImage>? images,
    AdmissionUpdate? admission,
  }) async {
    updatedName = name;
    updatedCategoryId = categoryId;
    updatedDescription = description;
    updatedDepartment = department;
    updatedRequiresGps = requiresGpsVerification;
    updatedGpsRadius = gpsRadiusMeters;
    updatedRequiresQr = requiresQrVerification;
    updatedQrCode = expectedQrCode;
    updatedRequiresPhoto = requiresPhotoVerification;
    updatedRequiresNfc = requiresNfcVerification;
    updatedNfcCode = expectedNfcCode;
    updatedBadgeIcon = badgeIcon;
    updatedBadgeTitle = badgeTitle;
    updatedImages = images;
  }
}
