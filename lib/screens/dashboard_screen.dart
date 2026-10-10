import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/admin_users_repository.dart';
import 'package:turistar_admin/data/dashboard_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';
import 'package:turistar_admin/screens/admin_users_screen.dart';
import 'package:turistar_admin/screens/review_requests_screen.dart';

/// Shared dashboard with live home, requests and administrator users.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.role,
    required this.client,
    required this.onSignOut,
    this.dashboardRepository,
  });

  final AdminRole role;
  final SupabaseClient client;
  final Future<void> Function() onSignOut;
  final DashboardDataRepository? dashboardRepository;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final ReviewProposalsRepository _reviewRepository;
  late final AdminUsersRepository _usersRepository;
  late final DashboardDataRepository _dashboardRepository;
  DashboardSnapshot? _snapshot;
  String? _dashboardError;
  int _dashboardRevision = 0;
  int tab = 0;
  String? section;
  String? _requestStatus;
  String catalogSection = 'Categorías';
  bool get admin => widget.role == AdminRole.admin;

  void _showCurrentAccount() {
    final email =
        widget.client.auth.currentUser?.email ?? 'Correo no disponible';
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cuenta actual'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Correo'),
            SelectableText(email),
            const SizedBox(height: 14),
            const Text('Rol'),
            Text(admin ? 'Administrador' : 'Revisor de lugares'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _reviewRepository = ReviewProposalsRepository(widget.client);
    _usersRepository = SupabaseAdminUsersRepository(widget.client);
    _dashboardRepository =
        widget.dashboardRepository ??
        SupabaseDashboardRepository(widget.client);
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    final revision = ++_dashboardRevision;
    setState(() => _dashboardError = null);
    try {
      final result = await _dashboardRepository.load();
      if (!mounted || revision != _dashboardRevision) return;
      setState(() => _snapshot = result);
    } catch (_) {
      if (!mounted || revision != _dashboardRevision) return;
      setState(() => _dashboardError = 'No se pudo cargar el resumen.');
    }
  }

  void open(int index, [String? nextSection]) {
    if (!admin && nextSection == 'Usuarios') return;
    if (index == 0 && tab != 0) _loadDashboard();
    setState(() {
      tab = index;
      section = index == 3 ? nextSection : null;
      _requestStatus = index == 1 ? nextSection : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = tab == 3
        ? section ?? 'Más'
        : ['Inicio', 'Solicitudes', 'Lugares'][tab];
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: tab == 3 && section != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver a Más',
                onPressed: () => open(3),
              )
            : null,
        actions: [
          IconButton(
            tooltip: 'Ver cuenta actual',
            onPressed: _showCurrentAccount,
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (tab != 0 && tab != 1)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF1D8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Text(
                section == 'Usuarios' && admin
                    ? 'USUARIOS · Perfiles y roles reales'
                    : 'PROTOTIPO · Datos y acciones de ejemplo',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Expanded(child: _page()),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => open(index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            label: 'Solicitudes',
          ),
          NavigationDestination(
            icon: Icon(Icons.place_outlined),
            label: 'Lugares',
          ),
          NavigationDestination(
            icon: Icon(Icons.more_horiz_rounded),
            label: 'Más',
          ),
        ],
      ),
    );
  }

  Widget _page() {
    if (tab == 0) return _home();
    if (tab == 1) {
      return ReviewRequestsScreen(
        key: ValueKey(_requestStatus),
        repository: _reviewRepository,
        role: widget.role,
        initialStatus: _requestStatus,
      );
    }
    if (tab == 2) return _places();
    if (section == 'Usuarios' && admin) {
      return AdminUsersScreen(repository: _usersRepository);
    }
    if (section == 'Catálogo') return _catalog();
    if (section == 'Configuración') return _settings();
    return _more();
  }

  Widget _home() {
    final snapshot = _snapshot;
    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: _body([
        _intro(
          'Panel de control',
          'Estado de propuestas y lugares turísticos.',
        ),
        if (_dashboardError != null)
          _card(
            Row(
              children: [
                Expanded(child: Text(_dashboardError!)),
                TextButton(
                  onPressed: _loadDashboard,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        if (snapshot == null && _dashboardError == null)
          const Center(child: CircularProgressIndicator()),
        if (snapshot != null) ...[
          Row(
            children: [
              Expanded(
                child: _summaryCard(
                  onTap: () => open(1, 'pendiente_revision'),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pendientes'),
                      Text(
                        '${snapshot.pending}',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _summaryCard(
                  onTap: () => open(1, 'en_revision'),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('En revisión'),
                      Text(
                        '${snapshot.inReview}',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _summaryCard(
            onTap: () => open(1, 'cambios_solicitados'),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(child: Text('Esperando correcciones')),
                Text(
                  '${snapshot.awaitingChanges}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _card(
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Lugares publicados'),
                Text(
                  '${snapshot.publishedPlaces}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 23),
          _heading('Solicitudes recientes'),
          _card(
            Column(
              children: [
                if (snapshot.recent.isEmpty)
                  const Text('Todavía no hay solicitudes de lugares.'),
                for (
                  var index = 0;
                  index < snapshot.recent.length;
                  index++
                ) ...[
                  if (index > 0) const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(snapshot.recent[index].name),
                    subtitle: Text(_statusLabel(snapshot.recent[index].status)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => open(1, snapshot.recent[index].status),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 23),
        _heading('Accesos rápidos'),
        _card(
          Column(
            children: [
              _menu('Solicitudes', Icons.fact_check_outlined, () => open(1)),
              _menu('Lugares', Icons.place_outlined, () => open(2)),
              if (admin)
                _menu(
                  'Usuarios',
                  Icons.people_outline,
                  () => open(3, 'Usuarios'),
                ),
              _menu(
                'Catálogo',
                Icons.category_outlined,
                () => open(3, 'Catálogo'),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  String _statusLabel(String status) => switch (status) {
    'pendiente_revision' => 'Pendiente',
    'en_revision' => 'En revisión',
    'cambios_solicitados' => 'Cambios solicitados',
    'rechazada' => 'Rechazada',
    'aprobada_publicada' => 'Aprobada y publicada',
    _ => 'Estado desconocido',
  };

  static const places = [
    ('Lugar de ejemplo', 'Naturaleza', 'Publicado'),
    ('Museo Nacional', 'Cultura e historia', 'Publicado'),
    ('Jardín del Lago', 'Parques y atracciones', 'Despublicado'),
  ];

  Widget _places() => _body([
    _intro('Lugares', 'Consulta lugares publicados y despublicados.'),
    ...places.map(
      (p) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: ListTile(
            title: Text(
              p.$1,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${p.$2} · ${p.$3}'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _detail('Lugar', p.$1, [
              _pair('Categoría', p.$2),
              _pair('Estado', p.$3),
              _pair('Departamento', 'Guatemala'),
              _placeholder(Icons.location_pin, 'Mapa ilustrativo'),
              const SizedBox(height: 16),
              _heading('Publicación'),
              const Text('El historial se conservaría al cambiar el estado.'),
              const SizedBox(height: 12),
              if (admin)
                OutlinedButton(
                  onPressed: () => _action(
                    p.$3 == 'Publicado' ? 'Despublicar' : 'Volver a publicar',
                    reason: true,
                  ),
                  child: Text(
                    p.$3 == 'Publicado' ? 'Despublicar' : 'Volver a publicar',
                  ),
                )
              else
                const Text('Solo el administrador cambia la publicación.'),
            ]),
          ),
        ),
      ),
    ),
  ]);

  Widget _more() => _body([
    _intro('Más secciones', 'Consulta y configuración administrativa.'),
    _card(
      Column(
        children: [
          if (admin) ...[
            _menu('Usuarios', Icons.people_outline, () => open(3, 'Usuarios')),
            const Divider(),
          ],
          _menu('Catálogo', Icons.category_outlined, () => open(3, 'Catálogo')),
          const Divider(),
          _menu(
            'Configuración',
            Icons.settings_outlined,
            () => open(3, 'Configuración'),
          ),
        ],
      ),
    ),
  ]);

  static const catalog = <String, List<String>>{
    'Categorías': [
      'Naturaleza',
      'Cultura e historia',
      'Parques y atracciones',
      'Entretenimiento',
    ],
    'Tipos': ['Parque', 'Reserva natural', 'Zoológico', 'Museo'],
    'Propiedades': [
      'Horario habitual',
      'Precio de entrada',
      'Indicaciones para llegar',
      'Estacionamiento',
    ],
    'Alias': ['Costo de entrada', 'Cómo llegar'],
  };

  Widget _catalog() => _body([
    _intro(
      'Catálogo',
      'Categorías, tipos, propiedades y alias. Las etiquetas visibles pueden cambiar sin cambiar los códigos.',
    ),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: catalog.keys
            .map(
              (s) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s),
                  selected: catalogSection == s,
                  onSelected: (_) => setState(() => catalogSection = s),
                ),
              ),
            )
            .toList(),
      ),
    ),
    const SizedBox(height: 14),
    ...catalog[catalogSection]!.map(
      (label) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: ListTile(
            title: Text(label),
            subtitle: const Text('Activo · dato de ejemplo'),
            trailing: admin ? const Icon(Icons.edit_outlined) : null,
            onTap: admin ? () => _action('Editar etiqueta: $label') : null,
          ),
        ),
      ),
    ),
    if (admin)
      OutlinedButton.icon(
        onPressed: () => _action('Agregar elemento'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Agregar elemento'),
      )
    else
      _card(
        const Text(
          'Vista de consulta. Solo el administrador modifica el catálogo.',
        ),
      ),
  ]);

  Widget _settings() => _body([
    _intro('Configuración', 'Cobertura y reglas mínimas de la gestión.'),
    _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('Cobertura geográfica'),
          _pair('Departamento', 'Guatemala · 010'),
          _pair('Estado', 'Habilitado'),
          const Text(
            'Otros departamentos requieren límites geográficos verificados.',
          ),
          if (admin) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _action('Cambiar cobertura'),
              child: const Text('Cambiar cobertura'),
            ),
          ],
        ],
      ),
    ),
    const SizedBox(height: 14),
    _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('Clasificación'),
          _pair('Tipos por lugar', 'Máximo inicial: 3'),
          const Text('Cambiar esta regla requeriría validación del servidor.'),
        ],
      ),
    ),
    const SizedBox(height: 14),
    _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('Registro de cambios'),
          const Text('Cambio de etiqueta · ejemplo'),
          const Divider(),
          const Text('Asignación de rol · ejemplo'),
        ],
      ),
    ),
  ]);

  Widget _body(List<Widget> children) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
    children: children,
  );

  Widget _intro(String title, String description) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(description),
      ],
    ),
  );

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _card(Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  Widget _summaryCard(Widget child, {required VoidCallback onTap}) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );

  Widget _menu(String title, IconData icon, VoidCallback action) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: action,
  );

  Widget _pair(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        SizedBox(
          width: 115,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  Widget _placeholder(IconData icon, String label) => Container(
    width: double.infinity,
    height: 115,
    decoration: BoxDecoration(
      color: const Color(0xFFE4F1EA),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: const Color(0xFF16764E)),
        const SizedBox(height: 5),
        Text(label),
      ],
    ),
  );

  Future<void> _detail(String type, String title, List<Widget> content) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (detailContext) => Scaffold(
          appBar: AppBar(title: Text('Detalle de $type')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'PROTOTIPO · Datos de ejemplo',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: Theme.of(detailContext).textTheme.headlineSmall,
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _action(String title, {bool reason = false}) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Acción simulada. No se guardará ningún cambio.'),
            if (reason) ...[
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivo obligatorio',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (reason && controller.text.trim().isEmpty) return;
              Navigator.pop(dialogContext);
            },
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
    controller.dispose();
  }
}
