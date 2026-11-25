import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

enum OrganizerReviewQueue {
  unassigned('sin_responsable'),
  mine('mis_revisiones'),
  all('todo_en_curso'),
  team('equipo'),
  approved('aprobadas'),
  rejected('rechazadas');

  const OrganizerReviewQueue(this.code);
  final String code;
}

typedef OrganizerReviewQuota = ({int limit, int active});

class OrganizerReviewRepository {
  const OrganizerReviewRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;

  String? get currentUserId => client.auth.currentUser?.id;

  Future<List<Map<String, dynamic>>> queue({
    required OrganizerReviewQueue queue,
    required int offset,
    String? reviewerId,
  }) => client
      .rpc<List<Map<String, dynamic>>>(
        'bandeja_expedientes_organizador',
        params: {'p_bandeja': queue.code, 'p_revisor': reviewerId},
      )
      .range(offset, offset + pageSize - 1);

  Future<OrganizerReviewQuota> quota({int? newLimit}) async {
    final result = await client.rpc<Map<String, dynamic>>(
      'cupo_revision_organizador',
      params: {'p_nuevo': ?newLimit},
    );
    return (limit: result['limite'] as int, active: result['activas'] as int);
  }

  Future<List<Map<String, dynamic>>> team() =>
      client.rpc<List<Map<String, dynamic>>>('equipo_revision_organizador');

  Future<void> assign(String id, String? reviewerId) => client.rpc<void>(
    'asignar_expediente_organizador',
    params: {'p_id': id, 'p_destino': reviewerId},
  );

  Future<Map<String, dynamic>> detail(String id) async {
    final result = await client.rpc<Map<String, dynamic>?>(
      'detalle_expediente_organizador',
      params: {'p_id': id},
    );
    if (result == null) throw StateError('Expediente no disponible.');
    return result;
  }

  Future<List<Map<String, dynamic>>> history(String id) => client
      .from('expedientes_organizador_historial')
      .select('accion,motivo,creado_en')
      .eq('expediente_id', id)
      .order('id', ascending: false);

  Future<void> claim(String id) =>
      client.rpc<void>('reclamar_expediente_organizador', params: {'p_id': id});

  Future<void> decide(String id, int version, String status, String reason) =>
      client.rpc<void>(
        'decidir_expediente_organizador',
        params: {
          'p_id': id,
          'p_version': version,
          'p_estado': status,
          'p_motivo': reason,
        },
      );

  Future<Uint8List> download(String path) =>
      client.storage.from('expedientes_organizador').download(path);
}
