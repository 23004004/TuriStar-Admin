import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

class AccountProfile {
  const AccountProfile({
    required this.name,
    required this.email,
    required this.role,
    required this.active,
    required this.assignedProposals,
  });

  final String? name;
  final String? email;
  final AdminRole role;
  final bool active;
  final int assignedProposals;
}

abstract class AccountProfileRepository {
  Future<AccountProfile> load(String userId);
}

class SupabaseAccountProfileRepository implements AccountProfileRepository {
  const SupabaseAccountProfileRepository(this.client);

  final SupabaseClient client;

  @override
  Future<AccountProfile> load(String userId) async {
    final profiles = await client
        .from('perfiles')
        .select('nombre_completo,email,id_rol,desactivado_en')
        .eq('id', userId)
        .limit(1);
    if (profiles.isEmpty) {
      throw StateError('No se encontró el perfil de esta cuenta.');
    }
    final profile = profiles.single;
    final roles = await client
        .from('roles')
        .select('nombre')
        .eq('id', profile['id_rol'])
        .limit(1);
    if (roles.isEmpty) {
      throw StateError('No se encontró el rol de esta cuenta.');
    }
    final role = switch (roles.single['nombre']) {
      'admin' => AdminRole.admin,
      'revisor_lugares' => AdminRole.reviewer,
      _ => throw StateError('Esta cuenta no tiene un rol de Gestión.'),
    };
    final assignedProposals = await client
        .from('propuestas_lugares')
        .count()
        .eq('asignado_a', userId)
        .inFilter('estado', ReviewProposalsRepository.activeAssignmentStatuses);
    return AccountProfile(
      name: (profile['nombre_completo'] as String?)?.trim(),
      email: (profile['email'] as String?)?.trim(),
      role: role,
      active: profile['desactivado_en'] == null,
      assignedProposals: assignedProposals,
    );
  }
}
