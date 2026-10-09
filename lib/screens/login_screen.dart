import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onEmailLogin,
    required this.onGoogleLogin,
    required this.onRetryAccess,
    this.message,
  });

  final Future<void> Function(String email, String password) onEmailLogin;
  final Future<void> Function() onGoogleLogin;
  final Future<void> Function() onRetryAccess;
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onEmailLogin(_email.text.trim(), _password.text);
    } on AdminAccessDenied {
      if (mounted) {
        setState(
          () => _error = 'Esta cuenta no tiene acceso a TuriStar Gestión.',
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(
          () => _error = switch (error.code) {
            'invalid_credentials' => 'Correo o contraseña incorrectos.',
            'email_not_confirmed' => 'Confirma tu correo antes de ingresar.',
            _ => 'No se pudo iniciar sesión. Inténtalo de nuevo.',
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo iniciar sesión. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitGoogle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onGoogleLogin();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo iniciar sesión con Google.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Iniciar sesión')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SvgPicture.asset(
                      'assets/branding/turistar_isotype_color.svg',
                      width: 54,
                      height: 54,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xLarge),
                  Text(
                    'Te damos la bienvenida',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text(
                    'Ingresa con una cuenta de revisión o administración de TuriStar.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: AppSpacing.xLarge),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) {
                        return 'Ingresa tu correo electrónico.';
                      }
                      if (!email.contains('@') || !email.contains('.')) {
                        return 'Ingresa un correo válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _submitEmail(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: _obscure
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Ingresa tu contraseña.'
                        : null,
                  ),
                  if (_error != null || widget.message != null) ...[
                    const SizedBox(height: AppSpacing.medium),
                    Text(
                      _error ?? widget.message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    if (widget.message ==
                        'No se pudo verificar tu permiso. Reintenta.')
                      TextButton(
                        onPressed: widget.onRetryAccess,
                        child: const Text('Reintentar'),
                      ),
                  ],
                  const SizedBox(height: AppSpacing.large),
                  FilledButton.icon(
                    onPressed: _busy ? null : _submitEmail,
                    icon: const Icon(Icons.login_rounded),
                    label: Text(_busy ? 'Ingresando...' : 'Ingresar'),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text('O ingresa con'),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.large),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _submitGoogle,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 32),
                    label: const Text('Continuar con Google'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
