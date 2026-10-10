import 'package:supabase_flutter/supabase_flutter.dart';

class AdminUserProfile {
  const AdminUserProfile({
    required this.id,
    required this.roleId,
    this.name,
    this.email,
    this.deactivatedAt,
  });

  final String id;
  final String? name;
  final String? email;
  final int roleId;
  final DateTime? deactivatedAt;
  bool get isActive => deactivatedAt == null;

  String get displayName => name?.trim().isNotEmpty == true
      ? name!.trim()
      : email?.trim().isNotEmpty == true
      ? email!.trim()
      : 'Cuenta sin nombre';

  AdminUserProfile withRole(int value) => AdminUserProfile(
    id: id,
    name: name,
    email: email,
    roleId: value,
    deactivatedAt: deactivatedAt,
  );
  AdminUserProfile withName(String value) => AdminUserProfile(
    id: id,
    name: value,
    email: email,
    roleId: roleId,
    deactivatedAt: deactivatedAt,
  );
  AdminUserProfile withActive(bool active) => AdminUserProfile(
    id: id,
    name: name,
    email: email,
    roleId: roleId,
    deactivatedAt: active ? null : DateTime.now(),
  );
}

class AdminUserRole {
  const AdminUserRole({required this.id, required this.code});

  final int id;
  final String code;

  String get label => switch (code) {
    'normal' => 'Cuenta normal',
    'proponente_lugares' => 'Proponente de lugares',
    'revisor_lugares' => 'Revisor de lugares',
    'organizador_verificado' => 'Organizador verificado',
    'admin' => 'Administrador',
    _ => code,
  };
}

class AdminUsersPage {
  const AdminUsersPage({required this.profiles, required this.hasNextPage});

  final List<AdminUserProfile> profiles;
  final bool hasNextPage;
}

abstract class AdminUsersRepository {
  String? get currentUserId;
  Future<AdminUsersPage> listProfiles({
    required int page,
    String? name,
    int? roleId,
  });
  Future<List<AdminUserRole>> listRoles();
  Future<void> changeRole(String profileId, int roleId);
  Future<void> changeName(String profileId, String name);
  Future<void> setActive(String profileId, bool active);
}

class SupabaseAdminUsersRepository implements AdminUsersRepository {
  const SupabaseAdminUsersRepository(this.client);

  final SupabaseClient client;
  static const pageSize = 20;

  @override
  String? get currentUserId => client.auth.currentUser?.id;

  @override
  Future<AdminUsersPage> listProfiles({
    required int page,
    String? name,
    int? roleId,
  }) async {
    if (page < 0) throw ArgumentError.value(page, 'page');
    var query = client
        .from('perfiles')
        .select('id,nombre_completo,email,id_rol,desactivado_en');
    final trimmedName = name?.trim();
    if (trimmedName != null && trimmedName.isNotEmpty) {
      final escapedName = trimmedName
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      query = query.ilike('nombre_completo', '%$escapedName%');
    }
    if (roleId != null) query = query.eq('id_rol', roleId);
    final offset = page * pageSize;
    final rows = await query
        .order('fecha_creacion', ascending: false)
        .order('id')
        .range(offset, offset + pageSize);
    return AdminUsersPage(
      profiles: [
        for (final row in rows.take(pageSize))
          AdminUserProfile(
            id: row['id'] as String,
            name: row['nombre_completo'] as String?,
            email: row['email'] as String?,
            roleId: row['id_rol'] as int,
            deactivatedAt: DateTime.tryParse(
              row['desactivado_en'] as String? ?? '',
            ),
          ),
      ],
      hasNextPage: rows.length > pageSize,
    );
  }

  @override
  Future<List<AdminUserRole>> listRoles() async {
    final rows = await client.from('roles').select('id,nombre').order('id');
    return [
      for (final row in rows)
        AdminUserRole(id: row['id'] as int, code: row['nombre'] as String),
    ];
  }

  @override
  Future<void> changeRole(String profileId, int roleId) async {
    if (profileId == currentUserId) {
      throw StateError('No puedes cambiar tu propio rol desde esta pantalla.');
    }
    final rows = await client
        .from('perfiles')
        .update({'id_rol': roleId})
        .eq('id', profileId)
        .select('id');
    if (rows.isEmpty) {
      throw StateError('No se encontró el perfil o no tienes permiso.');
    }
  }

  @override
  Future<void> changeName(String profileId, String name) async {
    await _invoke('update_name', profileId, {'name': name.trim()});
  }

  @override
  Future<void> setActive(String profileId, bool active) async {
    await _invoke('set_active', profileId, {'active': active});
  }

  Future<void> _invoke(
    String action,
    String profileId,
    Map<String, Object> fields,
  ) async {
    if (profileId == currentUserId) {
      throw StateError(
        'No puedes modificar tu propia cuenta desde esta pantalla.',
      );
    }
    final response = await client.functions.invoke(
      'admin-usuarios',
      body: {'action': action, 'userId': profileId, ...fields},
    );
    final data = response.data;
    if (response.status < 200 ||
        response.status >= 300 ||
        data is! Map ||
        data['ok'] != true) {
      throw StateError(
        data is Map && data['error'] is String
            ? data['error'] as String
            : 'No se pudo actualizar el usuario.',
      );
    }
  }
}
