import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/admission/place_admission.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

void main() {
  test('el resumen administrativo muestra los precios por público', () {
    final summary = admissionScheduleText(const {
      'version': 1,
      'reglas': [
        {'publico': 'afiliado', 'tipo': 'gratuita'},
        {
          'publico': 'nacional',
          'tipo': 'de_pago',
          'importes': {'GTQ': 8, 'USD': 1},
        },
        {
          'publico': 'extranjero',
          'tipo': 'de_pago',
          'importes': {'GTQ': 80, 'USD': 10},
        },
      ],
    });

    expect(
      summary,
      [
        'Afiliados y beneficiarios · Entrada gratuita',
        r'Nacionales · Q8.00 / US$1.00',
        r'Extranjeros · Q80.00 / US$10.00',
      ].join('\n'),
    );
  });

  test('el cupo cuenta solo propuestas en curso con asignación', () async {
    final requests = <Uri>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request.url);
        final body =
            request.url.path.endsWith('/rpc/listar_personal_revision_lugares')
            ? '[{"id":"reviewer","nombre":"Revisor","rol":"revisor_lugares"}]'
            : request.url.path.endsWith('/propuestas_lugares')
            ? '[{"asignado_a":"reviewer"}]'
            : throw StateError('Consulta inesperada: ${request.url.path}');
        return http.Response(
          body,
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final reviewers = await ReviewProposalsRepository(client).reviewers();
    final proposals = requests.singleWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(
      requests.any(
        (uri) => uri.path.endsWith('/rpc/listar_personal_revision_lugares'),
      ),
      isTrue,
    );
    expect(proposals.queryParameters['asignado_a'], 'not.is.null');
    expect(
      proposals.queryParameters['estado'],
      'in.("pendiente_revision","en_revision","cambios_solicitados")',
    );
    expect(reviewers.single.active, 1);
    client.dispose();
  });

  test(
    'la carga del equipo consulta todas las páginas de asignaciones',
    () async {
      var pages = 0;
      final pageRequests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith(
            '/rpc/listar_personal_revision_lugares',
          )) {
            return http.Response(
              '[{"id":"reviewer","nombre":"Revisor","rol":"revisor_lugares"}]',
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          if (request.url.path.endsWith('/propuestas_lugares')) {
            pages++;
            pageRequests.add(request);
            final rows = pages == 1
                ? List.generate(
                    ReviewProposalsRepository.assignmentCountPageSize,
                    (index) => {'id': '$index', 'asignado_a': 'reviewer'},
                  )
                : [
                    {'id': 'last', 'asignado_a': 'reviewer'},
                  ];
            return http.Response(
              jsonEncode(rows),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          throw StateError('Consulta inesperada: ${request.url.path}');
        }),
      );
      final reviewers = await ReviewProposalsRepository(client).reviewers();
      expect(pages, 2);
      expect(pageRequests[0].url.queryParameters['offset'], '0');
      expect(pageRequests[1].url.queryParameters['offset'], '500');
      expect(
        pageRequests[0].url.queryParameters['order'],
        startsWith('id.asc'),
      );
      expect(
        reviewers.single.active,
        ReviewProposalsRepository.assignmentCountPageSize + 1,
      );
      client.dispose();
    },
  );

  test('la lista general muestra solo estados activos y separa rechazadas y publicadas', () async {
    final requests = <Uri>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request.url);
        if (request.url.path.endsWith('/propuestas_lugares')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'proposal',
                'nombre': 'Parque Berlin',
                'estado': 'aprobada_publicada',
                'creado_en': '2026-10-02T12:00:00Z',
                'id_categoria': 1,
                'autor_id': 'author',
                'asignado_a': null,
                'ultimo_revisor_id': 'reviewer',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/categorias')) {
          return http.Response(
            '[{"id":1,"nombre":"Naturaleza"}]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        throw StateError('Consulta inesperada: ${request.url.path}');
      }),
    );
    final repository = ReviewProposalsRepository(client);

    await repository.list();
    final general = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(
      general.queryParameters['estado'],
      'in.("pendiente_revision","en_revision","cambios_solicitados")',
    );

    requests.clear();
    await repository.list(status: 'rechazada');
    final rejected = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(rejected.queryParameters['estado'], 'eq.rechazada');

    requests.clear();
    final published = await repository.list(
      status: 'aprobada_publicada',
      assignedTo: 'reviewer',
    );
    final filtered = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(filtered.queryParameters['estado'], 'eq.aprobada_publicada');
    expect(filtered.queryParameters['ultimo_revisor_id'], 'eq.reviewer');
    expect(filtered.queryParameters.containsKey('asignado_a'), isFalse);
    expect(published.single.responsibleId, 'reviewer');

    requests.clear();
    await repository.list(
      status: 'cambios_solicitados',
      assignedTo: 'reviewer',
    );
    final waiting = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(waiting.queryParameters['ultimo_revisor_id'], 'eq.reviewer');

    requests.clear();
    await repository.list(assignedTo: 'reviewer');
    final generalByReviewer = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(
      generalByReviewer.queryParameters['or'],
      contains('estado.eq.cambios_solicitados,ultimo_revisor_id.eq.reviewer'),
    );

    requests.clear();
    await repository.list(assignedTo: 'reviewer', strictAssignment: true);
    final mine = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(mine.queryParameters['asignado_a'], 'eq.reviewer');
    expect(mine.queryParameters.containsKey('or'), isFalse);

    requests.clear();
    await repository.list(unassigned: true, strictAssignment: true);
    final unassigned = requests.firstWhere(
      (uri) => uri.path.endsWith('/propuestas_lugares'),
    );
    expect(unassigned.queryParameters['asignado_a'], 'is.null');
    expect(unassigned.queryParameters.containsKey('or'), isFalse);

    client.dispose();
  });
}
