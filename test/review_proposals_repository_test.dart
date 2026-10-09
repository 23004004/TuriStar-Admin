import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

void main() {
  test(
    'la lista general excluye publicadas y la pestaña usa el aprobador',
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
      expect(general.queryParameters['estado'], 'neq.aprobada_publicada');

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

      client.dispose();
    },
  );
}
