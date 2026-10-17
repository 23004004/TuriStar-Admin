import 'package:flutter/material.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/data/account_profile_repository.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';

class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({
    super.key,
    required this.userId,
    required this.repository,
    required this.onSignOut,
    this.authEmail,
  });

  final String? userId;
  final String? authEmail;
  final AccountProfileRepository repository;
  final Future<void> Function() onSignOut;

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  AccountProfile? _profile;
  String? _error;
  String? _signOutError;
  bool _loading = true;
  bool _signingOut = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
    });
    final userId = widget.userId;
    if (userId == null) {
      setState(() {
        _loading = false;
        _error = 'No hay una sesión activa para consultar el perfil.';
      });
      return;
    }
    try {
      final profile = await widget.repository.load(userId);
      if (!mounted || revision != _revision) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loading = false;
        _error = 'No se pudo cargar el perfil. Reintenta.';
      });
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() {
      _signingOut = true;
      _signOutError = null;
    });
    try {
      await widget.onSignOut();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _signingOut = false;
          _signOutError = 'No se pudo cerrar la sesión. Reintenta.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi perfil'),
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            if (_loading && profile == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && profile == null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else if (profile != null) ...[
              _header(profile),
              const SizedBox(height: 16),
              _accountDetails(profile),
              const SizedBox(height: 16),
              _workload(profile),
            ],
            if (_error != null && profile != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!),
              ),
            const SizedBox(height: 24),
            if (_signOutError != null) ...[
              Text(
                _signOutError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout_rounded),
              label: Text(_signingOut ? 'Cerrando sesión...' : 'Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AccountProfile profile) {
    final theme = Theme.of(context);
    final name = profile.name?.isNotEmpty == true
        ? profile.name!
        : 'Nombre no registrado';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.paleBlue,
        border: Border.all(color: AppColors.outlineSoft),
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_outline_rounded,
              color: AppColors.blue,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.role == AdminRole.admin
                      ? 'Administrador'
                      : 'Revisor de lugares',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.charcoal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountDetails(AccountProfile profile) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Datos de la cuenta',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          _detail(
            Icons.email_outlined,
            'Correo',
            profile.email?.isNotEmpty == true
                ? profile.email!
                : widget.authEmail ?? 'No disponible',
          ),
          const Divider(height: 28),
          _detail(
            Icons.badge_outlined,
            'Rol',
            profile.role == AdminRole.admin
                ? 'Administrador'
                : 'Revisor de lugares',
          ),
          const Divider(height: 28),
          _detail(
            profile.active ? Icons.check_circle_outline : Icons.block_outlined,
            'Estado',
            profile.active ? 'Cuenta activa' : 'Cuenta inactiva',
          ),
        ],
      ),
    ),
  );

  Widget _detail(IconData icon, String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: AppColors.blue, size: 22),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: AppColors.charcoal),
            ),
            const SizedBox(height: 3),
            SelectableText(
              value,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _workload(AccountProfile profile) {
    const limit = ReviewProposalsRepository.maxAssignments;
    final assigned = profile.assignedProposals;
    final available = (limit - assigned).clamp(0, limit);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mi carga de revisión',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              '$assigned de $limit cupos ocupados',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: (assigned / limit).clamp(0.0, 1.0),
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
              backgroundColor: AppColors.paleBlue,
              color: AppColors.blue,
            ),
            const SizedBox(height: 10),
            Text(
              '$available ${available == 1 ? 'cupo disponible' : 'cupos disponibles'}',
            ),
            const SizedBox(height: 10),
            Text(
              'Solo las propuestas en curso ocupan cupo. Al rechazar o publicar una propuesta asignada, conserva a su responsable y deja libre ese cupo.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.charcoal),
            ),
          ],
        ),
      ),
    );
  }
}
