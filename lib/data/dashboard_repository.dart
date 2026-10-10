import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardRecentProposal {
  const DashboardRecentProposal({
    required this.id,
    required this.name,
    required this.status,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String status;
  final DateTime updatedAt;
}

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.pending,
    required this.inReview,
    required this.awaitingChanges,
    required this.publishedPlaces,
    required this.recent,
  });

  final int pending;
  final int inReview;
  final int awaitingChanges;
  final int publishedPlaces;
  final List<DashboardRecentProposal> recent;
}

abstract class DashboardDataRepository {
  Future<DashboardSnapshot> load();
}

class SupabaseDashboardRepository implements DashboardDataRepository {
  const SupabaseDashboardRepository(this.client);

  final SupabaseClient client;

  @override
  Future<DashboardSnapshot> load() async {
    final counts = await Future.wait<int>([
      client
          .from('propuestas_lugares')
          .count()
          .eq('estado', 'pendiente_revision'),
      client.from('propuestas_lugares').count().eq('estado', 'en_revision'),
      client
          .from('propuestas_lugares')
          .count()
          .eq('estado', 'cambios_solicitados'),
      client.from('lugares_turisticos').count().eq('publicado', true),
    ]);
    final rows = await client
        .from('propuestas_lugares')
        .select('id,nombre,estado,actualizado_en')
        .order('actualizado_en', ascending: false)
        .order('id')
        .limit(5);
    return DashboardSnapshot(
      pending: counts[0],
      inReview: counts[1],
      awaitingChanges: counts[2],
      publishedPlaces: counts[3],
      recent: [
        for (final row in rows)
          DashboardRecentProposal(
            id: row['id'] as String,
            name: row['nombre'] as String,
            status: row['estado'] as String,
            updatedAt: DateTime.parse(row['actualizado_en'] as String),
          ),
      ],
    );
  }
}
