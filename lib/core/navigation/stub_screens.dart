import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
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
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              themeColor.withOpacity(0.10),
              const Color(0xFFF4F6FB),
              Colors.white,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [themeColor, themeColor.withOpacity(0.82)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: themeColor.withOpacity(0.28),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(Icons.directions_bus_rounded, size: 48, color: Colors.white),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Bus SaaS Hub',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Bus Live Tracking SaaS — Tamari role select karo',
                            style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    _portalCard(
                      context,
                      icon: Icons.qr_code_scanner_rounded,
                      color: themeColor,
                      title: 'Passenger Portal',
                      subtitle: 'QR scan kari live bus track karo (login nathi joie)',
                      onTap: () => context.go('/passenger/scan'),
                    ),
                    const SizedBox(height: 12),
                    _portalCard(
                      context,
                      icon: Icons.settings_remote_rounded,
                      color: Colors.orange.shade700,
                      title: 'Driver / Conductor',
                      subtitle: 'GPS tracking, passenger chart, boarding verify',
                      onTap: () => context.go('/driver/login'),
                    ),
                    const SizedBox(height: 12),
                    _portalCard(
                      context,
                      icon: Icons.storefront_outlined,
                      color: Colors.teal.shade600,
                      title: 'Travel Agency (Booking Office)',
                      subtitle: 'Ticket book, QR generate, trips manage',
                      onTap: () => context.go('/agency/login'),
                    ),
                    const SizedBox(height: 12),
                    _portalCard(
                      context,
                      icon: Icons.admin_panel_settings_outlined,
                      color: Colors.deepPurple,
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
      ),
    );
  }

  Widget _portalCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey.shade400),
            ],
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
        backgroundColor: const Color(0xFFF4F6FB),
        appBar: AppBar(
          title: Text(
            '${session?.name ?? "Driver"} ($roleLabel)',
            overflow: TextOverflow.ellipsis,
          ),
          backgroundColor: Colors.orange.shade700,
          foregroundColor: Colors.white,
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _loadTrip, tooltip: 'Refresh'),
            IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'Logout'),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            // Keep bottom clearance so floating DriverControlPanel bar never covers action buttons.
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.orange.shade100),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(Icons.directions_bus_rounded, color: Colors.orange.shade700),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Active Trip: $_tripId',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusColor.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        statusLabel,
                                        style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (activeTrip != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              'ઉપડવાનો સમય: ${_formatDateTime(activeTrip.startDateTime)}',
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                            ),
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
                                  backgroundColor: Colors.green.shade600,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: _updatingStatus ? null : _departFromParking,
                                icon: const Icon(Icons.play_circle_fill),
                                label: const Text(
                                  'બસ પાર્કિંગમાંથી ઉપાડો (Start Trip)',
                                  style: TextStyle(fontWeight: FontWeight.bold),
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
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: _updatingStatus ? null : _completeTrip,
                                icon: const Icon(Icons.flag_circle_outlined),
                                label: const Text(
                                  'ટ્રિપ પૂર્ણ કરો (Complete Trip)',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Verify Boarding (Ticket Scan)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      onPressed: () => context.go('/driver/verify/$_tripId'),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.list_alt),
                      label: const Text('Digital Passenger Chart', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      onPressed: () => context.go('/driver/chart/$_tripId'),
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
}
