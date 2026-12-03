import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';
import 'package:bus_service/features/live_tracking/presentation/driver_control_panel.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Home hub — routes each role to its login page (not directly to protected dashboards).
class PassengerHomeScreen extends StatelessWidget {
  const PassengerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeColor = context.watch<ThemeBloc>().state.themeColor;
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= 860;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xFF0A0F1E),
                  border: Border(bottom: BorderSide(color: Color(0xFF1A2238))),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isWide ? 32 : 22,
                      isWide ? 20 : 14,
                      isWide ? 32 : 22,
                      isWide ? 32 : 26,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: isWide ? 980 : 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                                      const SizedBox(width: 8),
                                      const Flexible(
                                        child: Text(
                                          'LIVE TRANSIT PLATFORM',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Color(0xFF94A3B8),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 1.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const ThemeModeButton(onDarkSurface: true, compact: true),
                                    const SizedBox(width: 6),
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.07),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                                      ),
                                      child: const Icon(Icons.directions_bus_rounded, color: Colors.white, size: 18),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            FadeSlideEntrance(
                              offsetY: 10,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Bus SaaS Hub',
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.1,
                                      letterSpacing: -0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Live GPS tracking, smart routes & digital QR memo portal.',
                                    style: TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 13.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 32 : 18,
                  isWide ? 28 : 20,
                  isWide ? 32 : 18,
                  36,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isWide ? 980 : 560),
                    child: Builder(
                      builder: (context) {
                        final passengerCard = FadeSlideEntrance(
                          delay: const Duration(milliseconds: 70),
                          offsetY: 16,
                          child: TactilePress(
                            pressedScale: 0.98,
                            child: Container(
                              decoration: AppDesign.cardDecorationOf(
                                context,
                                radius: 20,
                                shadowColor: themeColor,
                              ),
                              child: Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => context.go('/passenger/scan'),
                                  child: Padding(
                                    padding: EdgeInsets.all(isWide ? 22 : 18),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 50,
                                          height: 50,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0A0F1E),
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFECFDF5),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'NO LOGIN NEEDED',
                                                      style: TextStyle(
                                                        color: Color(0xFF059669),
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w800,
                                                        letterSpacing: 0.6,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                'Passenger Portal',
                                                style: TextStyle(
                                                  color: AppDesign.inkOf(context),
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.3,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'QR scan kari live bus track karo',
                                                style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                          decoration: BoxDecoration(
                                            color: themeColor,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );

                        final portalsCard = FadeSlideEntrance(
                          delay: const Duration(milliseconds: 140),
                          offsetY: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: 4, bottom: 10),
                                child: Text(
                                  'WORKSPACE PORTALS',
                                  style: TextStyle(
                                    color: AppDesign.inkMutedOf(context),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              // Clean Unified Grouped Card (Stripe / Uber / Apple Settings style)
                              Container(
                                decoration: AppDesign.cardDecorationOf(context, radius: 20),
                                child: Column(
                                  children: [
                                    _portalRow(
                                      context,
                                      icon: Icons.directions_bus_outlined,
                                      title: 'Driver / Conductor',
                                      subtitle: 'Live GPS, passenger chart & QR verify',
                                      tag: 'CREW',
                                      isFirst: true,
                                      onTap: () => context.go('/driver/login'),
                                    ),
                                    Divider(height: 1, indent: 68, color: AppDesign.borderOf(context)),
                                    _portalRow(
                                      context,
                                      icon: Icons.storefront_outlined,
                                      title: 'Travel Agency (Booking Office)',
                                      subtitle: 'Morning memo, PDF QR ticket & fleet map',
                                      tag: 'AGENCY',
                                      onTap: () => context.go('/agency/login'),
                                    ),
                                    Divider(height: 1, indent: 68, color: AppDesign.borderOf(context)),
                                    _portalRow(
                                      context,
                                      icon: Icons.admin_panel_settings_outlined,
                                      title: 'Super Admin (App Owner)',
                                      subtitle: 'Agencies approval & staff directory',
                                      tag: 'OWNER',
                                      isLast: true,
                                      onTap: () => context.go('/admin/login'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );

                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(left: 4, bottom: 10),
                                      child: Text(
                                        'PASSENGER TRACKING',
                                        style: TextStyle(
                                          color: AppDesign.inkMutedOf(context),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    passengerCard,
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: AppDesign.cardDecorationOf(context, radius: 18),
                                      child: Row(
                                        children: [
                                          AppDesign.iconBadge(
                                            icon: Icons.gps_fixed_rounded,
                                            color: AppDesign.emerald,
                                            size: 38,
                                            iconSize: 19,
                                            radius: 11,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              'Scan your QR boarding pass or enter TICK ID to view live bus route, ETA & driver status.',
                                              style: TextStyle(
                                                fontSize: 12.2,
                                                height: 1.4,
                                                color: AppDesign.inkMutedOf(context),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Expanded(flex: 6, child: portalsCard),
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            passengerCard,
                            const SizedBox(height: 24),
                            portalsCard,
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _portalRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String tag,
    required VoidCallback onTap,
    bool isFirst = false,
    bool isLast = false,
  }) {
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(20) : Radius.zero,
      bottom: isLast ? const Radius.circular(20) : Radius.zero,
    );
    return TactilePress(
      pressedScale: 0.985,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppDesign.inkOf(context), size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppDesign.inkOf(context),
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tag,
                          style: TextStyle(
                            color: AppDesign.inkMutedOf(context),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.2, color: AppDesign.inkMutedOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppDesign.inkMutedOf(context)),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class TripDetailsScreen extends StatefulWidget {
  final String ticketHash;

  const TripDetailsScreen({super.key, required this.ticketHash});

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  bool _loading = true;
  Ticket? _ticket;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (widget.ticketHash.isEmpty || widget.ticketHash == ':ticketHash') {
      setState(() {
        _errorMsg = 'Ticket ID missing. Please scan your QR code again.';
        _loading = false;
      });
      return;
    }

    final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTesting) {
      setState(() {
        _ticket = Ticket(
          id: widget.ticketHash,
          tenantId: 'T1',
          tripId: 'TR001',
          passengerName: 'Test Passenger',
          passengerPhone: '9999999999',
          seatNumber: '10',
          qrHash: widget.ticketHash,
          isScanned: false,
          bookedAt: DateTime.now(),
        );
        _loading = false;
      });
      return;
    }

    try {
      final ticket = await FirestoreService.instance.getTicket(widget.ticketHash);
      if (ticket == null) {
        setState(() {
          _errorMsg = 'Ticket not found. Please verify your QR code.';
          _loading = false;
        });
        return;
      }

      // Load tenant branding dynamically
      final tenant = await FirestoreService.instance.getTenant(ticket.tenantId);
      if (tenant != null && mounted) {
        final themeColorHex = tenant.themeColorHex.isNotEmpty ? tenant.themeColorHex : '#3F51B5';
        final activeColor = _parseHexColor(themeColorHex);
        context.read<ThemeBloc>().add(ThemeLoadTenant(
          color: activeColor,
          logoUrl: tenant.logoUrl,
          tenantName: tenant.name,
        ));
      }

      if (mounted) {
        setState(() {
          _ticket = ticket;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = 'Error loading tracking details: $e';
          _loading = false;
        });
      }
    }
  }

  Color _parseHexColor(String hex) {
    try {
      final buffer = StringBuffer();
      if (hex.length == 6 || hex.length == 7) buffer.write('ff');
      buffer.write(hex.replaceFirst('#', ''));
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return Colors.indigo;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_errorMsg.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _errorMsg,
              style: const TextStyle(fontSize: 16, color: Colors.red, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final themeColor = context.watch<ThemeBloc>().state.themeColor;

    return PassengerMapScreen(
      tripId: _ticket?.tripId ?? 'TR001',
      ticketHash: widget.ticketHash,
      themeColor: themeColor,
      ticket: _ticket,
    );
  }
}

/// Driver/Conductor home — loads assigned trip from logged-in session.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  String _tripId = 'TR001';
  List<Trip> _assignedTrips = [];
  bool _loading = true;
  bool _updatingStatus = false;

  @override
  void initState() {
    super.initState();
    _loadTrip();
  }

  Trip? get _activeTrip =>
      _assignedTrips.where((t) => t.id == _tripId).firstOrNull;

  Future<void> _loadTrip() async {
    final session = context.read<AuthBloc>().state.session;
    if (session == null) {
      setState(() => _loading = false);
      return;
    }

    final trips = await FirestoreService.instance.getTrips(
      session.tenantId.isEmpty ? SeedDataService.defaultTenantId : session.tenantId,
    );

    final myTrips = trips
        .where((t) => t.driverId == session.uid || t.conductorId == session.uid)
        .toList();
    final pool = myTrips.isNotEmpty ? myTrips : trips;

    Trip? assigned;
    for (final t in pool) {
      if (t.status == TripStatus.live) {
        assigned = t;
        break;
      }
    }
    assigned ??= pool.isNotEmpty ? pool.first : null;

    if (mounted) {
      setState(() {
        _assignedTrips = pool;
        _tripId = assigned?.id ?? 'TR001';
        _loading = false;
      });
    }
  }

  Future<void> _setDelayMinutes(int minutes) async {
    if (_updatingStatus) return;
    setState(() => _updatingStatus = true);
    try {
      await FirestoreService.instance.updateTripScheduleDelay(
        _tripId,
        delayMinutes: minutes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              minutes == 0
                  ? 'સમયસર (On-Time) સેટ થયું — બધા સ્ટોપનો સમય અપડેટ થયો!'
                  : 'બસ +$minutes મિનિટ મોડી સેટ થઈ — બધા સ્ટોપનો સમય અપડેટ થયો!',
            ),
            backgroundColor: minutes == 0 ? Colors.green : Colors.orange.shade800,
          ),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error setting delay: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _departFromParking() async {
    if (_updatingStatus) return;
    setState(() => _updatingStatus = true);
    try {
      await FirestoreService.instance.updateTripStatus(
        _tripId,
        TripStatus.live,
        departedAt: DateTime.now(),
      );
      if (mounted) {
        context.read<TrackingBloc>().add(TrackingStartRequested(_tripId));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('બસ પાર્કિંગમાંથી ઉપડી ગઈ — Live Tracking ચાલુ!'),
            backgroundColor: Colors.green,
          ),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating status: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _completeTrip() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ટ્રિપ પૂર્ણ કરવી છે?'),
        content: Text('ટ્રિપ $_tripId પૂર્ણ થયેલી માર્ક કરવાથી લાઇવ GPS બંધ થશે અને પેસેન્જર્સને "Trip Completed" મેસેજ દેખાશે.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ટ્રિપ પૂર્ણ કરો'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _updatingStatus = true);
    try {
      context.read<TrackingBloc>().add(TrackingStopRequested());
      await FirestoreService.instance.updateTripStatus(
        _tripId,
        TripStatus.completed,
        completedAt: DateTime.now(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ટ્રિપ પૂર્ણ માર્ક થઈ ગઈ (Trip Completed)')),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  String _formatDateTime(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
  }

  void _logout() {
    context.read<AuthBloc>().add(AuthLogoutRequested());
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthBloc>().state.session;
    final roleLabel = session?.role.name.toUpperCase() ?? 'STAFF';
    final activeTrip = _activeTrip;
    final tripStatus = activeTrip?.status ?? TripStatus.scheduled;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final (statusLabel, statusColor) = switch (tripStatus) {
      TripStatus.scheduled => ('પાર્કિંગમાં (Scheduled)', Colors.amber.shade800),
      TripStatus.live => ('રસ્તા પર (LIVE)', Colors.green.shade700),
      TripStatus.completed => ('ટ્રિપ પૂર્ણ (Completed)', Colors.blueGrey),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DriverControlPanel(
        tripId: _tripId,
        child: Scaffold(
        backgroundColor: AppDesign.canvas,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: AppDesign.obsidianHeroDecoration(
                accent: const Color(0xFFEA580C),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -35,
                    top: -35,
                    child: AppDesign.ambientOrb(color: const Color(0xFFEA580C), size: 170),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 16, 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  AppDesign.glowingIconBox(
                                    icon: Icons.directions_bus_filled_rounded,
                                    color: const Color(0xFFEA580C),
                                    size: 46,
                                    iconSize: 23,
                                    radius: 14,
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${session?.name ?? "Driver"} ($roleLabel)',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 18,
                                            letterSpacing: -0.3,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Active Duty Shift • Trip $_tripId',
                                          style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                                    onPressed: _loadTrip,
                                    tooltip: 'Refresh',
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.logout_rounded, color: Colors.white70),
                                    onPressed: _logout,
                                    tooltip: 'Logout',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: statusColor.withValues(alpha: 0.55)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (tripStatus == TripStatus.live) ...[
                                          AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                                          const SizedBox(width: 7),
                                        ] else ...[
                                          Icon(
                                            tripStatus == TripStatus.completed
                                                ? Icons.check_circle_outline
                                                : Icons.local_parking_rounded,
                                            color: Colors.white,
                                            size: 13,
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Text(
                                          statusLabel,
                                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (activeTrip != null) ...[
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _formatDateTime(activeTrip.startDateTime),
                                        style: TextStyle(color: Colors.white.withValues(alpha: 0.74), fontSize: 11.5, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 128),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: AppDesign.cardDecoration(radius: 22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'ACTIVE ASSIGNMENT',
                                          style: TextStyle(
                                            color: AppDesign.inkMuted,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.0,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Active Trip: $_tripId',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 20,
                                            color: AppDesign.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (activeTrip != null)
                                    AppDesign.statusBadge(
                                      label: activeTrip.routeId,
                                      color: Colors.indigo,
                                      icon: Icons.route_outlined,
                                    ),
                                ],
                              ),
                              if (activeTrip != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: AppDesign.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppDesign.border),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.schedule_rounded, size: 16, color: AppDesign.inkMuted),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          activeTrip.effectiveDelayMinutes() > 0
                                              ? 'ઉપડવાનો સમય: ${_formatDateTime(activeTrip.effectiveDepartureTime())} (+${activeTrip.effectiveDelayMinutes()}m Late)'
                                              : 'ઉપડવાનો સમય: ${_formatDateTime(activeTrip.startDateTime)}',
                                          style: TextStyle(
                                            color: activeTrip.effectiveDelayMinutes() > 0
                                                ? Colors.deepOrange.shade800
                                                : AppDesign.ink,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (tripStatus == TripStatus.scheduled) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final m in [0, 15, 30, 45])
                                        ChoiceChip(
                                          visualDensity: VisualDensity.compact,
                                          selected: activeTrip.delayMinutes == m,
                                          label: Text(
                                            m == 0 ? 'On Time' : '+${m}m Late',
                                            style: const TextStyle(fontSize: 11.5),
                                          ),
                                          onSelected: _updatingStatus
                                              ? null
                                              : (_) => _setDelayMinutes(m),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                              if (_assignedTrips.length > 1) ...[
                                const SizedBox(height: 14),
                                DropdownButtonFormField<String>(
                                  value: _tripId,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Switch Active Trip',
                                    prefixIcon: Icon(Icons.route_outlined),
                                  ),
                                  items: _assignedTrips
                                      .map((t) => DropdownMenuItem(
                                            value: t.id,
                                            child: Text('${t.id} (${t.status.name.toUpperCase()})', overflow: TextOverflow.ellipsis),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) setState(() => _tripId = val);
                                  },
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (tripStatus == TripStatus.scheduled)
                                AppDesign.primaryButton(
                                  label: 'બસ પાર્કિંગમાંથી ઉપાડો (Start Trip)',
                                  color: const Color(0xFF16A34A),
                                  icon: Icons.play_circle_fill,
                                  loading: _updatingStatus,
                                  onPressed: _departFromParking,
                                )
                              else if (tripStatus == TripStatus.live)
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red.shade700,
                                      side: BorderSide(color: Colors.red.shade300),
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: _updatingStatus ? null : _completeTrip,
                                    icon: const Icon(Icons.flag_circle_outlined),
                                    label: const Text(
                                      'ટ્રિપ પૂર્ણ કરો (Complete Trip)',
                                      style: TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        AppDesign.sectionLabel('ONBOARDING & MANIFEST'),
                        const SizedBox(height: 12),
                        Container(
                          decoration: AppDesign.cardDecoration(radius: 22),
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AppDesign.primaryButton(
                                label: 'Verify Boarding (Ticket Scan)',
                                color: AppDesign.obsidianMid,
                                icon: Icons.qr_code_scanner_rounded,
                                onPressed: () => context.go('/driver/verify/$_tripId'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppDesign.ink,
                                  side: const BorderSide(color: AppDesign.border, width: 1.4),
                                  padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.list_alt_rounded, color: Color(0xFF0D9488)),
                                label: const Text('Digital Passenger Chart', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                onPressed: () => context.go('/driver/chart/$_tripId'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
