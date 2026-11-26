import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ExcursionModerationRepository {
  Future<List<Map<String, dynamic>>> list(int offset);
  Future<void> unpublish(String id, String reason);
}

class SupabaseExcursionModerationRepository
    implements ExcursionModerationRepository {
  SupabaseExcursionModerationRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;

  @override
  Future<List<Map<String, dynamic>>> list(int offset) async {
    final rows = await client.rpc<List<dynamic>>(
      'listar_excursiones_gestion',
      params: {'p_offset': offset},
    );
    return rows.cast<Map<String, dynamic>>();
  }

  @override
  Future<void> unpublish(String id, String reason) async {
    await client.rpc<void>(
      'despublicar_excursion',
      params: {'p_excursion': id, 'p_motivo': reason},
    );
  }
}
