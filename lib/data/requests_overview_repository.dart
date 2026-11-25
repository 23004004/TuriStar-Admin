import 'package:supabase_flutter/supabase_flutter.dart';

typedef RequestCounts = ({int pending, int approved, int rejected});

class RequestsOverviewRepository {
  const RequestsOverviewRepository(this.client);

  final SupabaseClient client;

  Future<RequestCounts> places() async {
    final counts = await Future.wait([
      client.from('propuestas_lugares').count().inFilter('estado', [
        'pendiente_revision',
        'en_revision',
        'cambios_solicitados',
      ]),
      client
          .from('propuestas_lugares')
          .count()
          .eq('estado', 'aprobada_publicada'),
      client.from('propuestas_lugares').count().eq('estado', 'rechazada'),
    ]);
    return (pending: counts[0], approved: counts[1], rejected: counts[2]);
  }

  Future<RequestCounts> excursions() async {
    final result = await client.rpc<Map<String, dynamic>>(
      'resumen_expedientes_organizador',
    );
    return (
      pending: result['pendientes'] as int,
      approved: result['aprobadas'] as int,
      rejected: result['rechazadas'] as int,
    );
  }
}
