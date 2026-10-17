import 'dart:async';

import 'package:flutter/material.dart';
import 'package:turistar_admin/widgets/app_dialog.dart';
import 'package:turistar_admin/data/admin_users_repository.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key, required this.repository});

  final AdminUsersRepository repository;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<AdminUserProfile>? _profiles;
  List<AdminUserRole> _roles = const [];
  String _search = '';
  int? _roleId;
  int _page = 0;
  bool _hasNextPage = false;
  Timer? _searchDebounce;
  int _requestRevision = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRolesAndPage();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadRolesAndPage() async {
    try {
      final roles = await widget.repository.listRoles();
      if (!mounted) return;
      setState(() => _roles = roles);
      await _loadPage(0);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudieron cargar los usuarios.');
    }
  }

  Future<void> _loadPage(int page) async {
    final revision = ++_requestRevision;
    setState(() {
      _page = page;
      _profiles = null;
      _error = null;
    });
    try {
      final result = await widget.repository.listProfiles(
        page: page,
        name: _search,
        roleId: _roleId,
      );
      if (!mounted || revision != _requestRevision) return;
      setState(() {
        _profiles = result.profiles;
        _hasNextPage = result.hasNextPage;
      });
    } catch (_) {
      if (!mounted || revision != _requestRevision) return;
      setState(() => _error = 'No se pudieron cargar los usuarios.');
    }
  }

  void _onSearchChanged(String value) {
    _search = value;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _loadPage(0),
    );
  }

  Future<void> _open(AdminUserProfile profile) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _UserDetailScreen(
          profile: profile,
          roles: _roles,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) await _loadPage(_page);
  }

  @override
  Widget build(BuildContext context) {
    final profiles = _profiles;
    final rolesById = {for (final role in _roles) role.id: role.label};
    return RefreshIndicator(
      onRefresh: () => _loadPage(_page),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Text('Usuarios', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          const Text(
            'Busca cuentas, edita su nombre o rol y administra su acceso.',
          ),
          const SizedBox(height: 20),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar por nombre',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            key: ValueKey(_roleId),
            initialValue: _roleId,
            decoration: const InputDecoration(labelText: 'Filtrar por rol'),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Todos los roles'),
              ),
              for (final role in _roles)
                DropdownMenuItem<int?>(value: role.id, child: Text(role.label)),
            ],
            onChanged: (value) {
              setState(() => _roleId = value);
              _loadPage(0);
            },
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Card(
              child: ListTile(
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: () => _loadPage(_page),
                  child: const Text('Reintentar'),
                ),
              ),
            )
          else if (profiles == null)
            const Center(child: CircularProgressIndicator())
          else if (profiles.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay usuarios que coincidan.'),
              ),
            )
          else
            for (final profile in profiles)
              Card(
                child: ListTile(
                  title: Text(profile.displayName),
                  subtitle: Text(
                    '${profile.email ?? 'Sin correo'}\n${rolesById[profile.roleId] ?? 'Rol desconocido'} · ${profile.isActive ? 'Activa' : 'Desactivada'}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _open(profile),
                ),
              ),
          if (profiles != null && _error == null) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Página ${_page + 1} · ${profiles.length} usuarios'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _page == 0 ? null : () => _loadPage(_page - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Página siguiente',
                      onPressed: _hasNextPage
                          ? () => _loadPage(_page + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _UserDetailScreen extends StatefulWidget {
  const _UserDetailScreen({
    required this.profile,
    required this.roles,
    required this.repository,
  });

  final AdminUserProfile profile;
  final List<AdminUserRole> roles;
  final AdminUsersRepository repository;

  @override
  State<_UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<_UserDetailScreen> {
  late AdminUserProfile _profile = widget.profile;
  bool _saving = false;

  Future<void> _changeName() async {
    var enteredName = _profile.name ?? '';
    final nextName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AppDialog(
          icon: Icons.person_outline_rounded,
          title: const Text('Editar nombre'),
          content: TextFormField(
            initialValue: enteredName,
            autofocus: true,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre completo'),
            onChanged: (value) => updateDialog(() => enteredName = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed:
                  enteredName.trim().length < 2 ||
                      enteredName.trim() == (_profile.name ?? '').trim()
                  ? null
                  : () => Navigator.pop(dialogContext, enteredName.trim()),
              child: const Text('Guardar nombre'),
            ),
          ],
        ),
      ),
    );
    if (nextName == null || !mounted) return;
    await _save(
      () => widget.repository.changeName(_profile.id, nextName),
      () => _profile = _profile.withName(nextName),
      'Nombre actualizado.',
    );
  }

  Future<void> _toggleActive() async {
    final activate = !_profile.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        icon: activate
            ? Icons.person_add_alt_1_outlined
            : Icons.person_off_outlined,
        title: Text(activate ? 'Reactivar cuenta' : 'Desactivar cuenta'),
        content: Text(
          activate ? 'La cuenta podrá volver a iniciar sesión.' : 'La cuenta perderá acceso al vencer su sesión. Su historial se conservará. Reasigna sus revisiones antes de continuar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(activate ? 'Reactivar' : 'Desactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(
      () => widget.repository.setActive(_profile.id, activate),
      () => _profile = _profile.withActive(activate),
      activate ? 'Cuenta reactivada.' : 'Cuenta desactivada.',
    );
  }

  Future<void> _save(
    Future<void> Function() operation,
    VoidCallback update,
    String success,
  ) async {
    setState(() => _saving = true);
    try {
      await operation();
      if (!mounted) return;
      setState(update);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (!mounted) return;
      final message = error is StateError
          ? error.message.toString()
          : 'No se pudo guardar el cambio.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeRole() async {
    var selected = _profile.roleId;
    final nextRole = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AppDialog(
          icon: Icons.admin_panel_settings_outlined,
          title: const Text('Cambiar rol'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cuenta: ${_profile.displayName}'),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Nuevo rol'),
                items: [
                  for (final role in widget.roles)
                    DropdownMenuItem(value: role.id, child: Text(role.label)),
                ],
                onChanged: (value) {
                  if (value != null) updateDialog(() => selected = value);
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'El nuevo rol reemplazará el anterior. Si esta cuenta tiene revisiones asignadas, reasígnalas antes de quitarle acceso de revisión.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: selected == _profile.roleId
                  ? null
                  : () => Navigator.pop(dialogContext, selected),
              child: const Text('Confirmar cambio'),
            ),
          ],
        ),
      ),
    );
    if (nextRole == null || !mounted) return;
    await _save(
      () => widget.repository.changeRole(_profile.id, nextRole),
      () => _profile = _profile.withRole(nextRole),
      'Rol actualizado.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.roles
        .where((item) => item.id == _profile.roleId)
        .firstOrNull;
    final isCurrentUser = _profile.id == widget.repository.currentUserId;
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de usuario')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _profile.displayName,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Correo'),
                  SelectableText(_profile.email ?? 'Sin correo'),
                  const SizedBox(height: 18),
                  const Text('Estado'),
                  Text(
                    _profile.isActive ? 'Activa' : 'Desactivada',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 18),
                  const Text('Rol actual'),
                  Text(
                    role?.label ?? 'Rol desconocido',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 18),
                  if (isCurrentUser)
                    const Text(
                      'Tu propia cuenta se administra desde otra cuenta administradora.',
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: _saving ? null : _changeName,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar nombre'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _changeRole,
                      icon: const Icon(Icons.manage_accounts_outlined),
                      label: const Text('Cambiar rol'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _toggleActive,
                      icon: Icon(
                        _profile.isActive
                            ? Icons.person_off_outlined
                            : Icons.person_add_alt_1_outlined,
                      ),
                      label: Text(
                        _profile.isActive
                            ? 'Desactivar cuenta'
                            : 'Reactivar cuenta',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
