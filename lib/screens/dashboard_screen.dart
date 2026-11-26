import 'package:flutter/material.dart';
import 'package:turistar_admin/data/organizer_review_repository.dart';
import 'package:turistar_admin/data/requests_overview_repository.dart';
import 'package:turistar_admin/screens/organizer_review_screen.dart';
import 'package:turistar_admin/screens/settings_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/admin_auth_repository.dart';
import 'package:turistar_admin/data/account_profile_repository.dart';
import 'package:turistar_admin/data/admin_users_repository.dart';
import 'package:turistar_admin/data/attribute_admin_repository.dart';
import 'package:turistar_admin/data/catalog_repository.dart';
import 'package:turistar_admin/data/dashboard_repository.dart';
import 'package:turistar_admin/data/excursion_moderation_repository.dart';
import 'package:turistar_admin/data/places_repository.dart';
import 'package:turistar_admin/data/review_proposals_repository.dart';
import 'package:turistar_admin/screens/admin_users_screen.dart';
import 'package:turistar_admin/screens/attributes_screen.dart';
import 'package:turistar_admin/screens/account_profile_screen.dart';
import 'package:turistar_admin/screens/catalog_screen.dart';
import 'package:turistar_admin/screens/excursion_moderation_screen.dart';
import 'package:turistar_admin/screens/places_screen.dart';
import 'package:turistar_admin/screens/review_requests_screen.dart';
import 'package:turistar_admin/screens/requests_overview_screen.dart';

enum _RequestsArea { places, excursions }

/// Shared dashboard with live home, requests and administrator users.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.role,
    required this.client,
    required this.onSignOut,
    this.dashboardRepository,
    this.placesRepository,
    this.catalogRepository,
    this.profileRepository,
  });

  final AdminRole role;
  final SupabaseClient client;
  final Future<void> Function() onSignOut;
  final DashboardDataRepository? dashboardRepository;
  final PlacesRepository? placesRepository;
  final CatalogRepository? catalogRepository;
  final AccountProfileRepository? profileRepository;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final ReviewProposalsRepository _reviewRepository;
  late final RequestsOverviewRepository _requestsOverviewRepository;
  late final OrganizerReviewRepository _organizerReviewRepository;
  late final AdminUsersRepository _usersRepository;
  late final DashboardDataRepository _dashboardRepository;
  late final PlacesRepository _placesRepository;
  late final CatalogRepository _catalogRepository;
  late final AccountProfileRepository _profileRepository;
  DashboardSnapshot? _snapshot;
  String? _dashboardError;
  int _dashboardRevision = 0;
  int tab = 0;
  String? section;
  String? _requestStatus;
  _RequestsArea? _requestsArea;
  bool get admin => widget.role == AdminRole.admin;

  void _showCurrentAccount() {
    final user = widget.client.auth.currentUser;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountProfileScreen(
          userId: user?.id,
          authEmail: user?.email,
          repository: _profileRepository,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _reviewRepository = ReviewProposalsRepository(widget.client);
    _requestsOverviewRepository = RequestsOverviewRepository(widget.client);
    _organizerReviewRepository = OrganizerReviewRepository(widget.client);
    _usersRepository = SupabaseAdminUsersRepository(widget.client);
    _dashboardRepository =
        widget.dashboardRepository ??
        SupabaseDashboardRepository(widget.client);
    _placesRepository =
        widget.placesRepository ?? SupabasePlacesRepository(widget.client);
    _catalogRepository =
        widget.catalogRepository ?? SupabaseCatalogRepository(widget.client);
    _profileRepository =
        widget.profileRepository ??
        SupabaseAccountProfileRepository(widget.client);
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
      _requestsArea = index == 1 && nextSection != null
          ? _RequestsArea.places
          : null;
    });
  }

  void _openRequests(_RequestsArea area) {
    setState(() {
      tab = 1;
      section = null;
      _requestStatus = null;
      _requestsArea = area;
    });
  }

  @override
  Widget build(BuildContext context) {
    final insideRequests = tab == 1 && _requestsArea != null;
    final title = tab == 3
        ? section ?? 'Más'
        : tab == 1
        ? switch (_requestsArea) {
            _RequestsArea.places => 'Lugares turísticos',
            _RequestsArea.excursions => 'Excursiones',
            null => 'Solicitudes',
          }
        : tab == 0
        ? 'Inicio'
        : 'Lugares';
    return PopScope(
      canPop: !insideRequests,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && insideRequests) open(1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: insideRequests
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Volver a Solicitudes',
                  onPressed: () => open(1),
                )
              : tab == 3 && section != null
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
        body: _page(),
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
      ),
    );
  }

  Widget _page() {
    if (tab == 0) return _home();
    if (tab == 1) {
      return switch (_requestsArea) {
        _RequestsArea.places => ReviewRequestsScreen(
          key: ValueKey(_requestStatus),
          repository: _reviewRepository,
          role: widget.role,
          initialStatus: _requestStatus,
        ),
        _RequestsArea.excursions => OrganizerReviewScreen(
          repository: _organizerReviewRepository,
          role: widget.role,
        ),
        null => RequestsOverviewScreen(
          repository: _requestsOverviewRepository,
          openPlaces: () => _openRequests(_RequestsArea.places),
          openExcursions: () => _openRequests(_RequestsArea.excursions),
        ),
      };
    }
    if (tab == 2) {
      return PlacesScreen(repository: _placesRepository, role: widget.role);
    }
    if (section == 'Usuarios' && admin) {
      return AdminUsersScreen(repository: _usersRepository);
    }
    if (section == 'Catálogo') {
      return CatalogScreen(repository: _catalogRepository, role: widget.role);
    }
    if (section == 'Excursiones publicadas') {
      return ExcursionModerationScreen(
        repository: SupabaseExcursionModerationRepository(widget.client),
        canUnpublish: admin,
      );
    }
    if (section == 'Propiedades' && admin) {
      return AttributesScreen(
        repository: SupabaseAttributeAdminRepository(widget.client),
        catalog: _catalogRepository,
        role: widget.role,
      );
    }
    if (section == 'Configuración') {
      return SettingsScreen(client: widget.client, showAudit: admin);
    }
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
              if (admin)
                _menu(
                  'Propiedades',
                  Icons.tune_rounded,
                  () => open(3, 'Propiedades'),
                ),
              _menu(
                'Mi perfil',
                Icons.person_outline_rounded,
                _showCurrentAccount,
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

  Widget _more() => _body([
    _intro('Más secciones', 'Consulta y configuración administrativa.'),
    _card(
      Column(
        children: [
          _menu(
            'Organizadores',
            Icons.hiking_rounded,
            () => _openRequests(_RequestsArea.excursions),
          ),
          const Divider(),
          if (admin) ...[
            _menu('Usuarios', Icons.people_outline, () => open(3, 'Usuarios')),
            const Divider(),
          ],
          _menu('Catálogo', Icons.category_outlined, () => open(3, 'Catálogo')),
          const Divider(),
          if (admin) ...[
            _menu(
              'Propiedades',
              Icons.tune_rounded,
              () => open(3, 'Propiedades'),
            ),
            const Divider(),
          ],
          _menu(
            'Configuración',
            Icons.settings_outlined,
            () => open(3, 'Configuración'),
          ),
          const Divider(),
          _menu(
            'Excursiones publicadas',
            Icons.directions_bus_outlined,
            () => open(3, 'Excursiones publicadas'),
          ),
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
}
