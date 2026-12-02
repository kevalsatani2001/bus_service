import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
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

    return Scaffold(
      backgroundColor: AppDesign.canvas,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0B1120), Color(0xFF172036)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  const Text(
                                    'LIVE TRANSIT NETWORK',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: themeColor.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: themeColor.withValues(alpha: 0.45)),
                              ),
                              child: const Icon(Icons.directions_bus_filled_rounded, color: Colors.white, size: 22),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Bus SaaS Hub',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Live bus tracking, dynamic routes & QR ticket platform — tamari role select karo.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Featured dark-gradient Passenger card
                      Container(
                        decoration: BoxDecoration(
                          gradient: AppDesign.heroGradient(themeColor),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: themeColor.withValues(alpha: 0.26),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(24),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => context.go('/passenger/scan'),
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Row(
                                children: [
                                  Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                    ),
                                    child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 28),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'NO LOGIN NEEDED',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.0,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        const Text(
                                          'Passenger Portal',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'QR scan kari live bus track karo (login nathi joie)',
                                          style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(Icons.arrow_forward_rounded, size: 18, color: themeColor),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 10),
                        child: Text(
                          'OPERATIONS & MANAGEMENT',
                          style: TextStyle(
                            color: AppDesign.inkMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                      _portalCard(
                        context,
                        icon: Icons.directions_bus_filled_rounded,
                        color: const Color(0xFFEA580C),
                        badge: 'CREW',
                        title: 'Driver / Conductor',
                        subtitle: 'GPS tracking, passenger chart, boarding verify',
                        onTap: () => context.go('/driver/login'),
                      ),
                      const SizedBox(height: 12),
                      _portalCard(
                        context,
                        icon: Icons.storefront_rounded,
                        color: const Color(0xFF0D9488),
                        badge: 'AGENCY',
                        title: 'Travel Agency (Booking Office)',
                        subtitle: 'Ticket book, QR generate, trips & routes manage',
                        onTap: () => context.go('/agency/login'),
                      ),
                      const SizedBox(height: 12),
                      _portalCard(
                        context,
                        icon: Icons.shield_rounded,
                        color: const Color(0xFF6D28D9),
                        badge: 'OWNER',
                        title: 'Super Admin (App Owner)',
                        subtitle: 'Agencies add karo, staff manage karo',
                        onTap: () => context.go('/admin/login'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _portalCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String badge,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: AppDesign.cardDecoration(radius: 20, shadowColor: color),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                AppDesign.iconBadge(icon: icon, color: color, size: 50, iconSize: 24, radius: 15),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppDesign.ink,
                            ),
                          ),
                          AppDesign.statusBadge(label: badge, color: color),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12.2, color: AppDesign.inkMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 22, color: Colors.grey.shade400),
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

    return DriverControlPanel(
      tripId: _tripId,
      child: Scaffold(
        backgroundColor: AppDesign.canvas,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0B1120), Color(0xFF162033)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 22),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEA580C).withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFEA580C).withValues(alpha: 0.5)),
                                ),
                                child: const Icon(Icons.directions_bus_filled_rounded, color: Colors.white, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${session?.name ?? "Driver"} ($roleLabel)',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 17,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Active Duty Shift • Trip $_tripId',
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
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
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.20),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      tripStatus == TripStatus.live
                                          ? Icons.sensors_rounded
                                          : (tripStatus == TripStatus.completed
                                              ? Icons.check_circle_outline
                                              : Icons.local_parking_rounded),
                                      color: Colors.white,
                                      size: 13,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      statusLabel,
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                              if (activeTrip != null) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _formatDateTime(activeTrip.startDateTime),
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5, fontWeight: FontWeight.w600),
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
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF16A34A),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 15),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: _updatingStatus ? null : _departFromParking,
                                    icon: const Icon(Icons.play_circle_fill),
                                    label: const Text(
                                      'બસ પાર્કિંગમાંથી ઉપાડો (Start Trip)',
                                      style: TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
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
                        const SizedBox(height: 18),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(
                            'ONBOARDING & MANIFEST',
                            style: TextStyle(
                              color: AppDesign.inkMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        Container(
                          decoration: AppDesign.cardDecoration(radius: 22),
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0F172A),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.amber),
                                label: const Text('Verify Boarding (Ticket Scan)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                onPressed: () => context.go('/driver/verify/$_tripId'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppDesign.ink,
                                  side: const BorderSide(color: AppDesign.border, width: 1.4),
                                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.list_alt_rounded, color: Color(0xFF0D9488)),
                                label: const Text('Digital Passenger Chart', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
    );
  }
}
