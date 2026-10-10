import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

void main() {
  test('el cupo cuenta toda propuesta que conserva una asignación', () async {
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
            ? '[{"asignado_a":"reviewer"},{"asignado_a":"reviewer"}]'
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
    expect(proposals.queryParameters.containsKey('estado'), isFalse);
    expect(reviewers.single.active, 2);
    client.dispose();
  });

  test(
    'la lista general muestra solo estados activos y separa rechazadas y publicadas',
    () async {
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

      client.dispose();
    },
  );
}
