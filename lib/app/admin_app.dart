import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/screens/dashboard_screen.dart';
import 'package:turistar_admin/screens/login_screen.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.client});

  final SupabaseClient client;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TuriStar Gestión',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: AdminAccessGate(repository: AdminAuthRepository(client)),
  );
}

class AdminAccessGate extends StatefulWidget {
  const AdminAccessGate({super.key, required this.repository});

  final AdminAuthRepository repository;

  @override
  State<AdminAccessGate> createState() => _AdminAccessGateState();
}

class _AdminAccessGateState extends State<AdminAccessGate>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSubscription;
  AdminRole? _role;
  String? _message;
  bool _loading = true;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = widget.repository.client.auth.onAuthStateChange.listen(
      (_) => _resolveSession(),
    );
    _resolveSession();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.repository.client.auth.currentUser != null) {
      _resolveSession();
    }
  }

  Future<void> _resolveSession() async {
    final revision = ++_revision;
    if (widget.repository.client.auth.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _role = null;
        _loading = false;
      });
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final role = await widget.repository.currentRole();
      if (!mounted || revision != _revision) return;
      if (role == null) {
        setState(
          () => _message = 'Esta cuenta no tiene acceso a TuriStar Gestión.',
        );
        await widget.repository.signOut();
        return;
      } else {
        setState(() {
          _role = role;
          _message = null;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _role = null;
        _message = 'No se pudo verificar tu permiso. Reintenta.';
        _loading = false;
      });
    }
  }

  Future<void> _emailLogin(String email, String password) async {
    final role = await widget.repository.signInWithEmail(email, password);
    if (!mounted) return;
    setState(() {
      _role = role;
      _message = null;
      _loading = false;
    });
  }

  Future<void> _logout() async {
    await widget.repository.signOut();
    if (!mounted) return;
    setState(() {
      _role = null;
      _message = null;
      _loading = false;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final role = _role;
    if (role != null) {
      return DashboardScreen(
        role: role,
        client: widget.repository.client,
        onSignOut: _logout,
      );
    }
    return LoginScreen(
      message: _message,
      onEmailLogin: _emailLogin,
      onGoogleLogin: widget.repository.signInWithGoogle,
      onRetryAccess: _resolveSession,
    );
  }
}
