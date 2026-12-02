import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/theme/tenant_theme_loader.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/route_builder_sheet.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';

class AgencyDashboardScreen extends StatefulWidget {
  final Color? themeColor;

  const AgencyDashboardScreen({super.key, this.themeColor});

  @override
  State<AgencyDashboardScreen> createState() => _AgencyDashboardScreenState();
}

class _AgencyDashboardScreenState extends State<AgencyDashboardScreen> {
  int _activeTabIndex = 0;
  bool _isSidebarCollapsed = false;

  List<Bus> _buses = [];
  List<Trip> _trips = [];
  List<BusRoute> _routes = [];
  List<UserStaff> _staff = [];
  Tenant? _agencyTenant;
  bool _loading = true;

  // Profile fields controllers
  final _profileNameCtrl = TextEditingController();
  final _profileOwnerCtrl = TextEditingController();
  final _profileEmailCtrl = TextEditingController();
  final _profilePhoneCtrl = TextEditingController();
  final _profileLicenseCtrl = TextEditingController();
  String _profileColorHex = '#3F51B5';
  bool _profileInitialized = false;

  String get _tenantId {
    try {
      final fromAuth = context.read<AuthBloc>().state.tenantId;
      if (fromAuth != null && fromAuth.isNotEmpty) return fromAuth;
    } catch (_) {}
    return SeedDataService.defaultTenantId;
  }

  Color get _primaryColor {
    try {
      return context.watch<ThemeBloc>().state.themeColor;
    } catch (_) {}
    return widget.themeColor ?? Colors.indigo;
  }

  final List<Map<String, dynamic>> _navItems = [
    {'title': 'Overview/Stats', 'icon': Icons.analytics_outlined},
    {'title': 'Buses', 'icon': Icons.directions_bus_outlined},
    {'title': 'Routes', 'icon': Icons.alt_route_outlined},
    {'title': 'Trips', 'icon': Icons.route_outlined},
    {'title': 'Book Ticket / Generate QR', 'icon': Icons.qr_code_outlined},
    {'title': 'Drivers', 'icon': Icons.people_outline},
    {'title': 'Agency Profile', 'icon': Icons.settings_outlined},
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _profileNameCtrl.dispose();
    _profileOwnerCtrl.dispose();
    _profileEmailCtrl.dispose();
    _profilePhoneCtrl.dispose();
    _profileLicenseCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final fs = FirestoreService.instance;
    final results = await Future.wait([
      fs.getBuses(_tenantId),
      fs.getTrips(_tenantId),
      fs.getStaff(_tenantId),
      fs.getTenant(_tenantId),
      fs.getRoutes(_tenantId),
    ]);
    if (mounted) {
      final tenant = results[3] as Tenant?;
      setState(() {
        _buses = results[0] as List<Bus>;
        _trips = results[1] as List<Trip>;
        _staff = results[2] as List<UserStaff>;
        _agencyTenant = tenant;
        _routes = results[4] as List<BusRoute>;
        _loading = false;
      });

      if (tenant != null) {
        try {
          final color = TenantThemeLoader.hexToColor(tenant.themeColorHex);
          context.read<ThemeBloc>().add(ThemeLoadTenant(
            color: color,
            tenantName: tenant.name,
          ));
        } catch (_) {}
      }
    }
  }

  void _initProfileFields() {
    if (_agencyTenant == null || _profileInitialized) return;
    _profileNameCtrl.text = _agencyTenant!.name;
    _profileOwnerCtrl.text = _agencyTenant!.ownerName ?? '';
    _profileEmailCtrl.text = _agencyTenant!.email ?? '';
    _profilePhoneCtrl.text = _agencyTenant!.phone ?? '';
    _profileLicenseCtrl.text = _agencyTenant!.businessLicenseNo ?? '';
    _profileColorHex = _agencyTenant!.themeColorHex;
    _profileInitialized = true;
  }

  String _staffName(String uid) =>
      _staff.where((s) => s.uid == uid).map((s) => s.name).firstOrNull ?? uid;

  String _busNumber(String busId) =>
      _buses.where((b) => b.id == busId).map((b) => b.busNumber).firstOrNull ?? busId;

  String _routeName(String routeId) =>
      _routes.where((r) => r.id == routeId).map((r) => r.name).firstOrNull ?? routeId;

  void _logout() {
    try {
      context.read<AuthBloc>().add(AuthLogoutRequested());
      context.read<ThemeBloc>().add(ThemeReset());
    } catch (_) {}
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobileOrTablet = MediaQuery.of(context).size.width < 900;

    return Scaffold(
      appBar: isMobileOrTablet
          ? AppBar(
              title: Text(
                '${_navItems[_activeTabIndex]['title']}',
                overflow: TextOverflow.ellipsis,
              ),
              backgroundColor: _primaryColor,
              foregroundColor: Colors.white,
              elevation: 1,
              actions: [
                IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData, tooltip: 'Refresh'),
                IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'Logout'),
              ],
            )
          : null,
      drawer: isMobileOrTablet ? _buildDrawer() : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                if (!isMobileOrTablet) _buildSidebar(),
                Expanded(
                  child: Container(
                    color: const Color(0xFFF4F6FB),
                    padding: EdgeInsets.all(isMobileOrTablet ? 14.0 : 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isMobileOrTablet) ...[
                          _buildDesktopHeader(),
                          const SizedBox(height: 24),
                        ],
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            child: _buildActiveTabContent(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDesktopHeader() {
    String userName = 'Agency User';
    try {
      final name = context.watch<AuthBloc>().state.userName;
      if (name != null) userName = name;
    } catch (_) {}
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: AppDesign.cardDecoration(radius: 18, shadowColor: _primaryColor),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _navItems[_activeTabIndex]['title'] as String,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppDesign.ink,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Welcome back! Here is a summary of your agency metrics.',
                  style: TextStyle(fontSize: 13, color: AppDesign.inkMuted),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDesign.statusBadge(
                label: userName,
                color: _primaryColor,
                icon: Icons.verified_user_outlined,
              ),
              const SizedBox(width: 8),
              IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData, tooltip: 'Refresh'),
              IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'Logout'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    return Material(
      color: AppDesign.sidebarDark,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: _isSidebarCollapsed ? 80 : 254,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: AppDesign.heroGradient(_primaryColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.directions_bus, color: Colors.white, size: 22),
                  ),
                  if (!_isSidebarCollapsed) ...[
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'AgencyPortal',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                itemCount: _navItems.length,
                itemBuilder: (context, index) {
                  final item = _navItems[index];
                  final isSelected = _activeTabIndex == index;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      selected: isSelected,
                      selectedTileColor: _primaryColor,
                      selectedColor: Colors.white,
                      iconColor: Colors.white60,
                      textColor: Colors.white70,
                      leading: Icon(item['icon'] as IconData, size: 19),
                      title: _isSidebarCollapsed
                          ? null
                          : Text(
                              item['title'] as String,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                      onTap: () => setState(() => _activeTabIndex = index),
                    ),
                  );
                },
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            ListTile(
              iconColor: Colors.white60,
              textColor: Colors.white70,
              leading: Icon(_isSidebarCollapsed ? Icons.keyboard_double_arrow_right : Icons.keyboard_double_arrow_left),
              title: _isSidebarCollapsed
                  ? null
                  : const Text('Collapse Sidebar', style: TextStyle(fontSize: 13)),
              onTap: () => setState(() => _isSidebarCollapsed = !_isSidebarCollapsed),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_primaryColor, _primaryColor.withOpacity(0.82)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.directions_bus_rounded, color: Colors.white, size: 36),
                const SizedBox(height: 10),
                Text(
                  _agencyTenant?.name ?? 'AgencyPortal',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Booking & Fleet Management',
                  style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              itemCount: _navItems.length,
              itemBuilder: (context, index) {
                final item = _navItems[index];
                return ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  selected: _activeTabIndex == index,
                  selectedTileColor: _primaryColor.withOpacity(0.1),
                  selectedColor: _primaryColor,
                  leading: Icon(item['icon'] as IconData),
                  title: Text(item['title'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    setState(() => _activeTabIndex = index);
                    Navigator.of(context).pop();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_activeTabIndex) {
      case 0:
        return _buildOverviewTab();
      case 1:
        return _buildBusesTab();
      case 2:
        return _buildRoutesTab();
      case 3:
        return _buildTripsTab();
      case 4:
        return _buildBookTicketTab();
      case 5:
        return _buildDriversTab();
      case 6:
        return _buildProfileTab();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildOverviewTab() {
    final liveTrips = _trips.where((t) => t.status == TripStatus.live).length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 560;
        return SingleChildScrollView(
          child: Column(
            children: [
              if (isNarrow) ...[
                _buildKPICard('Active Fleet', '${_buses.length} Buses', Icons.directions_bus, Colors.green),
                const SizedBox(height: 12),
                _buildKPICard('Live Trips Now', '$liveTrips Trips Live', Icons.cell_tower, Colors.blue),
              ] else
                Row(
                  children: [
                    Expanded(child: _buildKPICard('Active Fleet', '${_buses.length} Buses', Icons.directions_bus, Colors.green)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildKPICard('Live Trips Now', '$liveTrips Trips Live', Icons.cell_tower, Colors.blue)),
                  ],
                ),
              const SizedBox(height: 20),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: EdgeInsets.all(isNarrow ? 16 : 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Weekly Booking Revenue', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 24),
                      SizedBox(height: isNarrow ? 230 : 300, child: _buildRevenueChart()),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKPICard(String title, String value, IconData icon, Color color) {
    return Container(
      decoration: AppDesign.cardDecoration(radius: 20, shadowColor: color),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          AppDesign.iconBadge(icon: icon, color: color, size: 50, iconSize: 24, radius: 15),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: AppDesign.inkMuted, fontSize: 12.5, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppDesign.ink, letterSpacing: -0.4),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRevenueChart() {
    return LineChart(
      LineChartData(
        gridData: FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, _) => Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][v.toInt() % 7]),
            ),
          ),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: const [
              FlSpot(0, 300), FlSpot(1, 450), FlSpot(2, 400),
              FlSpot(3, 650), FlSpot(4, 800), FlSpot(5, 750), FlSpot(6, 950),
            ],
            isCurved: true,
            color: _primaryColor,
            barWidth: 4,
            belowBarData: BarAreaData(show: true, color: _primaryColor.withOpacity(0.12)),
          ),
        ],
      ),
    );
  }

  Widget _buildBusesTab() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text('Bus Fleet Management', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.white),
                  icon: const Icon(Icons.add),
                  label: const Text('Add New Bus'),
                  onPressed: _showAddBusDialog,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _buses.isEmpty
                  ? Center(child: Text('No buses added yet', style: TextStyle(color: Colors.grey.shade500)))
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Bus ID')),
                            DataColumn(label: Text('Number Plate')),
                            DataColumn(label: Text('Capacity')),
                            DataColumn(label: Text('Layout')),
                          ],
                          rows: _buses.map((bus) {
                            return DataRow(cells: [
                              DataCell(Text(bus.id)),
                              DataCell(Text(bus.busNumber)),
                              DataCell(Text('${bus.totalSeats} seats')),
                              DataCell(Text(bus.layoutType == BusLayoutType.sleeper ? 'Sleeper (2x1)' : 'Seater (2x2)')),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutesTab() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text(
                  'Bus Routes & Auto-Detected Stops',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_road),
                  label: const Text('Create Route with Map'),
                  onPressed: () => _openRouteBuilder(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Define routes for your buses (e.g. Surat → Dhari). Stops, highway path & stop-by-stop travel timings auto-detect from OpenStreetMap.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _routes.isEmpty
                  ? Center(
                      child: Text(
                        'No routes defined yet. Tap "Create Route with Map" to add one.',
                        style: TextStyle(color: Colors.grey.shade500),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _routes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, idx) {
                        final route = _routes[idx];
                        final isSeed = route.id == 'RT001' ||
                            route.id == 'SURAT_RIRAMPUR';
                        final boardingCount =
                            route.stops.where((s) => s.isBoardingPoint).length;
                        final dropCount =
                            route.stops.where((s) => s.isDropPoint).length;
                        final dist = route.totalDistanceKm;
                        final dur = route.estimatedDurationMinutes ??
                            (route.stops.isNotEmpty
                                ? route.stops.last.estimatedMinutesFromOrigin
                                : null);

                        return Container(
                          padding: const EdgeInsets.all(18),
                          decoration: AppDesign.cardDecoration(radius: 18, shadowColor: _primaryColor),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  AppDesign.iconBadge(
                                    icon: Icons.alt_route_rounded,
                                    color: _primaryColor,
                                    size: 46,
                                    iconSize: 22,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          route.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                            color: AppDesign.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            AppDesign.statusBadge(
                                              label: '${route.origin} → ${route.destination}',
                                              color: _primaryColor,
                                            ),
                                            AppDesign.statusBadge(
                                              label: '${route.stops.length} stops ($boardingCount↑ $dropCount↓)',
                                              color: Colors.teal.shade700,
                                            ),
                                            if (dist != null)
                                              AppDesign.statusBadge(
                                                label: '${dist.toStringAsFixed(0)} km',
                                                color: Colors.indigo,
                                              ),
                                            if (dur != null)
                                              AppDesign.statusBadge(
                                                label: '~${RouteDiscoveryService.formatDuration(dur)}',
                                                color: Colors.deepOrange.shade700,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit Route & Map Stops',
                                    icon: Icon(Icons.edit_location_alt,
                                        color: _primaryColor),
                                    onPressed: () =>
                                        _openRouteBuilder(initialRoute: route),
                                  ),
                                  if (!isSeed)
                                    IconButton(
                                      tooltip: 'Delete Route',
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.redAccent),
                                      onPressed: () async {
                                        await FirestoreService.instance
                                            .deleteRoute(route.id);
                                        _loadData();
                                      },
                                    ),
                                ],
                              ),
                              if (route.stops.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final s in (route.stops.length > 8
                                        ? route.stops.take(7)
                                        : route.stops))
                                      _buildStopPreviewPill(s),
                                    if (route.stops.length > 8) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 9, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: _primaryColor.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                              color: _primaryColor
                                                  .withOpacity(0.3)),
                                        ),
                                        child: Text(
                                          '+${route.stops.length - 8} more stops',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _primaryColor,
                                          ),
                                        ),
                                      ),
                                      _buildStopPreviewPill(route.stops.last),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStopPreviewPill(RouteStop s) {
    final mins = s.estimatedMinutesFromOrigin;
    final bg = s.isBoardingPoint && !s.isDropPoint
        ? Colors.green.shade50
        : (!s.isBoardingPoint && s.isDropPoint
            ? Colors.red.shade50
            : Colors.orange.shade50);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Text(
        mins != null
            ? '${s.name} (+${RouteDiscoveryService.formatDuration(mins)})'
            : s.name,
        style: const TextStyle(fontSize: 11),
      ),
    );
  }

  Future<void> _openRouteBuilder({BusRoute? initialRoute}) async {
    final saved = await showDialog<BusRoute>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RouteBuilderSheet(
        tenantId: _tenantId,
        themeColor: _primaryColor,
        initialRoute: initialRoute,
      ),
    );
    if (saved != null) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Route "${saved.name}" saved!')),
        );
      }
    }
  }

  Widget _buildTripsTab() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text('Trip Schedules & Crew Assignment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.white),
                  icon: const Icon(Icons.add),
                  label: const Text('Schedule Trip'),
                  onPressed: _showScheduleTripDialog,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _trips.isEmpty
                  ? Center(child: Text('No trips scheduled yet', style: TextStyle(color: Colors.grey.shade500)))
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Trip ID')),
                            DataColumn(label: Text('Route')),
                            DataColumn(label: Text('Bus')),
                            DataColumn(label: Text('Driver')),
                            DataColumn(label: Text('Departure & Delay')),
                            DataColumn(label: Text('Status')),
                          ],
                          rows: _trips.map((trip) {
                            Color chipColor = switch (trip.status) {
                              TripStatus.live => Colors.green,
                              TripStatus.scheduled => Colors.blue,
                              TripStatus.completed => Colors.grey,
                            };
                            final effDep = trip.effectiveDepartureTime();
                            final delayMin = trip.effectiveDelayMinutes();
                            String fmtClock(DateTime dt) {
                              final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
                              final m = dt.minute.toString().padLeft(2, '0');
                              return '$h:$m ${dt.hour >= 12 ? "PM" : "AM"}';
                            }

                            return DataRow(cells: [
                              DataCell(Text(trip.id)),
                              DataCell(Text(_routeName(trip.routeId))),
                              DataCell(Text(_busNumber(trip.busId))),
                              DataCell(Text(_staffName(trip.driverId))),
                              DataCell(
                                PopupMenuButton<int>(
                                  tooltip: 'Update Delay / Departure Time',
                                  onSelected: (delay) async {
                                    try {
                                      await FirestoreService.instance
                                          .updateTripScheduleDelay(
                                        trip.id,
                                        delayMinutes: delay,
                                      );
                                      _loadData();
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Failed to set delay: $e')),
                                        );
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 0, child: Text('On Time (Reset Delay)')),
                                    PopupMenuItem(value: 15, child: Text('+15 mins Late')),
                                    PopupMenuItem(value: 30, child: Text('+30 mins Late')),
                                    PopupMenuItem(value: 45, child: Text('+45 mins Late')),
                                    PopupMenuItem(value: 60, child: Text('+60 mins Late')),
                                  ],
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        delayMin > 0
                                            ? '${fmtClock(trip.startDateTime)} → ${fmtClock(effDep)}'
                                            : fmtClock(trip.startDateTime),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600, fontSize: 12),
                                      ),
                                      Text(
                                        trip.departedAt != null
                                            ? (delayMin > 0 ? 'Departed +${delayMin}m late' : 'Departed on time')
                                            : (delayMin > 0 ? '+${delayMin}m Late (Tap to change)' : 'On Schedule (Tap to delay)'),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: delayMin > 0
                                              ? Colors.deepOrange
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              DataCell(
                                PopupMenuButton<TripStatus>(
                                  tooltip: 'Change Trip Status',
                                  onSelected: (newStatus) async {
                                    try {
                                      await FirestoreService.instance.updateTripStatus(
                                        trip.id,
                                        newStatus,
                                        departedAt: newStatus == TripStatus.live
                                            ? DateTime.now()
                                            : null,
                                        completedAt: newStatus == TripStatus.completed
                                            ? DateTime.now()
                                            : null,
                                      );
                                      _loadData();
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Failed to update status: $e')),
                                        );
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => TripStatus.values
                                      .map((s) => PopupMenuItem(
                                            value: s,
                                            child: Text('Set ${s.name.toUpperCase()}'),
                                          ))
                                      .toList(),
                                  child: Chip(
                                    label: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(trip.status.name.toUpperCase(), style: TextStyle(color: chipColor, fontSize: 10, fontWeight: FontWeight.bold)),
                                        const SizedBox(width: 2),
                                        Icon(Icons.arrow_drop_down, size: 14, color: chipColor),
                                      ],
                                    ),
                                    backgroundColor: chipColor.withOpacity(0.1),
                                    side: BorderSide.none,
                                  ),
                                ),
                              ),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriversTab() {
    final drivers = _staff.where((s) => s.role == UserRole.driver).toList();

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text('Agency Driver Management', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.white),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Add New Driver'),
                  onPressed: _showAddDriverDialog,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: drivers.isEmpty
                  ? Center(
                      child: Text('No drivers added yet for this agency', style: TextStyle(color: Colors.grey.shade500)),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Name')),
                            DataColumn(label: Text('Phone')),
                            DataColumn(label: Text('Email')),
                            DataColumn(label: Text('License Number')),
                            DataColumn(label: Text('Vehicle Details')),
                            DataColumn(label: Text('Actions')),
                          ],
                          rows: drivers.map((driver) {
                            return DataRow(cells: [
                              DataCell(Text(driver.name)),
                              DataCell(Text(driver.phone)),
                              DataCell(Text(driver.email ?? 'N/A')),
                              DataCell(Text(driver.licenseNumber ?? 'N/A')),
                              DataCell(Text(driver.vehicleDetails ?? 'N/A')),
                              DataCell(
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red),
                                  onPressed: () async {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Remove Driver?'),
                                        content: const Text('Are you sure you want to remove this driver?'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                            onPressed: () => Navigator.pop(ctx, true),
                                            child: const Text('Delete'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm == true) {
                                      await FirestoreService.instance.deleteStaff(driver.uid);
                                      _loadData();
                                    }
                                  },
                                ),
                              ),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    _initProfileFields();
    if (_agencyTenant == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Manage Agency Profile', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                  const SizedBox(height: 8),
                  const Text('Update your agency details and customize the dashboard branding theme.', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 24),

                  TextField(
                    controller: _profileNameCtrl,
                    decoration: const InputDecoration(labelText: 'Agency Name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _profileOwnerCtrl,
                    decoration: const InputDecoration(labelText: 'Owner Name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _profileEmailCtrl,
                    decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _profilePhoneCtrl,
                    decoration: const InputDecoration(labelText: 'Contact Phone Number', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _profileLicenseCtrl,
                    decoration: const InputDecoration(labelText: 'Business License Number', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 20),

                  // Color Selector
                  DropdownButtonFormField<String>(
                    value: _profileColorHex,
                    decoration: const InputDecoration(labelText: 'Branding Theme Color', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: '#3F51B5', child: Text('Indigo')),
                      DropdownMenuItem(value: '#009688', child: Text('Teal')),
                      DropdownMenuItem(value: '#E91E63', child: Text('Pink')),
                      DropdownMenuItem(value: '#FF5722', child: Text('Orange')),
                      DropdownMenuItem(value: '#4CAF50', child: Text('Green')),
                      DropdownMenuItem(value: '#2196F3', child: Text('Blue')),
                      DropdownMenuItem(value: '#9C27B0', child: Text('Purple')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _profileColorHex = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 32),

                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _primaryColor),
                      onPressed: () async {
                        final updated = _agencyTenant!.copyWith(
                          name: _profileNameCtrl.text.trim(),
                          ownerName: _profileOwnerCtrl.text.trim(),
                          email: _profileEmailCtrl.text.trim(),
                          phone: _profilePhoneCtrl.text.trim(),
                          businessLicenseNo: _profileLicenseCtrl.text.trim(),
                          themeColorHex: _profileColorHex,
                        );

                        await FirestoreService.instance.saveTenant(updated);

                        if (mounted) {
                          setState(() {
                            _agencyTenant = updated;
                          });

                          // Dynamically update the app theme color
                          final color = TenantThemeLoader.hexToColor(_profileColorHex);
                          context.read<ThemeBloc>().add(ThemeLoadTenant(
                            color: color,
                            tenantName: updated.name,
                          ));

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Profile and Theme Color saved successfully!')),
                          );
                        }
                      },
                      child: const Text('Save Profile & Theme Color', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showAddDriverDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final licenseCtrl = TextEditingController();
    final vehicleCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: '123456');
    var saving = false;
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add New Driver (નવો ડ્રાઇવર ઉમેરો)'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dialogError != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Driver Name *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile Number *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: licenseCtrl,
                    decoration: const InputDecoration(labelText: 'Driver License No. *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: vehicleCtrl,
                    decoration: const InputDecoration(labelText: 'Vehicle Details (e.g. GJ-05-AB-1234) *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordCtrl,
                    decoration: const InputDecoration(labelText: 'PIN/Password (6+ chars) *', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty ||
                          phoneCtrl.text.trim().isEmpty ||
                          licenseCtrl.text.trim().isEmpty ||
                          vehicleCtrl.text.trim().isEmpty) {
                        setDialogState(() => dialogError = 'Please fill all required (*) fields');
                        return;
                      }
                      if (passwordCtrl.text.trim().length < 6) {
                        setDialogState(() => dialogError = 'Password must be at least 6 characters');
                        return;
                      }

                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });

                      try {
                        final driverId = 'S${DateTime.now().millisecondsSinceEpoch % 100000}';
                        final driver = UserStaff(
                          uid: driverId,
                          name: nameCtrl.text.trim(),
                          phone: phoneCtrl.text.trim(),
                          role: UserRole.driver,
                          tenantId: _tenantId,
                          email: emailCtrl.text.trim(),
                          licenseNumber: licenseCtrl.text.trim(),
                          vehicleDetails: vehicleCtrl.text.trim(),
                          status: 'approved',
                        );

                        await FirestoreService.instance.saveStaffWithPin(driver, passwordCtrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          dialogError = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save Driver'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddBusDialog() {
    final numberCtrl = TextEditingController();
    final seatsCtrl = TextEditingController(text: '36');
    var layout = BusLayoutType.sleeper;
    var saving = false;
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add New Bus'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dialogError != null) ...[
                    Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: numberCtrl,
                    decoration: const InputDecoration(labelText: 'Number Plate (GJ-05-XX-XXXX) *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: seatsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Total Seats'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<BusLayoutType>(
                    value: layout,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Layout Type'),
                    items: BusLayoutType.values
                        .map((l) => DropdownMenuItem(value: l, child: Text(l.name)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => layout = v ?? BusLayoutType.sleeper),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (numberCtrl.text.trim().isEmpty) {
                        setDialogState(() => dialogError = 'Please enter bus number plate');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final bus = Bus(
                          id: 'B${DateTime.now().millisecondsSinceEpoch % 10000}',
                          busNumber: numberCtrl.text.trim(),
                          tenantId: _tenantId,
                          totalSeats: int.tryParse(seatsCtrl.text) ?? 36,
                          layoutType: layout,
                        );
                        await FirestoreService.instance.addBus(bus);
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          dialogError = 'Failed to save bus: $e';
                        });
                      }
                    },
              child: const Text('Save Bus'),
            ),
          ],
        ),
      ),
    );
  }

  void _showScheduleTripDialog() {
    final availableRoutes = _routes.isNotEmpty
        ? _routes
        : [
            SeedDataService.suratBardoliRoute,
            SeedDataService.suratRirampurRoute,
          ];
    String? busId = _buses.isNotEmpty ? _buses.first.id : null;
    String? driverId = _staff.where((s) => s.role == UserRole.driver).map((s) => s.uid).firstOrNull;
    String? conductorId = _staff.where((s) => s.role == UserRole.conductor).map((s) => s.uid).firstOrNull;
    String routeId = availableRoutes.first.id;
    var status = TripStatus.scheduled;
    var departureDateTime = DateTime.now();
    var saving = false;
    String? dialogError;

    final drivers = _staff.where((s) => s.role == UserRole.driver).toList();
    final conductors = _staff.where((s) => s.role == UserRole.conductor).toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final selectedRoute = availableRoutes
              .where((r) => r.id == routeId)
              .firstOrNull ??
              availableRoutes.first;
          final routeDur = selectedRoute.estimatedDurationMinutes ??
              (selectedRoute.stops.isNotEmpty
                  ? selectedRoute.stops.last.estimatedMinutesFromOrigin
                  : null);
          final estArrival = routeDur != null
              ? departureDateTime.add(Duration(minutes: routeDur))
              : null;

          return AlertDialog(
          title: const Text('Schedule Trip & Assign Crew'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dialogError != null) ...[
                    Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<String>(
                    value: routeId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Select Route'),
                    items: availableRoutes.map((r) {
                      final dur = r.estimatedDurationMinutes;
                      final km = r.totalDistanceKm;
                      final meta = [
                        if (km != null) '${km.toStringAsFixed(0)} km',
                        if (dur != null) RouteDiscoveryService.formatDuration(dur),
                      ].join(' • ');
                      return DropdownMenuItem(
                        value: r.id,
                        child: Text(
                          meta.isNotEmpty ? '${r.name} ($meta)' : r.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (v) => setDialogState(() => routeId = v ?? availableRoutes.first.id),
                  ),
                  if (estArrival != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${selectedRoute.stops.length} stops • Est. Arrival: '
                        '${estArrival.day.toString().padLeft(2, '0')}/${estArrival.month.toString().padLeft(2, '0')} '
                        '${(estArrival.hour % 12 == 0 ? 12 : estArrival.hour % 12)}:${estArrival.minute.toString().padLeft(2, '0')} '
                        '${estArrival.hour >= 12 ? "PM" : "AM"}',
                        style: TextStyle(fontSize: 11.5, color: Colors.blue.shade900, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: busId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Select Bus'),
                    items: _buses.map((b) => DropdownMenuItem(value: b.id, child: Text(b.busNumber, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setDialogState(() => busId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: driverId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Assign Driver'),
                    items: drivers.map((d) => DropdownMenuItem(value: d.uid, child: Text(d.name, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setDialogState(() => driverId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: conductorId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Assign Conductor'),
                    items: conductors.map((c) => DropdownMenuItem(value: c.uid, child: Text(c.name, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setDialogState(() => conductorId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<TripStatus>(
                    value: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Trip Status'),
                    items: TripStatus.values
                        .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => status = v ?? TripStatus.scheduled),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.grey.shade300),
                    ),
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('Departure Date & Time', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    subtitle: Text(
                      '${departureDateTime.day.toString().padLeft(2, '0')}/${departureDateTime.month.toString().padLeft(2, '0')}/${departureDateTime.year} '
                      '${(departureDateTime.hour % 12 == 0 ? 12 : departureDateTime.hour % 12)}:${departureDateTime.minute.toString().padLeft(2, '0')} '
                      '${departureDateTime.hour >= 12 ? "PM" : "AM"}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onTap: () async {
                      final pickedDate = await showDatePicker(
                        context: ctx,
                        initialDate: departureDateTime,
                        firstDate: DateTime.now().subtract(const Duration(days: 1)),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                      );
                      if (pickedDate == null || !ctx.mounted) return;
                      final pickedTime = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(departureDateTime),
                      );
                      if (pickedTime == null) return;
                      setDialogState(() {
                        departureDateTime = DateTime(
                          pickedDate.year,
                          pickedDate.month,
                          pickedDate.day,
                          pickedTime.hour,
                          pickedTime.minute,
                        );
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (busId == null || driverId == null) {
                        setDialogState(() => dialogError = 'Please add/select a Bus and Driver first');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final trip = Trip(
                          id: 'TR${DateTime.now().millisecondsSinceEpoch % 10000}',
                          tenantId: _tenantId,
                          busId: busId!,
                          driverId: driverId!,
                          conductorId: conductorId ?? '',
                          routeId: routeId,
                          status: status,
                          startDateTime: departureDateTime,
                          departedAt: status == TripStatus.live ? DateTime.now() : null,
                          completedAt: status == TripStatus.completed ? DateTime.now() : null,
                        );
                        await FirestoreService.instance.addTrip(trip);
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          dialogError = 'Failed to schedule trip: $e';
                        });
                      }
                    },
              child: const Text('Schedule Trip'),
            ),
          ],
        );
        },
      ),
    );
  }

  Widget _buildBookTicketTab() {
    final isMobile = MediaQuery.of(context).size.width < 600;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 800),
        child: SingleChildScrollView(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(isMobile ? 16 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Generate Ticket / QR Code', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                  const SizedBox(height: 8),
                  const Text('Book ticket with boarding/drop points and generate tracking QR.', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 20),
                  TicketBookingForm(
                    tenantId: _tenantId,
                    themeColor: _primaryColor,
                    onTicketBooked: _loadData,
                    refreshVersion: _trips.length * 100 + _routes.length * 10 + _buses.length,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
