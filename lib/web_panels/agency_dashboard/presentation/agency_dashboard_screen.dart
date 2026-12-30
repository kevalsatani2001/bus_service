import 'dart:async';
import 'dart:io' show Platform;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/agency_overview_tab.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/bus_photo_uploader.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/tour_charter_tab.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/theme/tenant_theme_loader.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/services/bus_image_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/core/widgets/notices_panel.dart';
import 'package:bus_service/core/widgets/bus_photo_image.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/live_fleet_tab.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_tab.dart';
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
  String? _focusedLiveTripId;
  String? _focusedMemoTripId;
  bool _isSidebarCollapsed = false;

  List<Bus> _buses = [];
  List<Trip> _trips = [];
  List<BusRoute> _routes = [];
  List<UserStaff> _staff = [];
  List<Ticket> _recentTickets = [];
  UserRole? _crewFilterRole;
  String _crewSearchQuery = '';
  bool _crewLicenseAlertOnly = false;
  final _crewSearchCtrl = TextEditingController();

  String _branchSearchQuery = '';
  String? _branchCityFilter;
  final _branchSearchCtrl = TextEditingController();

  String _busSearchQuery = '';
  String _busFilterMode = 'all'; // 'all', 'sleeper', 'seater', 'expiring'
  final _busSearchCtrl = TextEditingController();

  String _routeSearchQuery = '';
  String _routeDistFilter = 'all'; // 'all', 'short', 'long'
  final _routeSearchCtrl = TextEditingController();

  String _tripSearchQuery = '';
  String _tripStatusFilter = 'all'; // 'all', 'live', 'scheduled', 'completed'
  String _tripDateFilter = 'all'; // 'all', 'today', 'upcoming', 'past'
  bool _tripPendingBusOnly = false;
  final _tripSearchCtrl = TextEditingController();

  Tenant? _agencyTenant;
  bool _loading = true;

  // Profile fields controllers
  final _profileNameCtrl = TextEditingController();
  final _profileOwnerCtrl = TextEditingController();
  final _profileEmailCtrl = TextEditingController();
  final _profilePhoneCtrl = TextEditingController();
  final _profileNightPhoneCtrl = TextEditingController();
  final _profileBackupPhoneCtrl = TextEditingController();
  final _profileLicenseCtrl = TextEditingController();
  final _profileLogoUrlCtrl = TextEditingController();
  final _policy24PlusCtrl = TextEditingController();
  final _policy12To24Ctrl = TextEditingController();
  final _policy4To12Ctrl = TextEditingController();
  final _policyUnder4Ctrl = TextEditingController();
  final _policyReschedFeeCtrl = TextEditingController();
  final _policyMinHoursCtrl = TextEditingController();
  final _zReportDirCtrl = TextEditingController();
  bool _allowPassengerRequests = true;
  bool _zReportAutoSave = true;
  String _profileColorHex = '#3F51B5';
  bool _profileInitialized = false;
  final Map<String, StreamSubscription<DatabaseEvent>> _tripStatusSubs = {};
  StreamSubscription<List<TicketModificationRequest>>? _requestsCountSub;
  int _pendingRequestsCount = 0;
  bool _checkingAutoZReports = false;
  bool _uploadingAgencyLogo = false;

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  AuthUserSession? get _session {
    try {
      return context.read<AuthBloc>().state.session;
    } catch (_) {
      return null;
    }
  }

  bool get _isBranchMode => _session?.role == UserRole.branch;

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

  List<Map<String, dynamic>> _navItems(AppL10n l10n) {
    if (_isBranchMode) {
      return [
        {'id': 5, 'title': l10n.navBookTicketQr, 'icon': Icons.qr_code_outlined},
        {
          'id': 6,
          'title': _pendingRequestsCount > 0
              ? '${l10n.navTripMemoBookings} ($_pendingRequestsCount)'
              : l10n.navTripMemoBookings,
          'icon': Icons.fact_check_outlined,
        },
        {'id': 11, 'title': l10n.navTourCharter, 'icon': Icons.tour_rounded},
        {'id': 1, 'title': l10n.navLiveGpsFleet, 'icon': Icons.radar_rounded},
      ];
    }
    return [
      {'id': 0, 'title': l10n.navOverviewStats, 'icon': Icons.analytics_outlined},
      {'id': 1, 'title': l10n.navLiveGpsFleet, 'icon': Icons.radar_rounded},
      {'id': 2, 'title': l10n.navBuses, 'icon': Icons.directions_bus_outlined},
      {'id': 3, 'title': l10n.navRoutes, 'icon': Icons.alt_route_outlined},
      {'id': 4, 'title': l10n.navTrips, 'icon': Icons.route_outlined},
      {'id': 5, 'title': l10n.navBookTicketQr, 'icon': Icons.qr_code_outlined},
      {
        'id': 6,
        'title': _pendingRequestsCount > 0
            ? '${l10n.navTripMemoBookings} ($_pendingRequestsCount)'
            : l10n.navTripMemoBookings,
        'icon': Icons.fact_check_outlined,
      },
      {'id': 11, 'title': l10n.navTourCharter, 'icon': Icons.tour_rounded},
      {'id': 7, 'title': l10n.driversTab, 'icon': Icons.people_outline},
      {'id': 8, 'title': l10n.branchesTab, 'icon': Icons.apartment_rounded},
      {'id': 9, 'title': l10n.noticesTabLabel, 'icon': Icons.campaign_outlined},
      {'id': 10, 'title': l10n.navAgencyProfile, 'icon': Icons.settings_outlined},
    ];
  }

  Map<String, dynamic> _activeNavItem(List<Map<String, dynamic>> items) =>
      items.where((i) => i['id'] == _activeTabIndex).firstOrNull ?? items.first;

  @override
  void initState() {
    super.initState();
    if (_isBranchMode) {
      _activeTabIndex = 5;
    } else {
      _loadZReportSettings();
    }
    _attachTenantRequestsWatcher();
    _loadData();
  }

  void _attachTenantRequestsWatcher() {
    if (_isTesting || _tenantId.isEmpty) return;
    _requestsCountSub?.cancel();
    _requestsCountSub = FirestoreService.instance
        .watchTicketRequestsForTenant(_tenantId)
        .listen((reqs) {
      if (!mounted) return;
      final nextCount = reqs.where((r) => r.isPending).length;
      if (nextCount != _pendingRequestsCount) {
        final increased = nextCount > _pendingRequestsCount;
        setState(() => _pendingRequestsCount = nextCount);
        if (increased && _activeTabIndex != 6) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.deepOrange.shade700,
              content: Text(
                '${context.l10n.filterPassengerRequests}: $nextCount pending',
              ),
              action: SnackBarAction(
                label: context.l10n.openMemoBtn,
                textColor: Colors.white,
                onPressed: () => setState(() => _activeTabIndex = 6),
              ),
            ),
          );
        }
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _requestsCountSub?.cancel();
    for (final sub in _tripStatusSubs.values) {
      sub.cancel();
    }
    _tripStatusSubs.clear();
    _profileNameCtrl.dispose();
    _profileOwnerCtrl.dispose();
    _profileEmailCtrl.dispose();
    _profilePhoneCtrl.dispose();
    _profileNightPhoneCtrl.dispose();
    _profileBackupPhoneCtrl.dispose();
    _profileLicenseCtrl.dispose();
    _profileLogoUrlCtrl.dispose();
    _policy24PlusCtrl.dispose();
    _policy12To24Ctrl.dispose();
    _policy4To12Ctrl.dispose();
    _policyUnder4Ctrl.dispose();
    _policyReschedFeeCtrl.dispose();
    _policyMinHoursCtrl.dispose();
    _zReportDirCtrl.dispose();
    _busSearchCtrl.dispose();
    _routeSearchCtrl.dispose();
    _tripSearchCtrl.dispose();
    _crewSearchCtrl.dispose();
    _branchSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadZReportSettings() async {
    final s = await ZReportAutoSaveService.instance.loadSettings(_tenantId);
    if (!mounted) return;
    setState(() {
      _zReportAutoSave = s.enabled;
      _zReportDirCtrl.text = s.directoryPath;
    });
  }

  Future<void> _syncZReportTripWatchersAndExport() async {
    if (_checkingAutoZReports || _isBranchMode) return;
    _checkingAutoZReports = true;
    try {
      final agencyName = _agencyTenant?.name ?? 'Travel Agency';
      final savedPaths =
          await ZReportAutoSaveService.instance.checkAndExportCompletedTrips(
        tenantId: _tenantId,
        agencyName: agencyName,
        trips: _trips,
        buses: _buses,
        routes: _routes,
        staff: _staff,
      );
      if (savedPaths.isNotEmpty && mounted) {
        final l10n = AppL10n.read(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppDesign.emerald,
            content: Text(l10n.zReportSavedSnack(savedPaths.last)),
          ),
        );
      }

      if (_isTesting) return;
      final activeIds = _trips
          .where((t) =>
              t.status == TripStatus.scheduled || t.status == TripStatus.live)
          .map((t) => t.id)
          .toSet();

      final toRemove =
          _tripStatusSubs.keys.where((id) => !activeIds.contains(id)).toList();
      for (final id in toRemove) {
        await _tripStatusSubs.remove(id)?.cancel();
      }

      for (final id in activeIds) {
        if (_tripStatusSubs.containsKey(id)) continue;
        try {
          _tripStatusSubs[id] = FirebaseDatabase.instance
              .ref('trips/$id/status')
              .onValue
              .listen((event) {
            final statusStr = event.snapshot.value?.toString() ?? '';
            if (statusStr == 'completed') {
              _tripStatusSubs.remove(id)?.cancel();
              if (mounted) {
                setState(() {
                  _trips = _trips
                      .map((t) => t.id == id
                          ? t.copyWith(status: TripStatus.completed)
                          : t)
                      .toList();
                });
                unawaited(_syncZReportTripWatchersAndExport());
              }
            }
          }, onError: (_) {});
        } catch (_) {}
      }
    } finally {
      _checkingAutoZReports = false;
    }
  }

  Future<void> _exportManualZReport(Trip trip) async {
    final l10n = AppL10n.read(context);
    try {
      final bus = _buses.where((b) => b.id == trip.busId).firstOrNull;
      final route = _routes.where((r) => r.id == trip.routeId).firstOrNull;
      final driver = _staff.where((s) => s.uid == trip.driverId).firstOrNull;
      final conductor =
          _staff.where((s) => s.uid == trip.conductorId).firstOrNull;
      final dirOverride = _zReportDirCtrl.text.trim();
      final savedLocation =
          await ZReportAutoSaveService.instance.exportTripZReport(
        tenantId: _tenantId,
        agencyName: _agencyTenant?.name ?? 'Travel Agency',
        trip: trip,
        bus: bus,
        route: route,
        driver: driver,
        conductor: conductor,
        overrideDirectory: dirOverride.isNotEmpty ? dirOverride : null,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppDesign.emerald,
            content: Text(l10n.zReportSavedSnack(savedLocation)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Z-Report error: $e')),
        );
      }
    }
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    final fs = FirestoreService.instance;
    final results = await Future.wait([
      fs.getBuses(_tenantId, forceRefresh: forceRefresh),
      fs.getTrips(_tenantId, forceRefresh: forceRefresh),
      fs.getStaff(_tenantId, forceRefresh: forceRefresh),
      fs.getTenant(_tenantId, forceRefresh: forceRefresh),
      fs.getRoutes(_tenantId, forceRefresh: forceRefresh),
      fs.getTenantTickets(_tenantId, forceRefresh: forceRefresh),
    ]);
    if (mounted) {
      final tenant = results[3] as Tenant?;
      setState(() {
        _buses = results[0] as List<Bus>;
        _trips = results[1] as List<Trip>;
        _staff = results[2] as List<UserStaff>;
        _agencyTenant = tenant;
        _routes = results[4] as List<BusRoute>;
        _recentTickets = results[5] as List<Ticket>;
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
      unawaited(_syncZReportTripWatchersAndExport());
    }
  }

  /// Refreshes only recent tickets (uses patched TTL cache = 0 extra reads after local mutations).
  Future<void> _refreshTicketsOnly() async {
    final tickets = await FirestoreService.instance.getTenantTickets(_tenantId);
    if (mounted) {
      setState(() {
        _recentTickets = tickets;
      });
    }
  }

  void _initProfileFields() {
    if (_agencyTenant == null || _profileInitialized) return;
    _profileNameCtrl.text = _agencyTenant!.name;
    _profileOwnerCtrl.text = _agencyTenant!.ownerName ?? '';
    _profileEmailCtrl.text = _agencyTenant!.email ?? '';
    _profilePhoneCtrl.text = _agencyTenant!.phone ?? '';
    _profileNightPhoneCtrl.text = _agencyTenant!.nightEmergencyPhone ?? '';
    _profileBackupPhoneCtrl.text = _agencyTenant!.backupHelplinePhone ?? '';
    _profileLicenseCtrl.text = _agencyTenant!.businessLicenseNo ?? '';
    _profileLogoUrlCtrl.text = _agencyTenant!.logoUrl ?? '';
    _profileColorHex = _agencyTenant!.themeColorHex;
    final p = _agencyTenant!.cancellationPolicy;
    _policy24PlusCtrl.text = '${p.hours24PlusFeePct}';
    _policy12To24Ctrl.text = '${p.hours12To24FeePct}';
    _policy4To12Ctrl.text = '${p.hours4To12FeePct}';
    _policyUnder4Ctrl.text = '${p.under4HoursFeePct}';
    _policyReschedFeeCtrl.text = p.rescheduleFee.toStringAsFixed(0);
    _policyMinHoursCtrl.text = '${p.minRescheduleHours}';
    _allowPassengerRequests = p.allowPassengerRequests;
    _profileInitialized = true;
  }

  String _staffName(String uid) =>
      _staff.where((s) => s.uid == uid).map((s) => s.name).firstOrNull ?? uid;

  String _busNumber(String busId) {
    if (Trip.isTbaBusId(busId)) return context.l10n.busPendingTripDayBadge;
    return _buses.where((b) => b.id == busId).map((b) => b.busNumber).firstOrNull ?? busId;
  }

  String _routeName(String routeId) =>
      _routes.where((r) => r.id == routeId).map((r) => r.name).firstOrNull ?? routeId;

  void _logout() {
    try {
      context.read<AuthBloc>().add(AuthLogoutRequested());
      context.read<ThemeBloc>().add(ThemeReset());
    } catch (_) {}
    context.go('/');
  }

  Widget _buildNoticesBell({bool onDarkSurface = false}) {
    return ValueListenableBuilder<int>(
      valueListenable: NoticeService.instance.unreadCountNotifier,
      builder: (context, unread, _) {
        return IconButton(
          tooltip: context.l10n.noticesTabLabel,
          onPressed: () => setState(() => _activeTabIndex = 8),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: Icon(
              Icons.notifications_none_rounded,
              color: onDarkSurface ? Colors.white : AppDesign.inkOf(context),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNightWatchToggle({
    bool onDarkSurface = false,
    bool compact = false,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: SosService.instance.nightWatchEnabledNotifier,
      builder: (context, enabled, _) {
        final l10n = AppL10n.of(context);
        AuthUserSession? session;
        try {
          session = context.read<AuthBloc>().state.session;
        } catch (_) {}
        final activeColor = const Color(0xFFDC2626);
        return Tooltip(
          message: l10n.nightWatchToggleLabel,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: session == null
                ? null
                : () async {
                    final activeSession = session!;
                    final next = !enabled;
                    await SosService.instance.setNightWatchEnabled(
                      activeSession,
                      enabled: next,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            next ? l10n.nightWatchOnSnack : l10n.nightWatchOffSnack,
                          ),
                          backgroundColor: next ? activeColor : null,
                        ),
                      );
                    }
                  },
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 11,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: enabled
                    ? activeColor.withValues(alpha: onDarkSurface ? 0.35 : 0.14)
                    : (onDarkSurface
                        ? Colors.white.withValues(alpha: 0.12)
                        : AppDesign.surfaceSubtleOf(context)),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: enabled
                      ? activeColor
                      : (onDarkSurface
                          ? Colors.white.withValues(alpha: 0.25)
                          : AppDesign.borderOf(context)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    enabled ? Icons.notifications_active_rounded : Icons.nights_stay_outlined,
                    size: 15,
                    color: enabled
                        ? (onDarkSurface ? Colors.white : activeColor)
                        : (onDarkSurface ? Colors.white70 : AppDesign.inkMutedOf(context)),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Text(
                      l10n.nightWatchToggleLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: enabled
                            ? (onDarkSurface ? Colors.white : activeColor)
                            : (onDarkSurface ? Colors.white70 : AppDesign.inkOf(context)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final navItems = _navItems(l10n);
    final activeNav = _activeNavItem(navItems);
    final bool isMobileOrTablet = MediaQuery.of(context).size.width < 900;

    return Scaffold(
      appBar: isMobileOrTablet
          ? AppBar(
              toolbarHeight: 58,
              flexibleSpace: Container(
                decoration: AppDesign.obsidianHeroDecoration(
                  accent: _primaryColor,
                  borderRadius: BorderRadius.zero,
                ),
              ),
              titleSpacing: 4,
              title: Text(
                '${activeNav['title']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              backgroundColor: AppDesign.obsidian,
              foregroundColor: Colors.white,
              elevation: 0,
              actions: [
                if (!_isBranchMode) _buildNoticesBell(onDarkSurface: true),
                const SizedBox(width: 4),
                const Center(
                  child: LanguageSwitchButton(onDarkSurface: true, compact: true),
                ),
                const SizedBox(width: 6),
                const Center(
                  child: ThemeModeButton(onDarkSurface: true, compact: true),
                ),
                const SizedBox(width: 10),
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
                  child: AppDesign.ambientBackdrop(
                    context,
                    accent: _primaryColor,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobileOrTablet ? 10.0 : 24.0,
                        vertical: isMobileOrTablet ? 12.0 : 24.0,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1600),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!isMobileOrTablet) ...[
                                _buildDesktopHeader(),
                                const SizedBox(height: 20),
                              ],
                              if (_agencyTenant != null &&
                                  (_agencyTenant!.isPlanExpired ||
                                      _agencyTenant!.isPlanExpiringSoon())) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 14),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (_agencyTenant!.isSubscriptionLocked()
                                            ? AppDesign.coral
                                            : AppDesign.amber)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: (_agencyTenant!.isSubscriptionLocked()
                                              ? AppDesign.coral
                                              : AppDesign.amber)
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _agencyTenant!.isSubscriptionLocked()
                                            ? Icons.lock_clock_rounded
                                            : Icons.warning_amber_rounded,
                                        color: _agencyTenant!.isSubscriptionLocked()
                                            ? AppDesign.coral
                                            : AppDesign.adaptiveAccent(
                                                context,
                                                Colors.amber.shade800,
                                              ),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _agencyTenant!.isSubscriptionLocked()
                                              ? '${l10n.subscriptionLockedTitle} — ${l10n.subscriptionLockedDesc}'
                                              : l10n.planExpiringWarning(
                                                  (_agencyTenant!.daysRemaining ?? 0).clamp(0, 365),
                                                ),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppDesign.inkOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 260),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, anim) => FadeTransition(
                                    opacity: anim,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.025),
                                        end: Offset.zero,
                                      ).animate(anim),
                                      child: child,
                                    ),
                                  ),
                                  child: KeyedSubtree(
                                    key: ValueKey('agency_tab_$_activeTabIndex'),
                                    child: _buildActiveTabContent(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ),
                ),
              ],
            ),
    );
  }

  Widget _buildDesktopHeader() {
    final l10n = context.l10n;
    final navItems = _navItems(l10n);
    final activeNav = _activeNavItem(navItems);
    final compactControls = MediaQuery.sizeOf(context).width < 1240;
    String userName = l10n.agencyUserFallback;
    try {
      final name = context.watch<AuthBloc>().state.userName;
      if (name != null) userName = name;
    } catch (_) {}
    final branchLabel = _isBranchMode
        ? (_session?.effectiveBranchName ?? userName)
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: AppDesign.cardDecorationOf(context, radius: 18, shadowColor: _primaryColor),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppDesign.premiumPageTitle(
                  context,
                  activeNav['title'] as String,
                  accent: _primaryColor,
                  fontSize: 26,
                ),
                const SizedBox(height: 4),
                Text(
                  _isBranchMode
                      ? l10n.branchRestrictedBadge(branchLabel)
                      : l10n.agencyWelcomeSummary,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: AppDesign.inkMutedOf(context)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (!_isBranchMode) ...[
                  _buildNoticesBell(),
                  _buildNightWatchToggle(compact: compactControls),
                ] else
                  AppDesign.statusBadge(
                    label: l10n.branchRestrictedBadge(branchLabel),
                    color: const Color(0xFF0EA5E9),
                    icon: Icons.apartment_rounded,
                  ),
                LanguageSwitchButton(compact: compactControls),
                ThemeModeButton(compact: compactControls),
                if (!compactControls && !_isBranchMode)
                  AppDesign.statusBadge(
                    label: userName,
                    color: _primaryColor,
                    icon: Icons.verified_user_outlined,
                  ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _loadData(forceRefresh: true),
                  tooltip: l10n.refresh,
                ),
                IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: l10n.logout),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    final l10n = context.l10n;
    final navItems = _navItems(l10n);
    final compactDesktop = MediaQuery.sizeOf(context).width < 1140;
    return Material(
      color: AppDesign.sidebarDark,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: _isSidebarCollapsed ? 80 : (compactDesktop ? 222 : 254),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
              child: Row(
                children: [
                  (_agencyTenant?.logoUrl != null &&
                          _agencyTenant!.logoUrl!.trim().isNotEmpty)
                      ? BusPhotoImage(
                          imageUrl: _agencyTenant!.logoUrl!,
                          width: 40,
                          height: 40,
                          borderRadius: BorderRadius.circular(12),
                        )
                      : AppDesign.brandLogoBadge(
                          size: 40,
                          radius: 12,
                          accent: _primaryColor,
                        ),
                  if (!_isSidebarCollapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.agencyPortalTitle,
                        style: const TextStyle(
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
                itemCount: navItems.length,
                itemBuilder: (context, index) {
                  final item = navItems[index];
                  final tabId = item['id'] as int;
                  final isSelected = _activeTabIndex == tabId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: isSelected ? AppDesign.heroGradient(_primaryColor) : null,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: _primaryColor.withValues(alpha: 0.32),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        selected: isSelected,
                        selectedTileColor: Colors.transparent,
                        selectedColor: Colors.white,
                        iconColor: Colors.white60,
                        textColor: Colors.white70,
                        leading: Icon(item['icon'] as IconData, size: 19),
                        title: _isSidebarCollapsed
                            ? null
                            : Text(
                                item['title'] as String,
                                style: TextStyle(
                                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                                  fontSize: 13.5,
                                ),
                              ),
                        onTap: () => setState(() => _activeTabIndex = tabId),
                      ),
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
                  : Text(l10n.collapseSidebar, style: const TextStyle(fontSize: 13)),
              onTap: () => setState(() => _isSidebarCollapsed = !_isSidebarCollapsed),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    final l10n = context.l10n;
    final navItems = _navItems(l10n);
    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 36, 18, 16),
            decoration: AppDesign.obsidianHeroDecoration(
              accent: _primaryColor,
              borderRadius: BorderRadius.zero,
            ),
            child: Row(
              children: [
                AppDesign.brandLogoBadge(
                  size: 42,
                  radius: 12,
                  accent: _primaryColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _agencyTenant?.name ?? l10n.agencyPortalTitle,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: -0.3),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.bookingAndFleetMgmt,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              itemCount: navItems.length,
              itemBuilder: (context, index) {
                final item = navItems[index];
                final tabId = item['id'] as int;
                return ListTile(
                  dense: true,
                  visualDensity: const VisualDensity(vertical: -1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  selected: _activeTabIndex == tabId,
                  selectedTileColor: _primaryColor.withValues(alpha: 0.12),
                  selectedColor: _primaryColor,
                  leading: Icon(item['icon'] as IconData, size: 20),
                  title: Text(item['title'] as String, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  onTap: () {
                    setState(() => _activeTabIndex = tabId);
                    Navigator.of(context).pop();
                  },
                );
              },
            ),
          ),
          const Divider(height: 1),
          if (!_isBranchMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: SizedBox(
                width: double.infinity,
                child: _buildNightWatchToggle(onDarkSurface: false, compact: false),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _loadData(forceRefresh: true);
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(l10n.refresh, overflow: TextOverflow.ellipsis),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                    onPressed: () {
                      Navigator.of(context).pop();
                      _logout();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: Text(l10n.logout, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_activeTabIndex) {
      case 0:
        return _isBranchMode ? _buildBookTicketTab() : _buildOverviewTab();
      case 1:
        return LiveFleetTab(
          trips: _trips,
          buses: _buses,
          routes: _routes,
          staff: _staff,
          themeColor: _primaryColor,
          initialFocusedTripId: _focusedLiveTripId,
          onRefresh: () => _loadData(forceRefresh: true),
        );
      case 2:
        return _isBranchMode ? _buildBookTicketTab() : _buildBusesTab();
      case 3:
        return _isBranchMode ? _buildBookTicketTab() : _buildRoutesTab();
      case 4:
        return _isBranchMode ? _buildBookTicketTab() : _buildTripsTab();
      case 5:
        return _buildBookTicketTab();
      case 6:
        return MorningMemoTab(
          tenantId: _tenantId,
          agencyName: _agencyTenant?.name ?? context.l10n.travelAgencyFallback,
          trips: _trips,
          buses: _buses,
          routes: _routes,
          staff: _staff,
          primaryColor: _primaryColor,
          initialTripId: _focusedMemoTripId,
          policy: _agencyTenant?.cancellationPolicy ?? const CancellationPolicy(),
          onBookingsChanged: _refreshTicketsOnly,
          isBranchMode: _isBranchMode,
          activeBranchId: _isBranchMode ? _session?.uid : null,
        );
      case 7:
        return _isBranchMode ? _buildBookTicketTab() : _buildDriversTab();
      case 8:
        return _isBranchMode ? _buildBookTicketTab() : _buildBranchesTab();
      case 9:
        return _isBranchMode
            ? _buildBookTicketTab()
            : PlatformNoticesPanel(
                isAdminMode: false,
                accentColor: _primaryColor,
                currentTenantId: _tenantId,
                currentAgencyName: _agencyTenant?.name ?? '',
              );
      case 10:
        return _isBranchMode ? _buildBookTicketTab() : _buildProfileTab();
      case 11:
        return TourCharterTab(
          tenantId: _tenantId,
          agencyName: _agencyTenant?.name ?? context.l10n.travelAgencyFallback,
          agencyPhone: (_agencyTenant?.effectiveEmergencyPhone ??
                  _agencyTenant?.phone ??
                  '')
              .trim(),
          buses: _buses,
          primaryColor: _primaryColor,
          isBranchMode: _isBranchMode,
          branchId: _isBranchMode ? _session?.uid : null,
          branchName: _isBranchMode ? _session?.effectiveBranchName : null,
          branchCharterCommissionPercent:
              _session?.branchCharterCommissionPercent ?? 0.0,
          isBookingLocked: _agencyTenant?.isSubscriptionLocked() ?? false,
          onChartersChanged: _loadData,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildOverviewTab() {
    return AgencyOverviewTab(
      tenantId: _tenantId,
      agencyName: _agencyTenant?.name ?? context.l10n.travelAgencyFallback,
      primaryColor: _primaryColor,
      buses: _buses,
      trips: _trips,
      routes: _routes,
      staff: _staff,
      recentTickets: _recentTickets,
      onNavigateTab: (idx) => setState(() => _activeTabIndex = idx),
      onTicketPaidUpdated: _refreshTicketsOnly,
    );
  }

  Widget _buildBusesTab() {
    final l10n = context.l10n;
    final sleeperCount = _buses.where((b) => b.layoutType == BusLayoutType.sleeper).length;
    final seaterCount = _buses.length - sleeperCount;
    final expiringDocsCount =
        _buses.where((b) => b.expiringDocuments().isNotEmpty).length;
    final q = _busSearchQuery.trim().toLowerCase();
    final filteredBuses = _buses.where((b) {
      if (_busFilterMode == 'sleeper' && b.layoutType != BusLayoutType.sleeper) {
        return false;
      }
      if (_busFilterMode == 'seater' && b.layoutType == BusLayoutType.sleeper) {
        return false;
      }
      if (_busFilterMode == 'expiring' && b.expiringDocuments().isEmpty) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${b.busNumber} ${b.id} ${b.totalSeats} ${b.layoutType.name}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    final hasBusFilter = q.isNotEmpty || _busFilterMode != 'all';

    return Container(
      width: double.infinity,
      decoration: AppDesign.cardDecorationOf(context, radius: 24, shadowColor: _primaryColor),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.busFleetManagement,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: AppDesign.inkOf(context),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      AppDesign.statusBadge(label: l10n.totalCoachesBadge(_buses.length), color: _primaryColor),
                      AppDesign.statusBadge(label: l10n.sleeperCountBadge(sleeperCount), color: AppDesign.inkMutedOf(context)),
                      AppDesign.statusBadge(label: l10n.seaterCountBadge(seaterCount), color: AppDesign.inkMutedOf(context)),
                      if (_agencyTenant != null &&
                          (_agencyTenant!.planName.isNotEmpty ||
                              _agencyTenant!.hasBusLimit ||
                              _agencyTenant!.isPlanExpired))
                        AppDesign.statusBadge(
                          label: _agencyTenant!.isPlanExpired
                              ? l10n.planExpiredBadge
                              : '${_agencyTenant!.planName.isNotEmpty ? _agencyTenant!.planName : l10n.customPlanLabel}: ${_agencyTenant!.hasBusLimit ? "${_buses.length}/${_agencyTenant!.maxBuses}" : "${_buses.length} • ${l10n.unlimitedBuses}"}',
                          color: (_agencyTenant!.isPlanExpired ||
                                  (_agencyTenant!.hasBusLimit &&
                                      _buses.length >= _agencyTenant!.maxBuses))
                              ? Colors.redAccent
                              : Colors.teal,
                        ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.addNewBus),
                onPressed: _showAddBusDialog,
              ),
            ],
          ),
          ),
          if (_buses.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppDesign.filterSearchField(
              context,
              controller: _busSearchCtrl,
              query: _busSearchQuery,
              hintText: l10n.searchBusesHint,
              accent: _primaryColor,
              onChanged: (v) => setState(() => _busSearchQuery = v),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterAll,
                    count: _buses.length,
                    selected: _busFilterMode == 'all',
                    accent: _primaryColor,
                    onTap: () => setState(() => _busFilterMode = 'all'),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterSleeperChip,
                    count: sleeperCount,
                    selected: _busFilterMode == 'sleeper',
                    accent: _primaryColor,
                    onTap: () => setState(() => _busFilterMode = 'sleeper'),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterSeaterChip,
                    count: seaterCount,
                    selected: _busFilterMode == 'seater',
                    accent: _primaryColor,
                    onTap: () => setState(() => _busFilterMode = 'seater'),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterExpiringDocsChip,
                    count: expiringDocsCount,
                    selected: _busFilterMode == 'expiring',
                    accent: AppDesign.coral,
                    icon: Icons.warning_amber_rounded,
                    onTap: () => setState(() => _busFilterMode = 'expiring'),
                  ),
                  if (hasBusFilter) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                      label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        _busSearchCtrl.clear();
                        setState(() {
                          _busSearchQuery = '';
                          _busFilterMode = 'all';
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Expanded(
            child: filteredBuses.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppDesign.iconBadge(icon: Icons.directions_bus_outlined, color: _primaryColor, size: 56, iconSize: 28),
                        const SizedBox(height: 12),
                        Text(
                          _buses.isEmpty ? l10n.noBusesAddedYet : l10n.noItemsMatchFilter,
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppDesign.inkMutedOf(context)),
                        ),
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 1100
                          ? 3
                          : (constraints.maxWidth >= 680 ? 2 : 1);
                      final spacing = 14.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return SingleChildScrollView(
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: filteredBuses.map((bus) {
                            final isSleeper = bus.layoutType == BusLayoutType.sleeper;
                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: AppDesign.cardDecorationOf(context, radius: 20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          // Indian RTO Number Plate Badge
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: AppDesign.obsidian,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFF334155)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFF2563EB),
                                                    borderRadius: BorderRadius.circular(3),
                                                  ),
                                                  child: const Text(
                                                    'IND',
                                                    style: TextStyle(color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.w800),
                                                  ),
                                                ),
                                                const SizedBox(width: 7),
                                                Text(
                                                  bus.busNumber,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 13.5,
                                                    letterSpacing: 0.6,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (bus.expiringDocuments().isNotEmpty) ...[
                                                AppDesign.statusBadge(
                                                  label: bus.expiringDocuments().any((d) => d.isExpired)
                                                      ? l10n.docExpiredBadge
                                                      : l10n.docExpiringSoonBadge,
                                                  color: bus.expiringDocuments().any((d) => d.isExpired)
                                                      ? AppDesign.coral
                                                      : AppDesign.amber,
                                                ),
                                                const SizedBox(width: 4),
                                              ],
                                              AppDesign.statusBadge(
                                                label: l10n.readyBadge,
                                                color: AppDesign.emerald,
                                                showDot: true,
                                              ),
                                              IconButton(
                                                tooltip: l10n.editBusTooltip,
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(),
                                                padding: const EdgeInsets.all(6),
                                                icon: Icon(Icons.edit_outlined, size: 18, color: AppDesign.adaptiveAccent(context, _primaryColor)),
                                                onPressed: () => _showAddBusDialog(initialBus: bus),
                                              ),
                                              IconButton(
                                                tooltip: l10n.deleteBusTooltip,
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(),
                                                padding: const EdgeInsets.all(6),
                                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                                                onPressed: () async {
                                                final confirm = await showDialog<bool>(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    title: Text(l10n.deleteBusTitle),
                                                    content: Text(l10n.deleteBusBody(bus.busNumber)),
                                                    actions: [
                                                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
                                                      ElevatedButton(
                                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                                        onPressed: () => Navigator.pop(ctx, true),
                                                        child: Text(l10n.delete),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                                if (confirm == true) {
                                                  await FirestoreService.instance.deleteBus(bus.id, tenantId: _tenantId);
                                                  _loadData();
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                    Builder(
                                      builder: (_) {
                                        final allPhotos = <String>[
                                          if (bus.exteriorPhotoUrl.isNotEmpty) bus.exteriorPhotoUrl,
                                          if (bus.interiorPhotoUrl.isNotEmpty) bus.interiorPhotoUrl,
                                          ...bus.berthPhotoUrls.where((u) => u.isNotEmpty),
                                        ];
                                        if (allPhotos.isEmpty) {
                                          return Padding(
                                            padding: const EdgeInsets.only(bottom: 12),
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: () => _showAddBusDialog(initialBus: bus),
                                              child: ClipRRect(
                                                borderRadius: BorderRadius.circular(14),
                                                child: SizedBox(
                                                  height: 108,
                                                  width: double.infinity,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      Image.asset(
                                                        AppDesign.coachArtworkPath(context),
                                                        fit: BoxFit.cover,
                                                        errorBuilder: (_, __, ___) => Container(
                                                          color: AppDesign.obsidian,
                                                        ),
                                                      ),
                                                      DecoratedBox(
                                                        decoration: BoxDecoration(
                                                          gradient: LinearGradient(
                                                            begin: Alignment.bottomCenter,
                                                            end: Alignment.topCenter,
                                                            colors: [
                                                              AppDesign.obsidian.withValues(alpha: 0.78),
                                                              Colors.transparent,
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        right: 8,
                                                        bottom: 8,
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                          decoration: BoxDecoration(
                                                            color: AppDesign.obsidian.withValues(alpha: 0.80),
                                                            borderRadius: BorderRadius.circular(8),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              const Icon(Icons.add_a_photo_outlined, size: 12, color: Colors.white),
                                                              const SizedBox(width: 4),
                                                              Text(
                                                                l10n.addHdPhotosBtn,
                                                                style: const TextStyle(
                                                                  color: Colors.white,
                                                                  fontSize: 10.5,
                                                                  fontWeight: FontWeight.w700,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 12),
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(14),
                                            onTap: () => showBusPhotoGallerySheet(context, bus),
                                            child: Stack(
                                              children: [
                                                BusPhotoImage(
                                                  imageUrl: allPhotos.first,
                                                  height: 108,
                                                  width: double.infinity,
                                                  borderRadius: BorderRadius.circular(14),
                                                ),
                                                Positioned(
                                                  right: 8,
                                                  bottom: 8,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: AppDesign.obsidian.withValues(alpha: 0.78),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Icon(Icons.photo_library_outlined, size: 12, color: Colors.white),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          l10n.hdPhotosCountBadge(allPhotos.length),
                                                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppDesign.surfaceSubtleOf(context),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: AppDesign.borderOf(context)),
                                      ),
                                      child: Row(
                                        children: [
                                          AppDesign.iconBadge(
                                            icon: isSleeper ? Icons.airline_seat_flat_rounded : Icons.event_seat_rounded,
                                            color: _primaryColor,
                                            size: 40,
                                            iconSize: 20,
                                            radius: 11,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  isSleeper ? l10n.sleeper2x1 : l10n.seater2x2,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                    color: AppDesign.inkOf(context),
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  l10n.seatsVerifiedCoach(bus.totalSeats),
                                                  style: TextStyle(
                                                    color: AppDesign.inkMutedOf(context),
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            l10n.fleetIdLabel(bus.id),
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppDesign.inkMutedOf(context),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () => setState(() => _activeTabIndex = 5),
                                          child: Text(
                                            l10n.bookSeatArrow,
                                            style: TextStyle(
                                              color: AppDesign.adaptiveAccent(context, _primaryColor),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutesTab() {
    final l10n = context.l10n;
    final rq = _routeSearchQuery.trim().toLowerCase();
    final filteredRoutes = _routes.where((route) {
      final dist = route.totalDistanceKm ?? 0;
      if (_routeDistFilter == 'short' && dist >= 150) return false;
      if (_routeDistFilter == 'long' && dist < 150) return false;
      if (rq.isNotEmpty) {
        final matched = RouteDiscoveryService.matchesRouteQuery(
          rq,
          routeName: route.name,
          routeId: route.id,
          origin: route.origin,
          destination: route.destination,
          stops: route.stops.map((s) => (name: s.name, nameGuj: s.nameGuj)),
        );
        if (!matched) return false;
      }
      return true;
    }).toList();
    final hasRouteFilter = rq.isNotEmpty || _routeDistFilter != 'all';

    return Container(
      width: double.infinity,
      decoration: AppDesign.cardDecorationOf(context, radius: 24, shadowColor: _primaryColor),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  l10n.busRoutesAutoStops,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: AppDesign.inkOf(context)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_road_rounded),
                  label: Text(l10n.createRouteWithMap),
                  onPressed: () => _openRouteBuilder(),
                ),
              ],
            ),
          ),
            const SizedBox(height: 6),
            Text(
              l10n.routesTabDesc,
              style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.5),
            ),
            if (_routes.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppDesign.filterSearchField(
                context,
                controller: _routeSearchCtrl,
                query: _routeSearchQuery,
                hintText: l10n.searchRoutesHint,
                accent: _primaryColor,
                onChanged: (v) => setState(() => _routeSearchQuery = v),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    AppDesign.filterChipPill(
                      context,
                      label: l10n.filterAll,
                      count: _routes.length,
                      selected: _routeDistFilter == 'all',
                      accent: _primaryColor,
                      onTap: () => setState(() => _routeDistFilter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    AppDesign.filterChipPill(
                      context,
                      label: l10n.filterShortRoutesChip,
                      count: _routes.where((r) => (r.totalDistanceKm ?? 0) < 150).length,
                      selected: _routeDistFilter == 'short',
                      accent: Colors.teal,
                      onTap: () => setState(() => _routeDistFilter = 'short'),
                    ),
                    const SizedBox(width: 8),
                    AppDesign.filterChipPill(
                      context,
                      label: l10n.filterLongRoutesChip,
                      count: _routes.where((r) => (r.totalDistanceKm ?? 0) >= 150).length,
                      selected: _routeDistFilter == 'long',
                      accent: _primaryColor,
                      onTap: () => setState(() => _routeDistFilter = 'long'),
                    ),
                    if (hasRouteFilter) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                        label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () {
                          _routeSearchCtrl.clear();
                          setState(() {
                            _routeSearchQuery = '';
                            _routeDistFilter = 'all';
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: filteredRoutes.isEmpty
                  ? Center(
                      child: Text(
                        _routes.isEmpty ? l10n.noRoutesDefinedYet : l10n.noItemsMatchFilter,
                        style: TextStyle(color: AppDesign.inkMutedOf(context)),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 820 ? 2 : 1;
                        const spacing = 14.0;
                        final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                        return SingleChildScrollView(
                          child: Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: filteredRoutes.map((route) {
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

                              return SizedBox(
                                width: cardWidth,
                                child: Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: AppDesign.cardDecorationOf(context, radius: 18, shadowColor: _primaryColor),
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
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                            color: AppDesign.inkOf(context),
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
                                              label: l10n.stopsUpDownBadge(route.stops.length, boardingCount, dropCount),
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
                                    tooltip: l10n.editRouteMapTooltip,
                                    icon: Icon(Icons.edit_location_alt,
                                        color: AppDesign.adaptiveAccent(context, _primaryColor)),
                                    onPressed: () =>
                                        _openRouteBuilder(initialRoute: route),
                                  ),
                                  if (!isSeed)
                                    IconButton(
                                      tooltip: l10n.deleteRouteTooltip,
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
                                          l10n.moreStopsCount(route.stops.length - 8),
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
                                ),
                              );
                            }).toList(),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
    );
  }

  Widget _buildStopPreviewPill(RouteStop s) {
    final mins = s.estimatedMinutesFromOrigin;
    final dotColor = s.isBoardingPoint && !s.isDropPoint
        ? AppDesign.emerald
        : (!s.isBoardingPoint && s.isDropPoint
            ? AppDesign.coral
            : _primaryColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppDesign.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            mins != null
                ? '${s.name} (+${RouteDiscoveryService.formatDuration(mins)})'
                : s.name,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppDesign.inkOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openRouteBuilder({BusRoute? initialRoute}) async {
    final saved = await Navigator.of(context).push<BusRoute>(
      AppDesign.slideFadeRoute(
        (_) => RouteBuilderSheet(
          tenantId: _tenantId,
          themeColor: _primaryColor,
          initialRoute: initialRoute,
        ),
      ),
    );
    if (saved != null) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.routeSavedSnack(saved.name))),
        );
      }
    }
  }

  Widget _buildTripsTab() {
    final l10n = context.l10n;
    final liveCount = _trips.where((t) => t.status == TripStatus.live).length;
    final schedCount = _trips.where((t) => t.status == TripStatus.scheduled).length;
    final doneCount = _trips.where((t) => t.status == TripStatus.completed).length;
    final pendingBusCount = _trips.where((t) => t.isBusPendingAssign).length;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final tq = _tripSearchQuery.trim().toLowerCase();

    final filteredTrips = _trips.where((t) {
      if (_tripStatusFilter == 'live' && t.status != TripStatus.live) return false;
      if (_tripStatusFilter == 'scheduled' && t.status != TripStatus.scheduled) {
        return false;
      }
      if (_tripStatusFilter == 'completed' && t.status != TripStatus.completed) {
        return false;
      }
      final dep = t.effectiveDepartureTime();
      if (_tripDateFilter == 'today' &&
          (dep.isBefore(todayStart) || !dep.isBefore(tomorrowStart))) {
        return false;
      }
      if (_tripDateFilter == 'upcoming' && dep.isBefore(todayStart)) {
        return false;
      }
      if (_tripDateFilter == 'past' && !dep.isBefore(todayStart)) {
        return false;
      }
      if (_tripPendingBusOnly && !t.isBusPendingAssign) return false;
      if (tq.isNotEmpty) {
        final route = _routes.where((r) => r.id == t.routeId).firstOrNull;
        final metaHay = [
          t.id,
          t.routeId,
          _routeName(t.routeId),
          _busNumber(t.busId),
          _staffName(t.driverId),
          if (t.conductorId.isNotEmpty) _staffName(t.conductorId),
        ].join(' ').toLowerCase();
        final routeMatch = route != null &&
            RouteDiscoveryService.matchesRouteQuery(
              tq,
              routeName: route.name,
              routeId: route.id,
              origin: route.origin,
              destination: route.destination,
              stops: route.stops.map((s) => (name: s.name, nameGuj: s.nameGuj)),
            );
        if (!metaHay.contains(tq) && !routeMatch) return false;
      }
      return true;
    }).toList();
    final hasTripFilter = tq.isNotEmpty ||
        _tripStatusFilter != 'all' ||
        _tripDateFilter != 'all' ||
        _tripPendingBusOnly;

    String fmtClock(DateTime dt) {
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m ${dt.hour >= 12 ? "PM" : "AM"}';
    }

    return Container(
      width: double.infinity,
      decoration: AppDesign.cardDecorationOf(context, radius: 24, shadowColor: _primaryColor),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tripSchedulesCrewTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: AppDesign.inkOf(context),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      AppDesign.statusBadge(label: l10n.liveNowCountBadge(liveCount), color: AppDesign.emerald, showDot: liveCount > 0),
                      AppDesign.statusBadge(label: l10n.scheduledCountBadge(schedCount), color: _primaryColor),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.white),
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.scheduleTripBtn),
                onPressed: _showScheduleTripDialog,
              ),
            ],
          ),
          ),
          if (_trips.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppDesign.filterSearchField(
              context,
              controller: _tripSearchCtrl,
              query: _tripSearchQuery,
              hintText: l10n.searchTripsHint,
              accent: _primaryColor,
              onChanged: (v) => setState(() => _tripSearchQuery = v),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterAll,
                    count: _trips.length,
                    selected: _tripStatusFilter == 'all',
                    accent: _primaryColor,
                    onTap: () => setState(() => _tripStatusFilter = 'all'),
                  ),
                  const SizedBox(width: 6),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.statusLiveChip,
                    count: liveCount,
                    selected: _tripStatusFilter == 'live',
                    accent: AppDesign.emerald,
                    onTap: () => setState(() => _tripStatusFilter = 'live'),
                  ),
                  const SizedBox(width: 6),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterParked,
                    count: schedCount,
                    selected: _tripStatusFilter == 'scheduled',
                    accent: _primaryColor,
                    onTap: () => setState(() => _tripStatusFilter = 'scheduled'),
                  ),
                  const SizedBox(width: 6),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.statusDoneChip,
                    count: doneCount,
                    selected: _tripStatusFilter == 'completed',
                    accent: AppDesign.inkMutedOf(context),
                    onTap: () => setState(() => _tripStatusFilter = 'completed'),
                  ),
                  const SizedBox(width: 10),
                  for (final df in [
                    ('all', l10n.filterAllDatesChip),
                    ('today', l10n.filterTodayChip),
                    ('upcoming', l10n.filterUpcomingChip),
                    ('past', l10n.filterPastChip),
                  ]) ...[
                    AppDesign.filterChipPill(
                      context,
                      label: df.$2,
                      selected: _tripDateFilter == df.$1,
                      accent: Colors.teal,
                      onTap: () => setState(() => _tripDateFilter = df.$1),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (pendingBusCount > 0)
                    AppDesign.filterChipPill(
                      context,
                      label: l10n.filterBusPendingChip,
                      count: pendingBusCount,
                      selected: _tripPendingBusOnly,
                      accent: AppDesign.amber,
                      onTap: () => setState(
                          () => _tripPendingBusOnly = !_tripPendingBusOnly),
                    ),
                  if (hasTripFilter) ...[
                    const SizedBox(width: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                      label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        _tripSearchCtrl.clear();
                        setState(() {
                          _tripSearchQuery = '';
                          _tripStatusFilter = 'all';
                          _tripDateFilter = 'all';
                          _tripPendingBusOnly = false;
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Expanded(
            child: filteredTrips.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppDesign.iconBadge(icon: Icons.route_outlined, color: _primaryColor, size: 56, iconSize: 28),
                        const SizedBox(height: 12),
                        Text(
                          _trips.isEmpty ? l10n.noTripsScheduledYet : l10n.noItemsMatchFilter,
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppDesign.inkMutedOf(context)),
                        ),
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 820 ? 2 : 1;
                      const spacing = 14.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return SingleChildScrollView(
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: filteredTrips.map((trip) {
                            final chipColor = switch (trip.status) {
                              TripStatus.live => AppDesign.emerald,
                              TripStatus.scheduled => _primaryColor,
                              TripStatus.completed => AppDesign.inkMutedOf(context),
                            };
                            final effDep = trip.effectiveDepartureTime();
                            final delayMin = trip.effectiveDelayMinutes();
                            final compactCard = cardWidth < 500;
                            final tripHeaderActions = Wrap(
                              spacing: 4,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (_buses.isNotEmpty)
                                  PopupMenuButton<Bus>(
                                    tooltip: l10n.assignBusQuickBtn,
                                    onSelected: (selectedBus) async {
                                      try {
                                        await FirestoreService.instance.assignTripBus(
                                          trip.id,
                                          tenantId: _tenantId,
                                          busId: selectedBus.id,
                                          busNumber: selectedBus.busNumber,
                                        );
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              backgroundColor: AppDesign.emerald,
                                              content: Text(
                                                l10n.busAssignedSnack(selectedBus.busNumber),
                                              ),
                                            ),
                                          );
                                        }
                                        _loadData();
                                      } catch (e) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text(l10n.failedUpdateStatus(e))),
                                          );
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => _buses
                                        .map((b) => PopupMenuItem(
                                              value: b,
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.directions_bus_rounded, size: 16),
                                                  const SizedBox(width: 8),
                                                  Text(b.busNumber),
                                                ],
                                              ),
                                            ))
                                        .toList(),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      margin: const EdgeInsets.only(right: 4),
                                      decoration: BoxDecoration(
                                        color: (trip.isBusPendingAssign
                                                ? AppDesign.amber
                                                : AppDesign.adaptiveAccent(context, _primaryColor))
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: (trip.isBusPendingAssign
                                                  ? AppDesign.amber
                                                  : AppDesign.adaptiveAccent(context, _primaryColor))
                                              .withValues(alpha: 0.42),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.directions_bus_filled_outlined,
                                            size: 14,
                                            color: trip.isBusPendingAssign
                                                ? AppDesign.adaptiveAccent(context, Colors.amber.shade800)
                                                : AppDesign.adaptiveAccent(context, _primaryColor),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            l10n.assignBusQuickBtn,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: trip.isBusPendingAssign
                                                  ? AppDesign.adaptiveAccent(context, Colors.amber.shade900)
                                                  : AppDesign.adaptiveAccent(context, _primaryColor),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                IconButton(
                                  tooltip: l10n.editTripTooltip,
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.edit_outlined, size: 18, color: AppDesign.adaptiveAccent(context, _primaryColor)),
                                  onPressed: () => _showScheduleTripDialog(initialTrip: trip),
                                ),
                                IconButton(
                                  tooltip: l10n.deleteTripTooltip,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                                  onPressed: () async {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: Text(l10n.deleteTripTitle),
                                        content: Text(l10n.removeTripBody(trip.id, _busNumber(trip.busId))),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                            onPressed: () => Navigator.pop(ctx, true),
                                            child: Text(l10n.delete),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm == true) {
                                      await FirestoreService.instance.deleteTrip(trip.id, tenantId: _tenantId);
                                      _loadData();
                                    }
                                  },
                                ),
                                PopupMenuButton<TripStatus>(
                                  tooltip: l10n.changeTripStatusTooltip,
                                  onSelected: (newStatus) async {
                                    try {
                                      await FirestoreService.instance.updateTripStatus(
                                        trip.id,
                                        newStatus,
                                        departedAt: newStatus == TripStatus.live ? DateTime.now() : null,
                                        completedAt: newStatus == TripStatus.completed ? DateTime.now() : null,
                                      );
                                      _loadData();
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(l10n.failedUpdateStatus(e))),
                                        );
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => TripStatus.values
                                      .map((s) => PopupMenuItem(
                                            value: s,
                                            child: Text(l10n.setTripStatusItem(s.name)),
                                          ))
                                      .toList(),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: chipColor.withValues(alpha: 0.11),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: chipColor.withValues(alpha: 0.28)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (trip.status == TripStatus.live) ...[
                                          AppDesign.liveDot(color: AppDesign.emerald, size: 6),
                                          const SizedBox(width: 5),
                                        ],
                                        Text(
                                          trip.status.name.toUpperCase(),
                                          style: TextStyle(color: chipColor, fontSize: 10.5, fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(Icons.arrow_drop_down, size: 15, color: chipColor),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );

                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: AppDesign.cardDecorationOf(
                                  context,
                                  radius: 20,
                                  borderColor: trip.status == TripStatus.live
                                      ? AppDesign.emerald.withValues(alpha: 0.45)
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Top Row: Route & Bus + Interactive Status Menu
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        AppDesign.iconBadge(
                                          icon: Icons.directions_bus_rounded,
                                          color: chipColor,
                                          size: 42,
                                          iconSize: 21,
                                          radius: 12,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _routeName(trip.routeId),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15,
                                                  color: AppDesign.inkOf(context),
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                l10n.busDotTripTitle(_busNumber(trip.busId), trip.id),
                                                style: TextStyle(
                                                  color: AppDesign.inkMutedOf(context),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!compactCard) ...[
                                          const SizedBox(width: 8),
                                          Flexible(
                                            fit: FlexFit.loose,
                                            child: tripHeaderActions,
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (compactCard) ...[
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: tripHeaderActions,
                                      ),
                                    ],
                                    const SizedBox(height: 14),
                                    // Dispatch Info Grid: Timing/Delay + Assigned Driver
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppDesign.surfaceSubtleOf(context),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: AppDesign.borderOf(context)),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: PopupMenuButton<int>(
                                              tooltip: l10n.updateDelayTooltip,
                                              onSelected: (delay) async {
                                                try {
                                                  await FirestoreService.instance.updateTripScheduleDelay(
                                                    trip.id,
                                                    delayMinutes: delay,
                                                  );
                                                  _loadData();
                                                } catch (e) {
                                                  if (mounted) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(content: Text(l10n.failedSetDelay(e))),
                                                    );
                                                  }
                                                }
                                              },
                                              itemBuilder: (_) => [
                                                PopupMenuItem(value: 0, child: Text(l10n.onTimeResetDelay)),
                                                PopupMenuItem(value: 15, child: Text(l10n.plusMinsLateOption(15))),
                                                PopupMenuItem(value: 30, child: Text(l10n.plusMinsLateOption(30))),
                                                PopupMenuItem(value: 45, child: Text(l10n.plusMinsLateOption(45))),
                                                PopupMenuItem(value: 60, child: Text(l10n.plusMinsLateOption(60))),
                                              ],
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    l10n.departureAndDelayUpper,
                                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppDesign.inkMutedOf(context), letterSpacing: 0.6),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    delayMin > 0
                                                        ? '${fmtClock(trip.startDateTime)} → ${fmtClock(effDep)}'
                                                        : fmtClock(trip.startDateTime),
                                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppDesign.inkOf(context)),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    trip.departedAt != null
                                                        ? (delayMin > 0 ? l10n.departedLateLabel(delayMin) : l10n.departedOnTimeLabel)
                                                        : (delayMin > 0 ? l10n.lateTapToEditLabel(delayMin) : l10n.onScheduleTapToDelayLabel),
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: delayMin > 0 ? Colors.deepOrange.shade600 : AppDesign.inkMutedOf(context),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Container(width: 1, height: 34, color: AppDesign.borderOf(context)),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  l10n.assignedDriverUpper,
                                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppDesign.inkMutedOf(context), letterSpacing: 0.6),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  _staffName(trip.driverId),
                                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppDesign.inkOf(context)),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  trip.conductorId.isNotEmpty
                                                      ? l10n.conductorValue(_staffName(trip.conductorId))
                                                      : l10n.noConductorAssigned,
                                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppDesign.inkMutedOf(context)),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    // Footer CTA: Morning Trip Memo + Track Live GPS
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.fact_check_outlined, size: 16),
                                          label: Text(l10n.tripMemoBtn, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                          onPressed: () {
                                            setState(() {
                                              _focusedMemoTripId = trip.id;
                                              _activeTabIndex = 6;
                                            });
                                          },
                                        ),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.summarize_outlined, size: 16),
                                          label: Text(l10n.zReportBtn, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                          onPressed: () => _exportManualZReport(trip),
                                        ),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.radar_rounded, size: 16),
                                          label: Text(l10n.trackLiveGpsBtn, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                          onPressed: () {
                                            setState(() {
                                              _focusedLiveTripId = trip.id;
                                              _activeTabIndex = 1;
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDriversTab() {
    final l10n = context.l10n;
    final allCrew = _staff
        .where((s) => s.role == UserRole.driver || s.role == UserRole.conductor)
        .toList();
    final driversCount = allCrew.where((s) => s.role == UserRole.driver).length;
    final conductorsCount = allCrew.where((s) => s.role == UserRole.conductor).length;
    final licenseAlertCount =
        allCrew.where((s) => s.isLicenseExpiringSoon(withinDays: 15)).length;
    final cq = _crewSearchQuery.trim().toLowerCase();

    final drivers = allCrew.where((s) {
      if (_crewFilterRole != null && s.role != _crewFilterRole) return false;
      if (_crewLicenseAlertOnly && !s.isLicenseExpiringSoon(withinDays: 15)) {
        return false;
      }
      if (cq.isNotEmpty) {
        final hay =
            '${s.name} ${s.phone} ${s.vehicleDetails ?? ""} ${s.licenseNumber ?? ""}'
                .toLowerCase();
        if (!hay.contains(cq)) return false;
      }
      return true;
    }).toList();
    final hasCrewFilter =
        cq.isNotEmpty || _crewFilterRole != null || _crewLicenseAlertOnly;

    return Container(
      width: double.infinity,
      decoration: AppDesign.cardDecorationOf(context, radius: 24, shadowColor: _primaryColor),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.agencyDriverManagement,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: AppDesign.inkOf(context),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      AppDesign.filterChipPill(
                        context,
                        label: l10n.allCrewChip(allCrew.length),
                        selected: _crewFilterRole == null && !_crewLicenseAlertOnly,
                        accent: _primaryColor,
                        onTap: () => setState(() {
                          _crewFilterRole = null;
                          _crewLicenseAlertOnly = false;
                        }),
                      ),
                      AppDesign.filterChipPill(
                        context,
                        label: l10n.driversChip(driversCount),
                        selected: _crewFilterRole == UserRole.driver,
                        accent: _primaryColor,
                        onTap: () => setState(() => _crewFilterRole =
                            _crewFilterRole == UserRole.driver ? null : UserRole.driver),
                      ),
                      AppDesign.filterChipPill(
                        context,
                        label: l10n.conductorsChip(conductorsCount),
                        selected: _crewFilterRole == UserRole.conductor,
                        accent: Colors.indigo,
                        onTap: () => setState(() => _crewFilterRole =
                            _crewFilterRole == UserRole.conductor ? null : UserRole.conductor),
                      ),
                      AppDesign.filterChipPill(
                        context,
                        label: l10n.filterLicenseIssueChip,
                        count: licenseAlertCount,
                        selected: _crewLicenseAlertOnly,
                        accent: AppDesign.coral,
                        icon: Icons.warning_amber_rounded,
                        onTap: () => setState(
                            () => _crewLicenseAlertOnly = !_crewLicenseAlertOnly),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, foregroundColor: Colors.white),
                icon: const Icon(Icons.person_add_rounded),
                label: Text(l10n.addNewDriverBtn),
                onPressed: _showAddDriverDialog,
              ),
            ],
          ),
          ),
          if (allCrew.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppDesign.filterSearchField(
                    context,
                    controller: _crewSearchCtrl,
                    query: _crewSearchQuery,
                    hintText: l10n.searchDriversCrewHint,
                    accent: _primaryColor,
                    onChanged: (v) => setState(() => _crewSearchQuery = v),
                  ),
                ),
                if (hasCrewFilter) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                    label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () {
                      _crewSearchCtrl.clear();
                      setState(() {
                        _crewSearchQuery = '';
                        _crewFilterRole = null;
                        _crewLicenseAlertOnly = false;
                      });
                    },
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 14),
          Expanded(
            child: drivers.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppDesign.iconBadge(icon: Icons.people_outline_rounded, color: _primaryColor, size: 56, iconSize: 28),
                        const SizedBox(height: 12),
                        Text(
                          allCrew.isEmpty ? l10n.noDriversAddedAgency : l10n.noItemsMatchFilter,
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppDesign.inkMutedOf(context)),
                        ),
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 1100
                          ? 3
                          : (constraints.maxWidth >= 680 ? 2 : 1);
                      const spacing = 14.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return SingleChildScrollView(
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: drivers.map((driver) {
                            final initials = driver.name.trim().isEmpty
                                ? 'DR'
                                : driver.name
                                    .trim()
                                    .split(RegExp(r'\s+'))
                                    .take(2)
                                    .map((p) => p[0].toUpperCase())
                                    .join();
                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: AppDesign.cardDecorationOf(context, radius: 20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: AppDesign.obsidian,
                                            borderRadius: BorderRadius.circular(13),
                                          ),
                                          child: Center(
                                            child: Text(
                                              initials,
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                driver.name,
                                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: AppDesign.inkOf(context)),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              AppDesign.statusBadge(
                                                label: driver.role == UserRole.conductor ? context.l10n.conductorUpper : context.l10n.driverUpper,
                                                color: driver.role == UserRole.conductor ? Colors.indigo : AppDesign.emerald,
                                              ),
                                              if (driver.isLicenseExpiringSoon()) ...[
                                                const SizedBox(height: 4),
                                                AppDesign.statusBadge(
                                                  label: driver.isLicenseExpired()
                                                      ? context.l10n.docExpiredBadge
                                                      : context.l10n.docExpiringSoonBadge,
                                                  color: driver.isLicenseExpired()
                                                      ? AppDesign.coral
                                                      : AppDesign.amber,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: context.l10n.editCrewTooltip,
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(Icons.edit_outlined, color: _primaryColor, size: 19),
                                          onPressed: () => _showAddDriverDialog(initialStaff: driver),
                                        ),
                                        IconButton(
                                          tooltip: context.l10n.removeCrewTooltip,
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                                          onPressed: () async {
                                            final l10n = context.l10n;
                                            final confirm = await showDialog<bool>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                title: Text(l10n.removeDriverTitle),
                                                content: Text(l10n.removeDriverConfirmBody),
                                                actions: [
                                                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
                                                  ElevatedButton(
                                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                                    onPressed: () => Navigator.pop(ctx, true),
                                                    child: Text(l10n.delete),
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
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppDesign.surfaceSubtleOf(context),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: AppDesign.borderOf(context)),
                                      ),
                                      child: Column(
                                        children: [
                                          _driverMetaRow(Icons.phone_outlined, context.l10n.mobileFieldLabel, driver.phone),
                                          const SizedBox(height: 6),
                                          _driverMetaRow(Icons.directions_bus_outlined, context.l10n.vehicleFieldLabel, driver.vehicleDetails ?? context.l10n.naLabel),
                                          const SizedBox(height: 6),
                                          _driverMetaRow(Icons.badge_outlined, context.l10n.licenseFieldLabel, driver.licenseNumber ?? context.l10n.naLabel),
                                          if (driver.email != null && driver.email!.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            _driverMetaRow(Icons.email_outlined, context.l10n.emailLabel, driver.email!),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _driverMetaRow(IconData icon, String label, String value) {
    final ink = AppDesign.inkOf(context);
    final muted = AppDesign.inkMutedOf(context);
    return Row(
      children: [
        Icon(icon, size: 15, color: muted),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '$label: ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: TextStyle(color: ink, fontSize: 12.2, fontWeight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  Widget _buildBranchesTab() {
    final l10n = context.l10n;
    final allBranches = _staff
        .where((s) => s.role == UserRole.branch)
        .toList();
    final cities = allBranches
        .map((b) => (b.branchCity ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (_branchCityFilter != null && !cities.contains(_branchCityFilter)) {
      _branchCityFilter = null;
    }

    final branchIds = allBranches.map((b) => b.uid).toSet();
    final allBranchTickets = _recentTickets
        .where((t) => !t.isCancelled && branchIds.contains(t.branchId))
        .toList();
    final totalBranchRevenue = allBranchTickets.fold<double>(
      0,
      (sum, t) => sum + t.effectiveTotalFare,
    );

    final bq = _branchSearchQuery.trim().toLowerCase();
    final branches = allBranches.where((b) {
      if (_branchCityFilter != null &&
          (b.branchCity ?? '').trim() != _branchCityFilter) {
        return false;
      }
      if (bq.isNotEmpty) {
        final hay =
            '${b.branchName ?? ""} ${b.branchCity ?? ""} ${b.name} ${b.phone} ${b.email ?? ""}'
                .toLowerCase();
        if (!hay.contains(bq)) return false;
      }
      return true;
    }).toList();
    final hasFilter = bq.isNotEmpty || _branchCityFilter != null;

    Widget buildFeatureShowcaseCard({
      required IconData icon,
      required Color color,
      required String title,
      required String desc,
    }) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: AppDesign.cardDecorationOf(context, radius: 20, shadowColor: color),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppDesign.glowingIconBox(
              icon: icon,
              color: color,
              size: 44,
              iconSize: 21,
              radius: 13,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppDesign.inkOf(context),
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              desc,
              style: TextStyle(
                fontSize: 12.2,
                height: 1.45,
                color: AppDesign.inkMutedOf(context),
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Obsidian Aurora Executive Hero Header
          Container(
            decoration: AppDesign.obsidianHeroDecoration(
              accent: _primaryColor,
              borderRadius: BorderRadius.circular(24),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  AppDesign.heroBlendArtwork(
                    assetPath: 'assets/images/branch_office_hero.jpg',
                    width: 380,
                    opacity: 0.36,
                  ),
                  Positioned(
                    right: -24,
                    top: -24,
                    child: AppDesign.ambientOrb(
                      color: _primaryColor,
                      size: 160,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 14,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppDesign.glowingIconBox(
                              icon: Icons.apartment_rounded,
                              color: _primaryColor,
                              size: 52,
                              iconSize: 25,
                              radius: 15,
                            ),
                            const SizedBox(width: 14),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppDesign.premiumPageTitle(
                                    context,
                                    l10n.agencyBranchesManagement,
                                    accent: _primaryColor,
                                    fontSize: 21,
                                    onDarkSurface: true,
                                    showAccentBar: false,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.newBranchSubtitle,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.76),
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      AppDesign.statusBadge(
                                        label: l10n.branchesHeroStats(
                                          allBranches.length,
                                          allBranchTickets.length,
                                          '₹${totalBranchRevenue.toStringAsFixed(0)}',
                                        ),
                                        color: const Color(0xFF7DD3FC),
                                        backgroundColor: const Color(0xFF0EA5E9).withValues(alpha: 0.22),
                                      ),
                                      AppDesign.statusBadge(
                                        label: '${l10n.mainOfficeLabel} • ${cities.length} ${cities.length == 1 ? "City" : "Cities"}',
                                        color: const Color(0xFF6EE7B7),
                                        backgroundColor: AppDesign.emerald.withValues(alpha: 0.22),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.add_business_rounded, size: 19),
                          label: Text(
                            l10n.addNewBranchBtn,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          onPressed: () => _showAddBranchDialog(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. City Filters + Search Toolbar Card
          Container(
            decoration: AppDesign.cardDecorationOf(
              context,
              radius: 20,
              shadowColor: _primaryColor,
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppDesign.filterChipPill(
                      context,
                      label: l10n.allOfficesChip,
                      count: allBranches.length,
                      selected: _branchCityFilter == null,
                      accent: _primaryColor,
                      onTap: () => setState(() => _branchCityFilter = null),
                    ),
                    for (final city in cities)
                      AppDesign.filterChipPill(
                        context,
                        label: city,
                        count: allBranches
                            .where((b) => (b.branchCity ?? '').trim() == city)
                            .length,
                        selected: _branchCityFilter == city,
                        accent: const Color(0xFF0EA5E9),
                        icon: Icons.location_city_rounded,
                        onTap: () => setState(() => _branchCityFilter =
                            _branchCityFilter == city ? null : city),
                      ),
                  ],
                ),
                if (allBranches.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppDesign.filterSearchField(
                          context,
                          controller: _branchSearchCtrl,
                          query: _branchSearchQuery,
                          hintText: l10n.searchBranchesHint,
                          accent: _primaryColor,
                          onChanged: (v) => setState(() => _branchSearchQuery = v),
                        ),
                      ),
                      if (hasFilter) ...[
                        const SizedBox(width: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                          icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                          label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                          onPressed: () {
                            _branchSearchCtrl.clear();
                            setState(() {
                              _branchSearchQuery = '';
                              _branchCityFilter = null;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. Branch Grid or Rich Architectural Bento Showcase when Empty
          if (branches.isEmpty) ...[
            if (allBranches.isEmpty) ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final cols = w >= 920 ? 3 : (w >= 580 ? 2 : 1);
                  const gap = 14.0;
                  final itemW = (w - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      SizedBox(
                        width: itemW,
                        child: buildFeatureShowcaseCard(
                          icon: Icons.event_seat_rounded,
                          color: _primaryColor,
                          title: l10n.branchFeatureSharedTitle,
                          desc: l10n.branchFeatureSharedDesc,
                        ),
                      ),
                      SizedBox(
                        width: itemW,
                        child: buildFeatureShowcaseCard(
                          icon: Icons.verified_user_rounded,
                          color: AppDesign.emerald,
                          title: l10n.branchFeatureGuardTitle,
                          desc: l10n.branchFeatureGuardDesc,
                        ),
                      ),
                      SizedBox(
                        width: itemW,
                        child: buildFeatureShowcaseCard(
                          icon: Icons.assessment_rounded,
                          color: const Color(0xFF0EA5E9),
                          title: l10n.branchFeatureLedgerTitle,
                          desc: l10n.branchFeatureLedgerDesc,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
            Container(
              decoration: AppDesign.cardDecorationOf(context, radius: 22),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppDesign.glowingIconBox(
                    icon: Icons.apartment_rounded,
                    color: _primaryColor,
                    size: 62,
                    iconSize: 30,
                    radius: 18,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    allBranches.isEmpty
                        ? l10n.noBranchesAddedAgency
                        : l10n.noItemsMatchFilter,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: AppDesign.inkMutedOf(context),
                    ),
                  ),
                  if (allBranches.isEmpty) ...[
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.add_business_rounded, size: 18),
                      label: Text(
                        l10n.addNewBranchBtn,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onPressed: () => _showAddBranchDialog(),
                    ),
                  ],
                ],
              ),
            ),
          ] else
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 1100
                    ? 3
                    : (constraints.maxWidth >= 680 ? 2 : 1);
                const spacing = 14.0;
                final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: branches.map((branch) {
                    final officeTitle =
                        (branch.branchName ?? '').trim().isNotEmpty
                            ? branch.branchName!.trim()
                            : branch.name;
                    final cityTitle = (branch.branchCity ?? '').trim();
                    final branchTickets = _recentTickets
                        .where((t) => !t.isCancelled && t.branchId == branch.uid)
                        .toList();
                    final branchRevenue = branchTickets.fold<double>(
                      0,
                      (sum, t) => sum + t.effectiveTotalFare,
                    );

                    return SizedBox(
                      width: cardWidth,
                      child: Container(
                        decoration: AppDesign.cardDecorationOf(
                          context,
                          radius: 22,
                          shadowColor: _primaryColor,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.fromLTRB(16, 15, 10, 14),
                              decoration: BoxDecoration(
                                gradient: AppDesign.heroGradient(_primaryColor),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(21),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.apartment_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          officeTitle,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 15.5,
                                            color: Colors.white,
                                            letterSpacing: -0.2,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            AppDesign.statusBadge(
                                              label: l10n.branchOfficeUpper,
                                              color: Colors.white,
                                              backgroundColor: Colors.white.withValues(alpha: 0.18),
                                            ),
                                            if (cityTitle.isNotEmpty)
                                              AppDesign.statusBadge(
                                                label: cityTitle,
                                                color: const Color(0xFF6EE7B7),
                                                backgroundColor: AppDesign.emerald.withValues(alpha: 0.24),
                                              ),
                                            AppDesign.statusBadge(
                                              label: '${branch.commissionPercent.toStringAsFixed(branch.commissionPercent == branch.commissionPercent.roundToDouble() ? 0 : 1)}% Comm.',
                                              color: const Color(0xFFFDE68A),
                                              backgroundColor: Colors.amber.withValues(alpha: 0.22),
                                            ),
                                            AppDesign.statusBadge(
                                              label: '${branch.charterCommissionPercent.toStringAsFixed(branch.charterCommissionPercent == branch.charterCommissionPercent.roundToDouble() ? 0 : 1)}% Tour',
                                              color: const Color(0xFF7DD3FC),
                                              backgroundColor: const Color(0xFF0EA5E9).withValues(alpha: 0.22),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.editBranchTitle,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 19),
                                    onPressed: () => _showAddBranchDialog(initialBranch: branch),
                                  ),
                                  IconButton(
                                    tooltip: l10n.delete,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFCA5A5), size: 20),
                                    onPressed: () async {
                                      final confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: Text(l10n.deleteBranchTitle(officeTitle)),
                                          content: Text(l10n.removeDriverConfirmBody),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(ctx, false),
                                              child: Text(l10n.cancel),
                                            ),
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.red,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () => Navigator.pop(ctx, true),
                                              child: Text(l10n.delete),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirm == true) {
                                        await FirestoreService.instance.deleteStaff(branch.uid);
                                        _loadData();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(15),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppDesign.surfaceSubtleOf(context),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppDesign.borderOf(context)),
                                ),
                                child: Column(
                                  children: [
                                    _driverMetaRow(Icons.person_outline_rounded, l10n.branchManagerShort, branch.name),
                                    const SizedBox(height: 6),
                                    _driverMetaRow(Icons.phone_outlined, l10n.mobileFieldLabel, branch.phone),
                                    if (branch.email != null && branch.email!.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      _driverMetaRow(Icons.email_outlined, l10n.emailLabel, branch.email!),
                                    ],
                                    const SizedBox(height: 6),
                                    _driverMetaRow(
                                      Icons.confirmation_number_outlined,
                                      l10n.branchBookingsShort,
                                      '${branchTickets.length} • ₹${branchRevenue.toStringAsFixed(0)}',
                                    ),
                                    const SizedBox(height: 6),
                                    _driverMetaRow(
                                      Icons.percent_rounded,
                                      l10n.earnedCommShort,
                                      '${branch.commissionPercent.toStringAsFixed(branch.commissionPercent == branch.commissionPercent.roundToDouble() ? 0 : 1)}% • ₹${branchTickets.fold<double>(0, (s, t) => s + t.agentCommission).toStringAsFixed(0)}',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  void _showAddBranchDialog({UserStaff? initialBranch}) {
    final isEdit = initialBranch != null;
    final officeNameCtrl = TextEditingController(
      text: initialBranch?.branchName ?? '',
    );
    final cityCtrl = TextEditingController(
      text: initialBranch?.branchCity ?? '',
    );
    final managerCtrl = TextEditingController(
      text: initialBranch?.name ?? '',
    );
    final phoneCtrl = TextEditingController(
      text: initialBranch?.phone ?? '',
    );
    final emailCtrl = TextEditingController(
      text: initialBranch?.email ?? '',
    );
    final commissionCtrl = TextEditingController(
      text: (initialBranch?.commissionPercent ?? 10)
          .toStringAsFixed(
            (initialBranch?.commissionPercent ?? 10) ==
                    (initialBranch?.commissionPercent ?? 10).roundToDouble()
                ? 0
                : 1,
          ),
    );
    final charterCommissionCtrl = TextEditingController(
      text: (initialBranch?.charterCommissionPercent ?? 10)
          .toStringAsFixed(
            (initialBranch?.charterCommissionPercent ?? 10) ==
                    (initialBranch?.charterCommissionPercent ?? 10).roundToDouble()
                ? 0
                : 1,
          ),
    );
    final passwordCtrl = TextEditingController(text: '123456');
    var obscurePin = false;
    var saving = false;
    String? dialogError;

    Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = ctx.l10n;
            final adaptiveAccent = AppDesign.adaptiveAccent(ctx, _primaryColor);
            final previewOffice = officeNameCtrl.text.trim().isNotEmpty
                ? officeNameCtrl.text.trim()
                : 'Varachha Office';
            final previewCity = cityCtrl.text.trim().isNotEmpty
                ? cityCtrl.text.trim()
                : 'Surat';
            final previewManager = managerCtrl.text.trim().isNotEmpty
                ? managerCtrl.text.trim()
                : previewOffice;
            final previewPhone = phoneCtrl.text.trim().isNotEmpty
                ? phoneCtrl.text.trim()
                : '98XXXXXXXX';
            final previewCommPct =
                (double.tryParse(commissionCtrl.text.trim()) ?? 0.0)
                    .clamp(0.0, 50.0);
            final previewCharterPct =
                (double.tryParse(charterCommissionCtrl.text.trim()) ?? 0.0)
                    .clamp(0.0, 50.0);

            return PremiumFormScreen(
              title: isEdit ? l10n.editBranchTitle : l10n.newBranchTitle,
              subtitle: l10n.newBranchSubtitle,
              badgeLabel: isEdit ? l10n.editBranchBadge : l10n.newBranchBadge,
              icon: Icons.apartment_rounded,
              accentColor: _primaryColor,
              maxWidth: 1040,
              submitLabel: isEdit ? l10n.saveChangesBtn : l10n.saveBranchBtn,
              isSubmitting: saving,
              errorText: dialogError,
              onSubmit: () async {
                final office = officeNameCtrl.text.trim();
                final city = cityCtrl.text.trim();
                final phone = phoneCtrl.text.trim();
                final manager = managerCtrl.text.trim();
                if (office.isEmpty || city.isEmpty || phone.isEmpty) {
                  setDialogState(() => dialogError = l10n.requiredFieldsError);
                  return;
                }
                if (!isEdit && passwordCtrl.text.trim().length < 6) {
                  setDialogState(() => dialogError = l10n.passwordMin6Error);
                  return;
                }
                setDialogState(() {
                  saving = true;
                  dialogError = null;
                });
                try {
                  final effectiveManager = manager.isNotEmpty ? manager : office;
                  final commPct =
                      (double.tryParse(commissionCtrl.text.trim()) ?? 0.0)
                          .clamp(0.0, 50.0);
                  final charterCommPct =
                      (double.tryParse(charterCommissionCtrl.text.trim()) ?? 0.0)
                          .clamp(0.0, 50.0);
                  if (isEdit) {
                    final updated = initialBranch.copyWith(
                      name: effectiveManager,
                      phone: phone,
                      email: emailCtrl.text.trim(),
                      branchName: office,
                      branchCity: city,
                      commissionPercent: commPct,
                      charterCommissionPercent: charterCommPct,
                      role: UserRole.branch,
                    );
                    await FirestoreService.instance.updateStaffProfile(updated);
                  } else {
                    final branchId = 'BR${DateTime.now().millisecondsSinceEpoch % 100000}';
                    final branchStaff = UserStaff(
                      uid: branchId,
                      name: effectiveManager,
                      phone: phone,
                      role: UserRole.branch,
                      tenantId: _tenantId,
                      email: emailCtrl.text.trim(),
                      status: 'approved',
                      branchName: office,
                      branchCity: city,
                      commissionPercent: commPct,
                      charterCommissionPercent: charterCommPct,
                    );
                    await FirestoreService.instance.saveStaffWithPin(
                      branchStaff,
                      passwordCtrl.text.trim(),
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadData();
                } catch (e) {
                  setDialogState(() {
                    saving = false;
                    dialogError = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final splitDesktop = constraints.maxWidth >= 760;
                  final paired = constraints.maxWidth >= 480;

                  final officeField = TextField(
                    controller: officeNameCtrl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.branchOfficeNameReq,
                      prefixIcon: Icons.apartment_rounded,
                      accent: _primaryColor,
                    ),
                  );
                  final cityField = TextField(
                    controller: cityCtrl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.branchCityReq,
                      prefixIcon: Icons.location_city_rounded,
                      accent: _primaryColor,
                    ),
                  );
                  final managerField = TextField(
                    controller: managerCtrl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.branchManagerNameOpt,
                      prefixIcon: Icons.person_outline_rounded,
                      accent: _primaryColor,
                    ),
                  );
                  final phoneField = TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.phoneReq,
                      prefixIcon: Icons.phone_outlined,
                      accent: _primaryColor,
                    ),
                  );
                  final emailField = TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.emailOpt,
                      prefixIcon: Icons.email_outlined,
                      accent: _primaryColor,
                    ),
                  );
                  final commissionField = TextField(
                    controller: commissionCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.branchCommissionPctLabel,
                      hint: '0 - 50%',
                      prefixIcon: Icons.percent_rounded,
                      accent: AppDesign.emerald,
                    ),
                  );
                  final charterCommissionField = TextField(
                    controller: charterCommissionCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.branchTourCommPctLabel,
                      hint: '0 - 50%',
                      prefixIcon: Icons.tour_rounded,
                      accent: const Color(0xFF0EA5E9),
                    ),
                  );
                  final passwordField = TextField(
                    controller: passwordCtrl,
                    obscureText: obscurePin,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.pinPasswordReq6,
                      prefixIcon: Icons.lock_outline_rounded,
                      accent: _primaryColor,
                    ).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscurePin
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18,
                          color: adaptiveAccent,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscurePin = !obscurePin),
                      ),
                    ),
                  );

                  final leftFormSections = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PremiumFormSection(
                        title: l10n.officeIdentitySection,
                        icon: Icons.apartment_rounded,
                        accent: _primaryColor,
                        children: [
                          if (paired) ...[
                            Row(
                              children: [
                                Expanded(child: officeField),
                                const SizedBox(width: 12),
                                Expanded(child: cityField),
                              ],
                            ),
                            const SizedBox(height: 12),
                            managerField,
                          ] else ...[
                            officeField,
                            const SizedBox(height: 12),
                            cityField,
                            const SizedBox(height: 12),
                            managerField,
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      PremiumFormSection(
                        title: l10n.counterCredentialsSection,
                        icon: Icons.vpn_key_outlined,
                        accent: AppDesign.emerald,
                        children: [
                          if (paired) ...[
                            Row(
                              children: [
                                Expanded(child: phoneField),
                                const SizedBox(width: 12),
                                Expanded(child: emailField),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: commissionField),
                                const SizedBox(width: 12),
                                Expanded(child: charterCommissionField),
                              ],
                            ),
                            if (!isEdit) ...[
                              const SizedBox(height: 12),
                              passwordField,
                            ],
                          ] else ...[
                            phoneField,
                            const SizedBox(height: 12),
                            emailField,
                            const SizedBox(height: 12),
                            commissionField,
                            const SizedBox(height: 12),
                            charterCommissionField,
                            if (!isEdit) ...[
                              const SizedBox(height: 12),
                              passwordField,
                            ],
                          ],
                        ],
                      ),
                    ],
                  );

                  final livePreviewCard = PremiumFormSection(
                    title: l10n.liveBranchPreviewUpper,
                    icon: Icons.verified_user_outlined,
                    accent: const Color(0xFF0EA5E9),
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: adaptiveAccent.withValues(alpha: 0.35),
                          ),
                          color: AppDesign.surfaceSubtleOf(ctx),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(17),
                              ),
                              child: Container(
                                decoration: AppDesign.obsidianHeroDecoration(
                                  accent: _primaryColor,
                                  borderRadius: BorderRadius.zero,
                                ),
                                child: Stack(
                                  children: [
                                    AppDesign.heroBlendArtwork(
                                      assetPath: 'assets/images/branch_office_hero.jpg',
                                      width: 240,
                                      opacity: 0.42,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              AppDesign.statusBadge(
                                                label: '${l10n.branchOfficeUpper} • $previewCity',
                                                color: const Color(0xFF7DD3FC),
                                                backgroundColor: const Color(0xFF0EA5E9).withValues(alpha: 0.24),
                                              ),
                                              AppDesign.statusBadge(
                                                label: '${previewCommPct.toStringAsFixed(previewCommPct == previewCommPct.roundToDouble() ? 0 : 1)}% Comm.',
                                                color: const Color(0xFF6EE7B7),
                                                backgroundColor: AppDesign.emerald.withValues(alpha: 0.24),
                                              ),
                                              AppDesign.statusBadge(
                                                label: '${previewCharterPct.toStringAsFixed(previewCharterPct == previewCharterPct.roundToDouble() ? 0 : 1)}% Tour',
                                                color: const Color(0xFFFDE68A),
                                                backgroundColor: Colors.amber.withValues(alpha: 0.22),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            previewOffice,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: -0.3,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '$previewManager • $previewPhone',
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.8),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 10),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.14),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.local_offer_outlined,
                                                  size: 13,
                                                  color: Colors.white,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    l10n.autoTaggedBranchBadge(previewOffice),
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.branchAccessScopeTitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppDesign.inkOf(ctx),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  for (final item in [
                                    (Icons.check_circle_rounded, AppDesign.emerald, l10n.branchPermBooking),
                                    (Icons.check_circle_rounded, AppDesign.emerald, l10n.branchPermMemo),
                                    (Icons.check_circle_rounded, AppDesign.emerald, l10n.branchPermRadar),
                                    (Icons.lock_outline_rounded, AppDesign.coral, l10n.branchPermNoFareChange),
                                  ]) ...[
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 7),
                                      child: Row(
                                        children: [
                                          Icon(item.$1, size: 15, color: item.$2),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              item.$3,
                                              style: TextStyle(
                                                fontSize: 11.8,
                                                fontWeight: FontWeight.w600,
                                                color: AppDesign.inkOf(ctx),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  if (splitDesktop) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: leftFormSections),
                        const SizedBox(width: 16),
                        Expanded(flex: 5, child: livePreviewCard),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      leftFormSections,
                      const SizedBox(height: 16),
                      livePreviewCard,
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    final l10n = context.l10n;
    _initProfileFields();
    if (_agencyTenant == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final previewAccent = TenantThemeLoader.hexToColor(_profileColorHex);

    Future<void> saveProfile() async {
      final nextPolicy = CancellationPolicy(
        hours24PlusFeePct:
            (int.tryParse(_policy24PlusCtrl.text.trim()) ?? 10).clamp(0, 100),
        hours12To24FeePct:
            (int.tryParse(_policy12To24Ctrl.text.trim()) ?? 25).clamp(0, 100),
        hours4To12FeePct:
            (int.tryParse(_policy4To12Ctrl.text.trim()) ?? 50).clamp(0, 100),
        under4HoursFeePct:
            (int.tryParse(_policyUnder4Ctrl.text.trim()) ?? 100).clamp(0, 100),
        rescheduleFee:
            (double.tryParse(_policyReschedFeeCtrl.text.trim()) ?? 50)
                .clamp(0.0, 5000.0),
        minRescheduleHours:
            (int.tryParse(_policyMinHoursCtrl.text.trim()) ?? 4).clamp(0, 72),
        allowPassengerRequests: _allowPassengerRequests,
      );
      final rawLogo = _profileLogoUrlCtrl.text.trim();
      if (rawLogo.isNotEmpty && !BusImageService.isSupportedLogoUrl(rawLogo)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade700,
              content: Text(l10n.invalidLogoUrlError),
            ),
          );
        }
        return;
      }

      final updated = _agencyTenant!.copyWith(
        name: _profileNameCtrl.text.trim(),
        ownerName: _profileOwnerCtrl.text.trim(),
        email: _profileEmailCtrl.text.trim(),
        phone: _profilePhoneCtrl.text.trim(),
        nightEmergencyPhone: _profileNightPhoneCtrl.text.trim(),
        backupHelplinePhone: _profileBackupPhoneCtrl.text.trim(),
        businessLicenseNo: _profileLicenseCtrl.text.trim(),
        logoUrl: rawLogo.isEmpty ? null : rawLogo,
        clearLogoUrl: rawLogo.isEmpty,
        themeColorHex: _profileColorHex,
        cancellationPolicy: nextPolicy,
      );

      await FirestoreService.instance.saveTenant(updated);
      await ZReportAutoSaveService.instance.saveSettings(
        _tenantId,
        enabled: _zReportAutoSave,
        directoryPath: _zReportDirCtrl.text.trim(),
      );

      if (mounted) {
        setState(() {
          _agencyTenant = updated;
        });

        context.read<ThemeBloc>().add(ThemeLoadTenant(
          color: previewAccent,
          logoUrl: updated.logoUrl,
          tenantName: updated.name,
        ));

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.profileSavedSnack)),
        );
      }
    }

    final nameField = TextField(
      controller: _profileNameCtrl,
      onChanged: (_) => setState(() {}),
      decoration: premiumInputDecoration(
        context,
        label: l10n.agencyNameLabel,
        prefixIcon: Icons.storefront_outlined,
        accent: _primaryColor,
      ),
    );
    final ownerField = TextField(
      controller: _profileOwnerCtrl,
      decoration: premiumInputDecoration(
        context,
        label: l10n.ownerNameLabel,
        prefixIcon: Icons.person_outline_rounded,
        accent: _primaryColor,
      ),
    );
    final phoneField = TextField(
      controller: _profilePhoneCtrl,
      keyboardType: TextInputType.phone,
      decoration: premiumInputDecoration(
        context,
        label: l10n.contactPhoneLabel,
        prefixIcon: Icons.phone_outlined,
        accent: _primaryColor,
      ),
    );
    final emailField = TextField(
      controller: _profileEmailCtrl,
      keyboardType: TextInputType.emailAddress,
      decoration: premiumInputDecoration(
        context,
        label: l10n.emailLabel,
        prefixIcon: Icons.email_outlined,
        accent: _primaryColor,
      ),
    );
    final nightPhoneField = TextField(
      controller: _profileNightPhoneCtrl,
      keyboardType: TextInputType.phone,
      decoration: premiumInputDecoration(
        context,
        label: l10n.nightEmergencyPhoneLabel,
        hint: l10n.nightEmergencyPhoneHint,
        prefixIcon: Icons.sos_rounded,
        accent: const Color(0xFFDC2626),
      ),
    );
    final backupPhoneField = TextField(
      controller: _profileBackupPhoneCtrl,
      keyboardType: TextInputType.phone,
      decoration: premiumInputDecoration(
        context,
        label: l10n.backupHelplinePhoneLabel,
        prefixIcon: Icons.support_agent_rounded,
        accent: const Color(0xFFDC2626),
      ),
    );
    final licenseField = TextField(
      controller: _profileLicenseCtrl,
      decoration: premiumInputDecoration(
        context,
        label: l10n.businessLicenseLabel,
        prefixIcon: Icons.verified_outlined,
        accent: _primaryColor,
      ),
    );
    final currentLogoUrl = _profileLogoUrlCtrl.text.trim();
    final logoField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (currentLogoUrl.isNotEmpty) ...[
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppDesign.borderOf(context)),
                ),
                child: BusPhotoImage(
                  imageUrl: currentLogoUrl,
                  width: 48,
                  height: 48,
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: TextField(
                controller: _profileLogoUrlCtrl,
                onChanged: (_) => setState(() {}),
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.agencyLogoUrlOptLabel,
                  hint: 'https://...',
                  prefixIcon: Icons.image_outlined,
                  accent: _primaryColor,
                ).copyWith(
                  suffixIcon: currentLogoUrl.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l10n.clearAllBtn,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppDesign.inkMutedOf(context),
                          ),
                          onPressed: () {
                            _profileLogoUrlCtrl.clear();
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _primaryColor.withValues(alpha: 0.78),
                  disabledForegroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                onPressed: _uploadingAgencyLogo
                    ? null
                    : () async {
                        setState(() => _uploadingAgencyLogo = true);
                        try {
                          final picked =
                              await BusImageService.pickAndCompressAgencyLogo(
                            source: ImageSource.gallery,
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _profileLogoUrlCtrl.text = picked.dataUrl;
                            });
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          }
                        } finally {
                          if (mounted) {
                            setState(() => _uploadingAgencyLogo = false);
                          }
                        }
                      },
                icon: _uploadingAgencyLogo
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.upload_rounded, size: 18),
                label: Text(
                  l10n.uploadLogoBtn,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l10n.logoUploadHintZeroQuota,
          style: TextStyle(
            fontSize: 11,
            color: AppDesign.inkMutedOf(context),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    final saveBtn = AppDesign.primaryButton(
      label: l10n.saveProfileThemeBtn,
      color: _primaryColor,
      icon: Icons.check_circle_outline_rounded,
      onPressed: saveProfile,
    );

    return SingleChildScrollView(
      child: SizedBox(
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;
            final isPairedFields = constraints.maxWidth >= 560;
            final dark = AppDesign.isDark(context);
            final liveAgencyName = _profileNameCtrl.text.trim().isEmpty
                ? _agencyTenant!.name
                : _profileNameCtrl.text.trim();
            final adaptivePreview = AppDesign.adaptiveAccent(context, previewAccent);

            final identitySection = PremiumFormSection(
              title: l10n.businessIdentitySection,
              icon: Icons.storefront_rounded,
              accent: _primaryColor,
              children: [
                if (isPairedFields) ...[
                  Row(
                    children: [
                      Expanded(child: nameField),
                      const SizedBox(width: 14),
                      Expanded(child: ownerField),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: phoneField),
                      const SizedBox(width: 14),
                      Expanded(child: emailField),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: licenseField),
                      const SizedBox(width: 14),
                      Expanded(child: logoField),
                    ],
                  ),
                ] else ...[
                  nameField,
                  const SizedBox(height: 12),
                  ownerField,
                  const SizedBox(height: 12),
                  phoneField,
                  const SizedBox(height: 12),
                  emailField,
                  const SizedBox(height: 12),
                  licenseField,
                  const SizedBox(height: 12),
                  logoField,
                ],
              ],
            );

            final safetySection = PremiumFormSection(
              title: l10n.nightEmergencySectionTitle,
              icon: Icons.sos_rounded,
              accent: const Color(0xFFDC2626),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626).withValues(alpha: dark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: const Color(0xFFDC2626).withValues(alpha: dark ? 0.36 : 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.nights_stay_rounded,
                        size: 18,
                        color: AppDesign.adaptiveAccent(context, const Color(0xFFDC2626)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.nightEmergencyHintBanner,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppDesign.inkOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (isPairedFields)
                  Row(
                    children: [
                      Expanded(child: nightPhoneField),
                      const SizedBox(width: 14),
                      Expanded(child: backupPhoneField),
                    ],
                  )
                else ...[
                  nightPhoneField,
                  const SizedBox(height: 12),
                  backupPhoneField,
                ],
              ],
            );

            final policyAndZReportSection = PremiumFormSection(
              title: l10n.cancellationPolicySectionTitle,
              icon: Icons.policy_outlined,
              accent: _primaryColor,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _policy24PlusCtrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.tier24PlusFieldLabel,
                          prefixIcon: Icons.percent_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _policy12To24Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.tier12To24FieldLabel,
                          prefixIcon: Icons.percent_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _policy4To12Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.tier4To12FieldLabel,
                          prefixIcon: Icons.percent_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _policyUnder4Ctrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.tierUnder4FieldLabel,
                          prefixIcon: Icons.percent_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _policyReschedFeeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.policyRescheduleFeeLabel,
                          prefixIcon: Icons.currency_rupee_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _policyMinHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.policyMinHoursLabel,
                          prefixIcon: Icons.schedule_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppDesign.borderOf(context)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(
                      () => _allowPassengerRequests = !_allowPassengerRequests,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.allowPassengerRequestsToggle,
                            style: TextStyle(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w700,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                        ),
                        Switch.adaptive(
                          value: _allowPassengerRequests,
                          onChanged: (v) =>
                              setState(() => _allowPassengerRequests = v),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.zReportSectionTitle.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: AppDesign.adaptiveAccent(context, _primaryColor),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppDesign.borderOf(context)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      final next = !_zReportAutoSave;
                      setState(() => _zReportAutoSave = next);
                      unawaited(
                        ZReportAutoSaveService.instance.saveSettings(
                          _tenantId,
                          enabled: next,
                          directoryPath: _zReportDirCtrl.text.trim(),
                        ),
                      );
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.zReportAutoSaveToggle,
                            style: TextStyle(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w700,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                        ),
                        Switch.adaptive(
                          value: _zReportAutoSave,
                          onChanged: (v) {
                            setState(() => _zReportAutoSave = v);
                            unawaited(
                              ZReportAutoSaveService.instance.saveSettings(
                                _tenantId,
                                enabled: v,
                                directoryPath: _zReportDirCtrl.text.trim(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _zReportDirCtrl,
                        decoration: premiumInputDecoration(
                          context,
                          label: l10n.zReportFolderPathLabel,
                          hint: l10n.zReportFolderPathHint,
                          prefixIcon: Icons.folder_open_rounded,
                          accent: _primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.drive_folder_upload_rounded, size: 18),
                        label: Text(l10n.browseFolderBtn),
                        onPressed: () async {
                          final picked = await ZReportAutoSaveService.instance
                              .pickDirectoryPath(
                            initialDirectory: _zReportDirCtrl.text.trim(),
                          );
                          if (picked != null && picked.isNotEmpty && mounted) {
                            setState(() => _zReportDirCtrl.text = picked);
                            await ZReportAutoSaveService.instance.saveSettings(
                              _tenantId,
                              enabled: _zReportAutoSave,
                              directoryPath: picked,
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppDesign.borderOf(context)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: AppDesign.adaptiveAccent(context, _primaryColor)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.zReportInfoNote,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.35,
                            color: AppDesign.inkMutedOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            final identityColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identitySection,
                const SizedBox(height: 16),
                safetySection,
                const SizedBox(height: 16),
                policyAndZReportSection,
              ],
            );

            final brandingAndPreviewCard = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PremiumFormSection(
                  title: l10n.brandingThemeColorSection,
                  icon: Icons.palette_outlined,
                  accent: previewAccent,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: const [
                        ('#3F51B5', 'Indigo'),
                        ('#009688', 'Teal'),
                        ('#E91E63', 'Pink'),
                        ('#FF5722', 'Orange'),
                        ('#4CAF50', 'Green'),
                        ('#2196F3', 'Blue'),
                        ('#9C27B0', 'Purple'),
                      ].map((entry) {
                        final hex = entry.$1;
                        final color = TenantThemeLoader.hexToColor(hex);
                        final selected = _profileColorHex.toUpperCase() == hex;
                        return Tooltip(
                          message: l10n.themeColorLabel(entry.$2),
                          child: GestureDetector(
                            onTap: () => setState(() => _profileColorHex = hex),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected ? AppDesign.inkOf(context) : Colors.white,
                                  width: selected ? 3 : 2,
                                ),
                                boxShadow: selected
                                    ? [
                                        BoxShadow(
                                          color: color.withValues(alpha: 0.45),
                                          blurRadius: 12,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: selected
                                  ? const Icon(Icons.check, size: 19, color: Colors.white)
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    // Perforated Luxury Passenger Pass Mini-Preview
                    Container(
                      decoration: BoxDecoration(
                        color: AppDesign.surfaceSubtleOf(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: adaptivePreview.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: AppDesign.heroGradient(previewAccent),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.livePassengerTicketPreviewUpper,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                    color: Colors.white.withValues(alpha: 0.8),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    if (currentLogoUrl.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: BusPhotoImage(
                                          imageUrl: currentLogoUrl,
                                          width: 30,
                                          height: 30,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                      )
                                    else
                                      const Icon(Icons.directions_bus_rounded, color: Colors.white, size: 22),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        liveAgencyName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    AppDesign.statusBadge(
                                      label: l10n.verifiedBadge,
                                      color: Colors.white,
                                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          AppDesign.ticketPerforation(
                            holeColor: AppDesign.surfaceOf(context),
                            dashColor: AppDesign.borderOf(context),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (_profilePhoneCtrl.text.trim().isNotEmpty)
                                  AppDesign.statusBadge(
                                    label: _profilePhoneCtrl.text.trim(),
                                    color: previewAccent,
                                    icon: Icons.call_outlined,
                                  ),
                                if (_profileNightPhoneCtrl.text.trim().isNotEmpty)
                                  AppDesign.statusBadge(
                                    label: 'SOS ${_profileNightPhoneCtrl.text.trim()}',
                                    color: AppDesign.coral,
                                    icon: Icons.sos_rounded,
                                  ),
                                AppDesign.statusBadge(
                                  label: _profileColorHex.toUpperCase(),
                                  color: previewAccent,
                                  icon: Icons.color_lens_outlined,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    saveBtn,
                  ],
                ),
                const SizedBox(height: 16),
                PremiumFormSection(
                  title: l10n.plansTab,
                  icon: Icons.workspace_premium_rounded,
                  accent: AppDesign.emerald,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppDesign.statusBadge(
                          label: _agencyTenant!.planName.isNotEmpty
                              ? _agencyTenant!.planName
                              : l10n.customPlanLabel,
                          color: AppDesign.emerald,
                          icon: Icons.verified_rounded,
                        ),
                        AppDesign.statusBadge(
                          label: _agencyTenant!.hasBusLimit
                              ? '${_buses.length} / ${_agencyTenant!.maxBuses} ${l10n.navBuses}'
                              : '${_buses.length} ${l10n.navBuses} • ${l10n.unlimitedBuses}',
                          color: _primaryColor,
                        ),
                        if (_agencyTenant!.daysRemaining != null)
                          AppDesign.statusBadge(
                            label: '${_agencyTenant!.daysRemaining}d',
                            color: _agencyTenant!.isPlanExpiringSoon()
                                ? AppDesign.amber
                                : AppDesign.emerald,
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: double.infinity,
                  decoration: AppDesign.obsidianHeroDecoration(
                    accent: previewAccent,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: [
                        AppDesign.heroBlendArtwork(
                          assetPath: 'assets/images/agency_portal_hero.jpg',
                          width: 340,
                          opacity: 0.36,
                        ),
                        Positioned(
                          right: -28,
                          top: -28,
                          child: AppDesign.ambientOrb(
                            color: previewAccent,
                            size: 160,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(22),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 14,
                            runSpacing: 12,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (currentLogoUrl.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.all(2.5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                                      ),
                                      child: BusPhotoImage(
                                        imageUrl: currentLogoUrl,
                                        width: 52,
                                        height: 52,
                                        borderRadius: BorderRadius.circular(15),
                                      ),
                                    )
                                  else
                                    AppDesign.glowingIconBox(
                                      icon: Icons.storefront_rounded,
                                      color: previewAccent,
                                      size: 56,
                                      iconSize: 27,
                                      radius: 17,
                                    ),
                                  const SizedBox(width: 16),
                                  Flexible(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        AppDesign.premiumPageTitle(
                                          context,
                                          l10n.manageAgencyProfileTitle,
                                          accent: previewAccent,
                                          fontSize: 21,
                                          onDarkSurface: true,
                                          showAccentBar: false,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$liveAgencyName • ${l10n.manageAgencyProfileSub}',
                                          style: TextStyle(color: Colors.white.withValues(alpha: 0.76), fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  AppDesign.statusBadge(
                                    label: l10n.portalStatusBadge(_agencyTenant!.status),
                                    color: Colors.white,
                                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                                    icon: Icons.verified_rounded,
                                  ),
                                  ElevatedButton.icon(
                                    onPressed: saveProfile,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: previewAccent,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(Icons.save_rounded, size: 17),
                                    label: Text(l10n.saveChangesBtn),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: identityColumn),
                      const SizedBox(width: 18),
                      Expanded(flex: 4, child: brandingAndPreviewCard),
                    ],
                  )
                else ...[
                  identityColumn,
                  const SizedBox(height: 16),
                  brandingAndPreviewCard,
                ],
                const SizedBox(height: 18),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showAddDriverDialog({UserStaff? initialStaff}) {
    final isEdit = initialStaff != null;
    final nameCtrl = TextEditingController(text: initialStaff?.name ?? '');
    final phoneCtrl = TextEditingController(text: initialStaff?.phone ?? '');
    final emailCtrl = TextEditingController(text: initialStaff?.email ?? '');
    final licenseCtrl = TextEditingController(text: initialStaff?.licenseNumber ?? '');
    final vehicleCtrl = TextEditingController(text: initialStaff?.vehicleDetails ?? '');
    final passwordCtrl = TextEditingController(text: '123456');
    DateTime? licenseExpiresAt = initialStaff?.licenseExpiresAt;
    var selectedRole = initialStaff?.role == UserRole.conductor
        ? UserRole.conductor
        : UserRole.driver;
    var saving = false;
    String? dialogError;

    Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = ctx.l10n;
            return PremiumFormScreen(
            title: isEdit
                ? l10n.editCrewMemberTitle
                : l10n.addNewRoleTitle(selectedRole == UserRole.conductor),
            subtitle: isEdit
                ? l10n.editCrewSubtitle
                : l10n.addCrewSubtitle,
            badgeLabel: isEdit ? l10n.editCrewBadge : l10n.newCrewBadge,
            icon: Icons.badge_rounded,
          accentColor: _primaryColor,
          maxWidth: 860,
          submitLabel: isEdit
              ? l10n.saveChangesBtn
              : (selectedRole == UserRole.conductor
                  ? l10n.saveConductorBtn
                  : l10n.saveDriverBtn),
          isSubmitting: saving,
          errorText: dialogError,
          onSubmit: () async {
            final driverFieldsRequired = selectedRole == UserRole.driver;
            if (nameCtrl.text.trim().isEmpty ||
                phoneCtrl.text.trim().isEmpty ||
                (driverFieldsRequired &&
                    (licenseCtrl.text.trim().isEmpty ||
                        vehicleCtrl.text.trim().isEmpty))) {
              setDialogState(() => dialogError = l10n.requiredFieldsError);
              return;
            }
            if (!isEdit && passwordCtrl.text.trim().length < 6) {
              setDialogState(() => dialogError = l10n.passwordMin6Error);
              return;
            }

            setDialogState(() {
              saving = true;
              dialogError = null;
            });

            try {
              if (isEdit) {
                final updated = initialStaff.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  role: selectedRole,
                  email: emailCtrl.text.trim(),
                  licenseNumber: licenseCtrl.text.trim(),
                  vehicleDetails: vehicleCtrl.text.trim(),
                  licenseExpiresAt: licenseExpiresAt,
                  clearLicenseExpiresAt: licenseExpiresAt == null,
                );
                await FirestoreService.instance.updateStaffProfile(updated);
              } else {
                final crewId = 'S${DateTime.now().millisecondsSinceEpoch % 100000}';
                final member = UserStaff(
                  uid: crewId,
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  role: selectedRole,
                  tenantId: _tenantId,
                  email: emailCtrl.text.trim(),
                  licenseNumber: licenseCtrl.text.trim(),
                  vehicleDetails: vehicleCtrl.text.trim(),
                  status: 'approved',
                  licenseExpiresAt: licenseExpiresAt,
                );
                await FirestoreService.instance.saveStaffWithPin(member, passwordCtrl.text.trim());
              }
              if (ctx.mounted) Navigator.pop(ctx);
              _loadData();
            } catch (e) {
              setDialogState(() {
                saving = false;
                dialogError = e.toString().replaceFirst('Exception: ', '');
              });
            }
          },
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final paired = constraints.maxWidth >= 560;
              final adaptiveAccent = AppDesign.adaptiveAccent(ctx, _primaryColor);
              final nameField = TextField(
                controller: nameCtrl,
                decoration: premiumInputDecoration(
                  ctx,
                  label: selectedRole == UserRole.conductor
                      ? l10n.conductorNameReq
                      : l10n.driverNameReq,
                  prefixIcon: Icons.person_outline_rounded,
                  accent: _primaryColor,
                ),
              );
              final phoneField = TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: premiumInputDecoration(
                  ctx,
                  label: l10n.phoneReq,
                  prefixIcon: Icons.phone_outlined,
                  accent: _primaryColor,
                ),
              );
              final emailField = TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: premiumInputDecoration(
                  ctx,
                  label: l10n.emailOpt,
                  prefixIcon: Icons.email_outlined,
                  accent: _primaryColor,
                ),
              );
              final licenseField = TextField(
                controller: licenseCtrl,
                decoration: premiumInputDecoration(
                  ctx,
                  label: selectedRole == UserRole.driver
                      ? l10n.driverLicenseShortReq
                      : l10n.conductorBadgeIdOpt,
                  prefixIcon: Icons.badge_outlined,
                  accent: _primaryColor,
                ),
              );
              final expiryTile = InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: licenseExpiresAt ??
                        DateTime.now().add(const Duration(days: 365)),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2040),
                  );
                  if (picked != null) {
                    setDialogState(() => licenseExpiresAt = picked);
                  }
                },
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(ctx),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: licenseExpiresAt != null
                          ? adaptiveAccent.withValues(alpha: 0.55)
                          : AppDesign.borderOf(ctx),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_available_rounded,
                        size: 19,
                        color: adaptiveAccent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          licenseExpiresAt == null
                              ? l10n.driverLicenseExpiryLabel
                              : '${licenseExpiresAt!.day.toString().padLeft(2, '0')}/${licenseExpiresAt!.month.toString().padLeft(2, '0')}/${licenseExpiresAt!.year}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: licenseExpiresAt != null
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: licenseExpiresAt != null
                                ? AppDesign.inkOf(ctx)
                                : AppDesign.inkMutedOf(ctx),
                          ),
                        ),
                      ),
                      if (licenseExpiresAt != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Icon(Icons.close_rounded,
                              size: 16, color: AppDesign.inkMutedOf(ctx)),
                          onPressed: () =>
                              setDialogState(() => licenseExpiresAt = null),
                        )
                      else
                        Icon(Icons.calendar_today_rounded,
                            size: 15, color: AppDesign.inkMutedOf(ctx)),
                    ],
                  ),
                ),
              );
              final vehicleField = TextField(
                controller: vehicleCtrl,
                decoration: premiumInputDecoration(
                  ctx,
                  label: selectedRole == UserRole.driver
                      ? l10n.vehicleDetailsReqExample
                      : l10n.assignedBusRouteOpt,
                  prefixIcon: Icons.directions_bus_outlined,
                  accent: _primaryColor,
                ),
              );
              final passwordField = TextField(
                controller: passwordCtrl,
                decoration: premiumInputDecoration(
                  ctx,
                  label: l10n.pinPasswordReq6,
                  prefixIcon: Icons.lock_outline_rounded,
                  accent: _primaryColor,
                ),
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PremiumFormSection(
                    title: l10n.crewRoleSection,
                    icon: Icons.work_outline_rounded,
                    accent: _primaryColor,
                    children: [
                      PremiumSegmentedOption<UserRole>(
                        value: selectedRole,
                        accent: _primaryColor,
                        options: [
                          (
                            value: UserRole.driver,
                            label: l10n.driverRole,
                            icon: Icons.drive_eta_rounded
                          ),
                          (
                            value: UserRole.conductor,
                            label: l10n.conductorRole,
                            icon: Icons.confirmation_number_outlined
                          ),
                        ],
                        onChanged: (v) => setDialogState(() => selectedRole = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PremiumFormSection(
                    title: l10n.profileLoginDetailsSection,
                    icon: Icons.person_outline_rounded,
                    accent: _primaryColor,
                    children: [
                      if (paired) ...[
                        Row(
                          children: [
                            Expanded(child: nameField),
                            const SizedBox(width: 12),
                            Expanded(child: phoneField),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: emailField),
                            const SizedBox(width: 12),
                            Expanded(child: licenseField),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: vehicleField),
                            if (selectedRole == UserRole.driver) ...[
                              const SizedBox(width: 12),
                              Expanded(child: expiryTile),
                            ] else if (!isEdit) ...[
                              const SizedBox(width: 12),
                              Expanded(child: passwordField),
                            ],
                          ],
                        ),
                        if (selectedRole == UserRole.driver && !isEdit) ...[
                          const SizedBox(height: 12),
                          passwordField,
                        ],
                      ] else ...[
                        nameField,
                        const SizedBox(height: 12),
                        phoneField,
                        const SizedBox(height: 12),
                        emailField,
                        const SizedBox(height: 12),
                        licenseField,
                        if (selectedRole == UserRole.driver) ...[
                          const SizedBox(height: 12),
                          expiryTile,
                        ],
                        const SizedBox(height: 12),
                        vehicleField,
                        if (!isEdit) ...[
                          const SizedBox(height: 12),
                          passwordField,
                        ],
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
        );
          },
      ),
    ),
    );
  }

  void _showAddBusDialog({Bus? initialBus}) {
    final isEdit = initialBus != null;
    final tenant = _agencyTenant;
    if (!isEdit && tenant != null) {
      if (tenant.isPlanExpired || (tenant.hasBusLimit && _buses.length >= tenant.maxBuses)) {
        final l10n = context.l10n;
        final planTitle = tenant.planName.isNotEmpty ? tenant.planName : l10n.customPlanLabel;
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tenant.isPlanExpired ? l10n.planExpiredBadge : l10n.busLimitReachedTitle),
            content: Text(
              tenant.isPlanExpired
                  ? l10n.planExpiredBadge
                  : l10n.busLimitReachedMsg(_buses.length, tenant.maxBuses, planTitle),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.gotItOk),
              ),
            ],
          ),
        );
        return;
      }
    }
    final numberCtrl = TextEditingController(text: initialBus?.busNumber ?? '');
    final seatsCtrl = TextEditingController(text: '${initialBus?.totalSeats ?? 36}');
    var exteriorPhotoUrl = initialBus?.exteriorPhotoUrl ?? '';
    var interiorPhotoUrl = initialBus?.interiorPhotoUrl ?? '';
    var berthPhotoUrls = List<String>.from(initialBus?.berthPhotoUrls ?? const []);
    var layout = initialBus?.layoutType ?? BusLayoutType.sleeper;
    DateTime? insExp = initialBus?.insuranceExpiresAt;
    DateTime? pucExp = initialBus?.pucExpiresAt;
    DateTime? fitExp = initialBus?.fitnessExpiresAt;
    DateTime? perExp = initialBus?.permitExpiresAt;
    var saving = false;
    String? dialogError;

    Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = ctx.l10n;
            return PremiumFormScreen(
            title: isEdit ? l10n.editBusHdTitle : l10n.addBusHdTitle,
            subtitle: l10n.busDialogSubtitle,
            badgeLabel: isEdit ? l10n.editCoachBadge : l10n.newCoachBadge,
            icon: Icons.directions_bus_rounded,
          accentColor: _primaryColor,
          submitLabel: isEdit ? l10n.saveChangesBtn : l10n.saveBusBtn,
          isSubmitting: saving,
          errorText: dialogError,
            onSubmit: () async {
              if (numberCtrl.text.trim().isEmpty) {
                setDialogState(() => dialogError = l10n.enterBusPlateError);
                return;
              }
              final parsedSeats = int.tryParse(seatsCtrl.text.trim());
              final seatErr = Bus.validateSeatCount(parsedSeats, layout, l10n: l10n);
              if (seatErr != null) {
                setDialogState(() => dialogError = seatErr);
                return;
              }
              setDialogState(() {
                saving = true;
                dialogError = null;
              });
              try {
                final bus = Bus(
                  id: initialBus?.id ?? 'B${DateTime.now().millisecondsSinceEpoch % 10000}',
                  busNumber: numberCtrl.text.trim(),
                  tenantId: _tenantId,
                  totalSeats: parsedSeats!,
                  layoutType: layout,
                  exteriorPhotoUrl: exteriorPhotoUrl.trim(),
                  interiorPhotoUrl: interiorPhotoUrl.trim(),
                  berthPhotoUrls: berthPhotoUrls,
                  insuranceExpiresAt: insExp,
                  pucExpiresAt: pucExp,
                  fitnessExpiresAt: fitExp,
                  permitExpiresAt: perExp,
                );
              await FirestoreService.instance.addBus(bus);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadData();
            } catch (e) {
              setDialogState(() {
                saving = false;
                dialogError = l10n.failedSaveBus(e);
              });
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PremiumFormSection(
                title: l10n.vehicleIdentityLayoutSection,
                icon: Icons.directions_bus_outlined,
                accent: _primaryColor,
                children: [
                  TextField(
                    controller: numberCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.numberPlateLabel,
                      hint: 'GJ-05-BX-1234',
                      prefixIcon: Icons.pin_outlined,
                      accent: _primaryColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  PremiumSegmentedOption<BusLayoutType>(
                    value: layout,
                    accent: _primaryColor,
                    options: [
                      (
                        value: BusLayoutType.sleeper,
                        label: l10n.sleeper2x1,
                        icon: Icons.airline_seat_flat_rounded,
                      ),
                      (
                        value: BusLayoutType.seater,
                        label: l10n.seater2x2,
                        icon: Icons.event_seat_rounded,
                      ),
                    ],
                    onChanged: (v) {
                      setDialogState(() {
                        layout = v;
                        dialogError = null;
                        if (layout == BusLayoutType.sleeper) {
                          final cur = int.tryParse(seatsCtrl.text.trim());
                          if (!isEdit && seatsCtrl.text.trim() == '40') {
                            seatsCtrl.text = '36';
                          } else if (cur == null || cur > Bus.maxSleeperSeats) {
                            seatsCtrl.text = '${Bus.maxSleeperSeats}';
                          } else if (cur < Bus.minSleeperSeats) {
                            seatsCtrl.text = '${Bus.minSleeperSeats}';
                          } else if (cur.isOdd) {
                            seatsCtrl.text = '${cur - 1}';
                          }
                        } else if (!isEdit && seatsCtrl.text.trim() == '36') {
                          seatsCtrl.text = '40';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: seatsCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) {
                      if (dialogError != null) {
                        setDialogState(() => dialogError = null);
                      }
                    },
                    decoration: premiumInputDecoration(
                      ctx,
                      label: layout == BusLayoutType.sleeper
                          ? l10n.totalSleeperBerthsReq
                          : l10n.totalSeatsReq,
                      hint: layout == BusLayoutType.seater ? '40' : '36, 38, 40, 42',
                      prefixIcon: Icons.event_seat_rounded,
                      accent: _primaryColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final preset in (layout == BusLayoutType.sleeper
                          ? Bus.sleeperSeatPresets
                          : Bus.seaterSeatPresets))
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setDialogState(() {
                            seatsCtrl.text = '$preset';
                            dialogError = null;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: seatsCtrl.text.trim() == '$preset'
                                  ? _primaryColor
                                  : AppDesign.surfaceSubtleOf(ctx),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: seatsCtrl.text.trim() == '$preset'
                                    ? _primaryColor
                                    : AppDesign.borderOf(ctx),
                              ),
                            ),
                            child: Text(
                              l10n.presetBerthsSeatsLabel(preset, layout == BusLayoutType.sleeper),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: seatsCtrl.text.trim() == '$preset'
                                    ? Colors.white
                                    : AppDesign.inkOf(ctx),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (layout == BusLayoutType.sleeper) ...[
                    const SizedBox(height: 8),
                    Builder(
                      builder: (_) {
                        final cur = int.tryParse(seatsCtrl.text.trim());
                        final validEven = cur != null && Bus.validateSeatCount(cur, layout, l10n: l10n) == null;
                        final half = validEven ? cur ~/ 2 : null;
                        return Text(
                          validEven
                              ? l10n.sleeperDeckSummaryHint(half!, cur)
                              : l10n.sleeperEvenNumberHint,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: validEven ? AppDesign.emerald : AppDesign.coral,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              BusPhotoUploaderSection(
                primaryColor: _primaryColor,
                exteriorUrl: exteriorPhotoUrl,
                interiorUrl: interiorPhotoUrl,
                berthUrls: berthPhotoUrls,
                onExteriorChanged: (val) => setDialogState(() => exteriorPhotoUrl = val),
                onInteriorChanged: (val) => setDialogState(() => interiorPhotoUrl = val),
                onBerthsChanged: (list) => setDialogState(() => berthPhotoUrls = list),
              ),
              const SizedBox(height: 16),
              PremiumFormSection(
                title: l10n.complianceDocsTitle,
                icon: Icons.verified_user_outlined,
                accent: _primaryColor,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final docItem in [
                        (l10n.insuranceExpiryLabel, insExp, (DateTime d) => insExp = d),
                        (l10n.pucExpiryLabel, pucExp, (DateTime d) => pucExp = d),
                        (l10n.fitnessExpiryLabel, fitExp, (DateTime d) => fitExp = d),
                        (l10n.permitExpiryLabel, perExp, (DateTime d) => perExp = d),
                      ])
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event_note_outlined, size: 15),
                          label: Text(
                            docItem.$2 == null
                                ? docItem.$1
                                : '${docItem.$1}: ${docItem.$2!.day}/${docItem.$2!.month}/${docItem.$2!.year}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: docItem.$2 ?? DateTime.now().add(const Duration(days: 180)),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2040),
                            );
                            if (picked != null) {
                              setDialogState(() => docItem.$3(picked));
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
          },
      ),
    ),
    );
  }

  void _showScheduleTripDialog({Trip? initialTrip}) {
    final isEdit = initialTrip != null;
    if (!isEdit && (_agencyTenant?.isSubscriptionLocked() ?? false)) {
      final l10n = context.l10n;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.subscriptionLockedTitle),
          content: Text(l10n.subscriptionLockedDesc),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.gotItOk),
            ),
          ],
        ),
      );
      return;
    }
    final availableRoutes = _routes.isNotEmpty
        ? _routes
        : [
            SeedDataService.suratBardoliRoute,
            SeedDataService.suratRirampurRoute,
          ];
    final drivers = _staff.where((s) => s.role == UserRole.driver).toList();
    final conductors = _staff.where((s) => s.role == UserRole.conductor).toList();

    String? busId = initialTrip != null &&
            (Trip.isTbaBusId(initialTrip.busId) ||
                _buses.any((b) => b.id == initialTrip.busId))
        ? initialTrip.busId
        : (_buses.isNotEmpty ? _buses.first.id : Trip.tbaSleeperBusId);
    String? driverId = initialTrip != null && drivers.any((d) => d.uid == initialTrip.driverId)
        ? initialTrip.driverId
        : drivers.map((s) => s.uid).firstOrNull;
    String? conductorId =
        initialTrip != null && conductors.any((c) => c.uid == initialTrip.conductorId)
            ? initialTrip.conductorId
            : conductors.map((s) => s.uid).firstOrNull;
    String routeId = initialTrip != null && availableRoutes.any((r) => r.id == initialTrip.routeId)
        ? initialTrip.routeId
        : availableRoutes.first.id;
    var status = initialTrip?.status ?? TripStatus.scheduled;
    var departureDateTime = initialTrip?.startDateTime ?? DateTime.now();
    final seatFareCtrl = TextEditingController(
      text: (initialTrip != null && initialTrip.seatFare > 0)
          ? initialTrip.seatFare.toStringAsFixed(0)
          : '',
    );
    final sofaFareCtrl = TextEditingController(
      text: (initialTrip != null && initialTrip.doubleSofaFare > 0)
          ? initialTrip.doubleSofaFare.toStringAsFixed(0)
          : '',
    );
    int repeatDays = 1;
    bool alsoReturn = false;
    var saving = false;
    String? dialogError;

    Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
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

            final l10n = ctx.l10n;
            return PremiumFormScreen(
              title: isEdit ? l10n.editTripCrewTitle : l10n.scheduleTripCrewTitle,
              subtitle: l10n.tripDialogSubtitle,
              badgeLabel: isEdit ? l10n.editTripBadge : l10n.dispatchBadge,
              icon: Icons.route_rounded,
            accentColor: _primaryColor,
            submitLabel: isEdit ? l10n.saveChangesBtn : l10n.scheduleTripBtn,
            isSubmitting: saving,
            errorText: dialogError,
            onSubmit: () async {
              if (busId == null || driverId == null) {
                setDialogState(() => dialogError = l10n.selectBusAndDriverFirst);
                return;
              }
              setDialogState(() => saving = true);
              try {
                final chosenBusNum = _buses
                        .where((b) => b.id == busId)
                        .map((b) => b.busNumber)
                        .firstOrNull ??
                    '';
                final parsedSeatFare =
                    (double.tryParse(seatFareCtrl.text.trim()) ?? 0.0)
                        .clamp(0.0, 50000.0);
                final parsedSofaFare =
                    (double.tryParse(sofaFareCtrl.text.trim()) ?? 0.0)
                        .clamp(0.0, 100000.0);
                if (isEdit || repeatDays <= 1) {
                  final trip = Trip(
                    id: initialTrip?.id ?? 'TR${DateTime.now().millisecondsSinceEpoch % 10000}',
                    tenantId: _tenantId,
                    busId: busId!,
                    driverId: driverId!,
                    conductorId: conductorId ?? '',
                    routeId: routeId,
                    status: status,
                    startDateTime: departureDateTime,
                    departedAt: status == TripStatus.live
                        ? (initialTrip?.departedAt ?? DateTime.now())
                        : initialTrip?.departedAt,
                    completedAt: status == TripStatus.completed
                        ? (initialTrip?.completedAt ?? DateTime.now())
                        : initialTrip?.completedAt,
                    delayMinutes: initialTrip?.delayMinutes ?? 0,
                    seatFare: parsedSeatFare,
                    doubleSofaFare: parsedSofaFare,
                    expenses: initialTrip?.expenses ?? const [],
                    parcels: initialTrip?.parcels ?? const [],
                    seatHolds: initialTrip?.seatHolds ?? const [],
                  );
                  await FirestoreService.instance.addTrip(
                    trip,
                    busNumber: chosenBusNum,
                  );
                  if (!isEdit && alsoReturn) {
                    final revRoute = availableRoutes
                        .where((r) =>
                            r.id != routeId &&
                            r.origin.trim().toLowerCase() ==
                                selectedRoute.destination.trim().toLowerCase() &&
                            r.destination.trim().toLowerCase() ==
                                selectedRoute.origin.trim().toLowerCase())
                        .firstOrNull;
                    if (revRoute != null) {
                      final retTrip = Trip(
                        id: 'TRR${DateTime.now().millisecondsSinceEpoch % 10000}',
                        tenantId: _tenantId,
                        busId: busId!,
                        driverId: driverId!,
                        conductorId: conductorId ?? '',
                        routeId: revRoute.id,
                        status: TripStatus.scheduled,
                        startDateTime: departureDateTime.add(const Duration(days: 1)),
                        seatFare: parsedSeatFare,
                        doubleSofaFare: parsedSofaFare,
                      );
                      await FirestoreService.instance.addTrip(
                        retTrip,
                        busNumber: chosenBusNum,
                      );
                    }
                  }
                } else {
                  final batchTrips = <Trip>[];
                  final baseStamp = DateTime.now().millisecondsSinceEpoch % 100000;
                  final revRoute = alsoReturn
                      ? availableRoutes
                          .where((r) =>
                              r.id != routeId &&
                              r.origin.trim().toLowerCase() ==
                                  selectedRoute.destination.trim().toLowerCase() &&
                              r.destination.trim().toLowerCase() ==
                                  selectedRoute.origin.trim().toLowerCase())
                          .firstOrNull
                      : null;
                  for (var d = 0; d < repeatDays; d++) {
                    final dt = departureDateTime.add(Duration(days: d));
                    batchTrips.add(Trip(
                      id: 'TR${baseStamp}_D$d',
                      tenantId: _tenantId,
                      busId: busId!,
                      driverId: driverId!,
                      conductorId: conductorId ?? '',
                      routeId: routeId,
                      status: d == 0 ? status : TripStatus.scheduled,
                      startDateTime: dt,
                      seatFare: parsedSeatFare,
                      doubleSofaFare: parsedSofaFare,
                    ));
                    if (revRoute != null) {
                      batchTrips.add(Trip(
                        id: 'TRR${baseStamp}_D$d',
                        tenantId: _tenantId,
                        busId: busId!,
                        driverId: driverId!,
                        conductorId: conductorId ?? '',
                        routeId: revRoute.id,
                        status: TripStatus.scheduled,
                        startDateTime: dt.add(const Duration(days: 1)),
                        seatFare: parsedSeatFare,
                        doubleSofaFare: parsedSofaFare,
                      ));
                    }
                  }
                  await FirestoreService.instance.addTripsBatch(batchTrips);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _loadData();
              } catch (e) {
                setDialogState(() {
                  saving = false;
                  dialogError = l10n.failedScheduleTrip(e);
                });
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PremiumFormSection(
                  title: l10n.routeAndCoachSection,
                  icon: Icons.alt_route_rounded,
                  accent: _primaryColor,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: routeId,
                            isExpanded: true,
                            decoration: premiumInputDecoration(
                              ctx,
                              label: l10n.selectRouteLabel,
                              prefixIcon: Icons.alt_route_rounded,
                              accent: _primaryColor,
                            ),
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
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 54,
                          child: IconButton(
                            tooltip: l10n.searchTripRouteHint,
                            style: IconButton.styleFrom(
                              backgroundColor: _primaryColor.withValues(alpha: 0.12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () async {
                              var rQuery = '';
                              final chosen = await showModalBottomSheet<String>(
                                context: ctx,
                                isScrollControlled: true,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                                ),
                                builder: (mCtx) => StatefulBuilder(
                                  builder: (mCtx, setMState) {
                                    final matches = rQuery.isEmpty
                                        ? availableRoutes
                                        : availableRoutes
                                            .where((r) => RouteDiscoveryService.matchesRouteQuery(
                                                  rQuery,
                                                  routeName: r.name,
                                                  routeId: r.id,
                                                  origin: r.origin,
                                                  destination: r.destination,
                                                  stops: r.stops.map((s) => (
                                                        name: s.name,
                                                        nameGuj: s.nameGuj,
                                                      )),
                                                ))
                                            .toList();
                                    return DraggableScrollableSheet(
                                      initialChildSize: 0.68,
                                      maxChildSize: 0.9,
                                      minChildSize: 0.45,
                                      expand: false,
                                      builder: (_, sc) => Column(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                                            child: TextField(
                                              autofocus: true,
                                              onChanged: (v) => setMState(
                                                  () => rQuery = v.trim().toLowerCase()),
                                              decoration: InputDecoration(
                                                hintText: l10n.searchTripRouteHint,
                                                prefixIcon: const Icon(Icons.search, size: 18),
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const Divider(height: 1),
                                          Expanded(
                                            child: matches.isEmpty
                                                ? Center(child: Text(l10n.noMatchingStopRoute))
                                                : ListView.separated(
                                                    controller: sc,
                                                    itemCount: matches.length,
                                                    separatorBuilder: (_, _) =>
                                                        const Divider(height: 1),
                                                    itemBuilder: (_, idx) {
                                                      final rt = matches[idx];
                                                      return ListTile(
                                                        dense: true,
                                                        leading: Icon(Icons.alt_route_rounded,
                                                            color: _primaryColor),
                                                        title: Text(rt.name),
                                                        subtitle: Text(
                                                          '${rt.origin} → ${rt.destination} (${rt.stops.length} stops)',
                                                          style: const TextStyle(fontSize: 11.5),
                                                        ),
                                                        onTap: () =>
                                                            Navigator.of(mCtx).pop(rt.id),
                                                      );
                                                    },
                                                  ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              );
                              if (chosen != null) {
                                setDialogState(() => routeId = chosen);
                              }
                            },
                            icon: Icon(Icons.search_rounded, color: _primaryColor),
                          ),
                        ),
                      ],
                    ),
                    if (estArrival != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: _primaryColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _primaryColor.withValues(alpha: 0.24)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.schedule_rounded, size: 15, color: _primaryColor),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.stopsEstArrivalSummary(
                                  selectedRoute.stops.length,
                                  '${estArrival.day.toString().padLeft(2, '0')}/${estArrival.month.toString().padLeft(2, '0')} '
                                  '${(estArrival.hour % 12 == 0 ? 12 : estArrival.hour % 12)}:${estArrival.minute.toString().padLeft(2, '0')} '
                                  '${estArrival.hour >= 12 ? "PM" : "AM"}',
                                ),
                                style: TextStyle(fontSize: 11.5, color: _primaryColor, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: busId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.selectBusLabel,
                        prefixIcon: Icons.directions_bus_outlined,
                        accent: _primaryColor,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: Trip.tbaSleeperBusId,
                          child: Text(l10n.assignBusTbaSleeperOpt, overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: Trip.tbaSeaterBusId,
                          child: Text(l10n.assignBusTbaSeaterOpt, overflow: TextOverflow.ellipsis),
                        ),
                        ..._buses.map((b) => DropdownMenuItem(value: b.id, child: Text(b.busNumber, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (v) => setDialogState(() => busId = v),
                    ),
                    if (busId != null && !Trip.isTbaBusId(busId!)) ...[
                      Builder(
                        builder: (_) {
                          final chosen =
                              _buses.where((b) => b.id == busId).firstOrNull;
                          final conflict =
                              chosen?.activeCharterForDate(departureDateTime);
                          if (conflict == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppDesign.coral.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppDesign.coral.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.block_rounded,
                                      size: 16, color: AppDesign.coral),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l10n.tourBookedDatesWarn(
                                        conflict.destination,
                                        '${BusCharterBooking.dateKey(conflict.startDate)} → ${BusCharterBooking.dateKey(conflict.endDate)}',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppDesign.coral,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: seatFareCtrl,
                            keyboardType: TextInputType.number,
                            decoration: premiumInputDecoration(
                              ctx,
                              label: l10n.tripSeatFareLabel,
                              hint: '700',
                              prefixIcon: Icons.currency_rupee_rounded,
                              accent: _primaryColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: sofaFareCtrl,
                            keyboardType: TextInputType.number,
                            decoration: premiumInputDecoration(
                              ctx,
                              label: l10n.tripSofaFareLabel,
                              hint: 'Auto (2x)',
                              prefixIcon: Icons.weekend_rounded,
                              accent: _primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: l10n.crewAssignmentSection,
                  icon: Icons.people_outline_rounded,
                  accent: _primaryColor,
                  children: [
                    DropdownButtonFormField<String>(
                      value: driverId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.assignDriverLabel,
                        prefixIcon: Icons.drive_eta_outlined,
                        accent: _primaryColor,
                      ),
                      items: drivers.map((d) => DropdownMenuItem(value: d.uid, child: Text(d.name, overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (v) => setDialogState(() => driverId = v),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: conductorId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.assignConductorOptLabel,
                        prefixIcon: Icons.confirmation_number_outlined,
                        accent: _primaryColor,
                      ),
                      items: [
                        DropdownMenuItem<String>(value: '', child: Text(l10n.noneOption)),
                        ...conductors.map((c) => DropdownMenuItem(value: c.uid, child: Text(c.name, overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (v) => setDialogState(() => conductorId = v),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: l10n.departureTimeStatusSection,
                  icon: Icons.schedule_rounded,
                  accent: _primaryColor,
                  children: [
                    PremiumSegmentedOption<TripStatus>(
                      value: status,
                      accent: _primaryColor,
                      options: [
                        (value: TripStatus.scheduled, label: l10n.statusScheduledChip, icon: Icons.event_outlined),
                        (value: TripStatus.live, label: l10n.statusLiveChip, icon: Icons.sensors_rounded),
                        (value: TripStatus.completed, label: l10n.statusDoneChip, icon: Icons.check_circle_outline),
                      ],
                      onChanged: (v) => setDialogState(() => status = v),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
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
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceOf(ctx),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppDesign.borderOf(ctx)),
                        ),
                        child: Row(
                          children: [
                            AppDesign.iconBadge(
                              icon: Icons.event_outlined,
                              color: _primaryColor,
                              size: 38,
                              iconSize: 18,
                              radius: 10,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.departureDateTimeLabel,
                                    style: TextStyle(fontSize: 11, color: AppDesign.inkMutedOf(ctx), fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${departureDateTime.day.toString().padLeft(2, '0')}/${departureDateTime.month.toString().padLeft(2, '0')}/${departureDateTime.year} '
                                    '${(departureDateTime.hour % 12 == 0 ? 12 : departureDateTime.hour % 12)}:${departureDateTime.minute.toString().padLeft(2, '0')} '
                                    '${departureDateTime.hour >= 12 ? "PM" : "AM"}',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppDesign.inkOf(ctx)),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.edit_calendar_outlined, size: 18, color: _primaryColor),
                          ],
                        ),
                      ),
                    ),
                    if (!isEdit) ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.repeatTripLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppDesign.inkOf(ctx),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final opt in [
                            (1, l10n.repeatSingle),
                            (7, l10n.repeat7Days),
                            (15, l10n.repeat15Days),
                            (30, l10n.repeat30Days),
                          ])
                            ChoiceChip(
                              selected: repeatDays == opt.$1,
                              label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                              onSelected: (_) =>
                                  setDialogState(() => repeatDays = opt.$1),
                            ),
                        ],
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            setDialogState(() => alsoReturn = !alsoReturn),
                        child: Row(
                          children: [
                            Checkbox(
                              value: alsoReturn,
                              visualDensity: VisualDensity.compact,
                              activeColor: _primaryColor,
                              onChanged: (v) =>
                                  setDialogState(() => alsoReturn = v ?? false),
                            ),
                            Expanded(
                              child: Text(
                                l10n.alsoCreateReturnTrip,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
    );
  }

  Widget _buildBookTicketTab() {
    final l10n = context.l10n;
    final isMobile = MediaQuery.of(context).size.width < 600;
    return SingleChildScrollView(
      child: Container(
        width: double.infinity,
        decoration: AppDesign.cardDecorationOf(context, radius: 26, shadowColor: _primaryColor),
        padding: EdgeInsets.all(isMobile ? 16 : 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppDesign.glowingIconBox(
                      icon: Icons.confirmation_number_rounded,
                      color: _primaryColor,
                      size: 46,
                      iconSize: 22,
                      radius: 14,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.bookTicketQrBannerTitle,
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: AppDesign.inkOf(context), letterSpacing: -0.3),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            l10n.bookTicketQrBannerSub,
                            style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                TicketBookingForm(
                  tenantId: _tenantId,
                  themeColor: _primaryColor,
                  agencyName: _agencyTenant?.name,
                  isBookingLocked: _agencyTenant?.isSubscriptionLocked() ?? false,
                  onTicketBooked: _refreshTicketsOnly,
                  refreshVersion: _trips.length * 100 +
                      _routes.length * 10 +
                      _buses.length +
                      _buses.fold<int>(0, (s, b) => s + b.activeCharters.length * 1000),
                ),
              ],
            ),
          ),
        );
  }
}
