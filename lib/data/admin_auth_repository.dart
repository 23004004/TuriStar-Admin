import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AdminRole { reviewer, admin }

class AdminAccessDenied implements Exception {
  const AdminAccessDenied();
}

class AdminAuthRepository {
  AdminAuthRepository(this.client);

  static const redirectUrl = 'turistar-admin://login-callback';
  final SupabaseClient client;

  Future<AdminRole?> currentRole() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final profiles = await client
        .from('perfiles')
        .select('id_rol,desactivado_en')
        .eq('id', user.id)
        .limit(1);
    if (profiles.isEmpty || profiles.first['desactivado_en'] != null) {
      return null;
    }
    final roles = await client
        .from('roles')
        .select('nombre')
        .eq('id', profiles.first['id_rol'])
        .limit(1);
    if (roles.isEmpty) return null;
    return switch (roles.first['nombre']) {
      'revisor_lugares' => AdminRole.reviewer,
      'admin' => AdminRole.admin,
      _ => null,
    };
  }

  Future<AdminRole> signInWithEmail(String email, String password) async {
    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (response.session == null) {
      throw const AuthException('No se pudo iniciar sesión.');
    }
    return _requireAuthorizedRole();
  }

  Future<void> signInWithGoogle() async {
    final launched = await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? Uri.base.origin : redirectUrl,
      authScreenLaunchMode:
          !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? LaunchMode.externalApplication
          : LaunchMode.platformDefault,
    );
    if (!launched) {
      throw const AuthException('No se pudo abrir el acceso con Google.');
    }
  }

  Future<AdminRole> _requireAuthorizedRole() async {
    try {
      final role = await currentRole();
      if (role != null) return role;
      await client.auth.signOut();
      throw const AdminAccessDenied();
    } on AdminAccessDenied {
      rethrow;
    } catch (_) {
      await client.auth.signOut();
      rethrow;
    }
  }

  Future<void> signOut() => client.auth.signOut();
}
