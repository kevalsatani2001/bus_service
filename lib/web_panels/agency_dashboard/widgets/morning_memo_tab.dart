import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_pdf.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/printer.dart';

/// Ultra-Pro Agency Morning Trip Memo & Bookings Console.
/// Obsidian Aurora hero header + Smart 45s TTL cached trip tickets +
/// zero-overflow manifest cards with 1-tap Call, WA PDF, PDF, Cancel & A4 Memo PDF.
class MorningMemoTab extends StatefulWidget {
  final String tenantId;
  final String agencyName;
  final List<Trip> trips;
  final List<Bus> buses;
  final List<BusRoute> routes;
  final List<UserStaff> staff;
  final Color primaryColor;
  final String? initialTripId;
  final VoidCallback? onBookingsChanged;

  const MorningMemoTab({
    super.key,
    required this.tenantId,
    required this.agencyName,
    required this.trips,
    required this.buses,
    required this.routes,
    required this.staff,
    required this.primaryColor,
    this.initialTripId,
    this.onBookingsChanged,
  });

  @override
  State<MorningMemoTab> createState() => _MorningMemoTabState();
}

class _MorningMemoTabState extends State<MorningMemoTab> {
  String? _selectedTripId;
  List<Ticket> _tickets = [];
  bool _isLoading = false;
  bool _groupByBoarding = true;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _syncDefaultTrip();
    _loadTickets();
  }

  @override
  void didUpdateWidget(covariant MorningMemoTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final requestedTripChanged =
        widget.initialTripId != null && widget.initialTripId != oldWidget.initialTripId;
    final selectedMissing =
        _selectedTripId == null || !widget.trips.any((t) => t.id == _selectedTripId);
    if (requestedTripChanged || selectedMissing || widget.trips.length != oldWidget.trips.length) {
      _syncDefaultTrip();
      _loadTickets();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _syncDefaultTrip() {
    if (widget.trips.isEmpty) {
      _selectedTripId = null;
      return;
    }
    if (widget.initialTripId != null &&
        widget.trips.any((t) => t.id == widget.initialTripId)) {
      _selectedTripId = widget.initialTripId;
      return;
    }
    if (_selectedTripId != null &&
        widget.trips.any((t) => t.id == _selectedTripId)) {
      return;
    }
    final activeOrScheduled = widget.trips
        .where((t) => t.status == TripStatus.live || t.status == TripStatus.scheduled)
        .firstOrNull;
    _selectedTripId = (activeOrScheduled ?? widget.trips.first).id;
  }

  Future<void> _loadTickets({bool forceRefresh = false}) async {
    final tripId = _selectedTripId;
    if (tripId == null) {
      if (mounted) setState(() => _tickets = []);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final list = await FirestoreService.instance.getTicketsForTrip(
        tripId,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _tickets = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatClockTime(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$m $period';
  }

  String _pickupTimeLabel(Trip? trip, BusRoute? route, String boardingPoint) {
    if (trip == null || route == null) return '';
    final normalized = boardingPoint.trim().toLowerCase();
    final stop = route.stops.where((s) {
      return s.name.trim().toLowerCase() == normalized ||
          s.nameGuj.trim().toLowerCase() == normalized;
    }).firstOrNull;
    if (stop == null || stop.estimatedMinutesFromOrigin == null) return '';
    return _formatClockTime(
      trip.effectiveDepartureTime().add(Duration(minutes: stop.estimatedMinutesFromOrigin!)),
    );
  }

  TicketPrintData _toPrintData(Ticket ticket, Trip? trip, Bus? bus, BusRoute? route) {
    final dep = trip?.effectiveDepartureTime();
    final trackUrl = ticket.trackingUrl.trim().isNotEmpty
        ? ticket.trackingUrl.trim()
        : AppConfig.trackingUrl(ticket.id);
    return TicketPrintData(
      ticketId: ticket.id,
      passengerName: ticket.passengerName,
      passengerPhone: ticket.passengerPhone,
      whatsappPhone: ticket.whatsappPhone,
      seatNumber: ticket.seatNumber,
      tripId: ticket.tripId,
      boardingPoint: ticket.boardingPoint,
      dropPoint: ticket.dropPoint,
      trackingUrl: trackUrl,
      qrData: ticket.qrHash.isNotEmpty ? ticket.qrHash : trackUrl,
      agencyName: widget.agencyName,
      busNumber: bus?.busNumber ?? ticket.tripId,
      routeName: route != null ? '${route.origin} -> ${route.destination}' : '',
      departureTimeLabel: dep != null ? _formatClockTime(dep) : '',
      boardingTimeLabel: _pickupTimeLabel(trip, route, ticket.boardingPoint),
    );
  }

  Future<void> _callPassenger(String rawPhone) async {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    await launchUrl(Uri(scheme: 'tel', path: digits));
  }

  Future<void> _sendWhatsAppPdf(
    Ticket ticket,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) async {
    final data = _toPrintData(ticket, trip, bus, route);
    final raw = data.effectiveWhatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('આ પેસેન્જરનો WhatsApp/ફોન નંબર ઉપલબ્ધ નથી.'),
          ),
        );
      }
      return;
    }
    var target = raw;
    if (target.startsWith('0') && target.length == 11) {
      target = target.substring(1);
    }
    if (target.length == 10) {
      target = '91$target';
    }

    final timeNote = data.boardingTimeLabel.isNotEmpty
        ? ' (${data.boardingTimeLabel})'
        : (data.departureTimeLabel.isNotEmpty ? ' (${data.departureTimeLabel})' : '');
    final msg = 'નમસ્તે ${ticket.passengerName},\n'
        'તમારી ${widget.agencyName} ની બસ ટિકિટ કન્ફર્મ છે:\n'
        'બસ નં: ${bus?.busNumber ?? ticket.tripId}\n'
        'સીટ: ${ticket.seatNumber}\n'
        'બેસવાનું: ${ticket.boardingPoint}$timeNote\n'
        'લાઈવ ટ્રેકિંગ: ${data.trackingUrl}';

    final handledDirect = await sharePdfToWhatsApp(
      data,
      targetPhone: target,
      message: msg,
    );
    if (!handledDirect) {
      final waUri = Uri.parse(
        'https://wa.me/$target?text=${Uri.encodeComponent(msg)}',
      );
      await launchUrl(waUri, mode: LaunchMode.externalApplication);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(
            handledDirect
                ? 'WhatsApp પર ટિકિટ PDF શેર કરવા મોકલાયું.'
                : 'ટિકિટ PDF ડાઉનલોડ થઈ — WhatsApp ખુલ્યું છે, અટેચ કરો.',
          ),
        ),
      );
    }
  }

  Future<void> _exportMorningMemoPdf(
    Trip trip,
    Bus? bus,
    BusRoute? route,
  ) async {
    final driver = widget.staff.where((s) => s.uid == trip.driverId).firstOrNull;
    final conductor =
        widget.staff.where((s) => s.uid == trip.conductorId).firstOrNull;
    final bytes = await MorningMemoPdfBuilder.buildMemoPdf(
      agencyName: widget.agencyName,
      trip: trip,
      bus: bus,
      route: route,
      driver: driver,
      conductor: conductor,
      tickets: _tickets,
    );
    await exportPdfBytes(bytes, 'Morning_Memo_${trip.id}.pdf');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text('Morning Memo PDF (${trip.id}) export થઈ ગઈ!'),
        ),
      );
    }
  }

  Future<void> _confirmCancelTicket(Ticket ticket) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Ticket & Free Seat?'),
        content: Text(
          '${ticket.passengerName} (${ticket.seatNumber}) ની ટિકિટ (${ticket.id}) રદ કરવી છે? આ સીટ તરત જ ખાલી થઈ જશે.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppDesign.coral),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Ticket'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await FirestoreService.instance.deleteTicket(
      ticket.id,
      tripId: ticket.tripId,
      tenantId: widget.tenantId,
    );
    await _loadTickets(forceRefresh: true);
    widget.onBookingsChanged?.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.amber,
          content: Text('${ticket.id} રદ થઈ — સીટ ${ticket.seatNumber} હવે ખાલી છે.'),
        ),
      );
    }
  }

  List<Ticket> _filteredTickets() {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _tickets;
    return _tickets.where((t) {
      return t.passengerName.toLowerCase().contains(q) ||
          t.passengerPhone.toLowerCase().contains(q) ||
          t.seatNumber.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q) ||
          t.boardingPoint.toLowerCase().contains(q) ||
          t.dropPoint.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip =
        widget.trips.where((t) => t.id == _selectedTripId).firstOrNull;
    final matchedBus = activeTrip == null
        ? null
        : widget.buses.where((b) => b.id == activeTrip.busId).firstOrNull;
    final matchedRoute = activeTrip == null
        ? null
        : widget.routes.where((r) => r.id == activeTrip.routeId).firstOrNull;
    final filtered = _filteredTickets();

    final occupiedSeats = _tickets.fold<int>(
      0,
      (sum, t) =>
          sum +
          t.seatNumber
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .length,
    );
    final boardedCount = _tickets.where((t) => t.isScanned).length;
    final totalCapacity = matchedBus?.totalSeats ?? 0;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Obsidian Aurora Executive Hero Header (Zero-Overflow)
          Container(
            decoration: AppDesign.obsidianHeroDecoration(
              accent: widget.primaryColor,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -28,
                  top: -28,
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          widget.primaryColor.withValues(alpha: 0.30),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWideHero = constraints.maxWidth >= 720;
                      final headerInfo = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppDesign.glowingIconBox(
                                icon: Icons.fact_check_rounded,
                                color: widget.primaryColor,
                                size: 46,
                                iconSize: 22,
                                radius: 14,
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Morning Trip Memo & Bookings',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 19,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      'સવારના કોલ, પીકઅપ લિસ્ટ અને WhatsApp PDF મેમો',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _heroStatPill(
                                icon: Icons.confirmation_number_outlined,
                                label: '${_tickets.length} Tickets',
                                color: Colors.white,
                              ),
                              _heroStatPill(
                                icon: Icons.event_seat_rounded,
                                label: totalCapacity > 0
                                    ? '$occupiedSeats/$totalCapacity Seats'
                                    : '$occupiedSeats Seats',
                                color: const Color(0xFF93C5FD),
                              ),
                              _heroStatPill(
                                icon: Icons.verified_rounded,
                                label: '$boardedCount Boarded',
                                color: AppDesign.emerald,
                              ),
                            ],
                          ),
                        ],
                      );

                      final heroActions = Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (activeTrip != null)
                            ElevatedButton.icon(
                              onPressed: () => _exportMorningMemoPdf(
                                activeTrip,
                                matchedBus,
                                matchedRoute,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: widget.primaryColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                              ),
                              icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                              label: const Text(
                                'Morning Memo PDF',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: _selectedTripId == null
                                ? null
                                : () => _loadTickets(forceRefresh: true),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text(
                              'Refresh (TTL)',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                        ],
                      );

                      if (isWideHero) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: headerInfo),
                            const SizedBox(width: 16),
                            heroActions,
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          headerInfo,
                          const SizedBox(height: 16),
                          heroActions,
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (widget.trips.isEmpty)
            Container(
              decoration: AppDesign.cardDecorationOf(context, radius: 20),
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Icon(Icons.event_busy_rounded, color: AppDesign.inkMutedOf(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'કોઈ ટ્રીપ શેડ્યૂલ નથી. પહેલા Trips ટેબમાંથી ટ્રીપ ઉમેરો.',
                      style: TextStyle(color: AppDesign.inkMutedOf(context)),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // 2. Trip Picker, Search & View Toggle Card
            Container(
              decoration: AppDesign.cardDecorationOf(
                context,
                radius: 20,
                shadowColor: widget.primaryColor,
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth > 680;
                      final tripPicker = DropdownButtonFormField<String>(
                        key: ValueKey('memo_trip_$_selectedTripId'),
                        initialValue: _selectedTripId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Select Trip',
                          filled: true,
                          fillColor: AppDesign.surfaceSubtleOf(context),
                          prefixIcon: Icon(
                            Icons.directions_bus_rounded,
                            color: widget.primaryColor,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                        ),
                        items: widget.trips.map((t) {
                          final b = widget.buses.where((x) => x.id == t.busId).firstOrNull;
                          final r = widget.routes.where((x) => x.id == t.routeId).firstOrNull;
                          final dep = _formatClockTime(t.effectiveDepartureTime());
                          final label =
                              '${b?.busNumber ?? t.busId} • ${r != null ? "${r.origin} → ${r.destination}" : t.routeId} ($dep)';
                          return DropdownMenuItem(
                            value: t.id,
                            child: Text(label, overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null && v != _selectedTripId) {
                            setState(() => _selectedTripId = v);
                            _loadTickets();
                          }
                        },
                      );

                      final searchField = TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'Search name, phone, seat, stop...',
                          filled: true,
                          fillColor: AppDesign.surfaceSubtleOf(context),
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          suffixIcon: _searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                ),
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val),
                      );

                      if (isWide) {
                        return Row(
                          children: [
                            Expanded(flex: 3, child: tripPicker),
                            const SizedBox(width: 12),
                            Expanded(flex: 2, child: searchField),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          tripPicker,
                          const SizedBox(height: 12),
                          searchField,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  // Clean Segmented Switcher (compact width on widescreen Web)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: AppDesign.borderOf(context)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _segmentedTab(
                                title: 'By Boarding Point',
                                icon: Icons.location_on_outlined,
                                active: _groupByBoarding,
                                onTap: () => setState(() => _groupByBoarding = true),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _segmentedTab(
                                title: 'All Booked List',
                                icon: Icons.format_list_bulleted_rounded,
                                active: !_groupByBoarding,
                                onTap: () => setState(() => _groupByBoarding = false),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 3. Passenger Manifest Body
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filtered.isEmpty)
              Container(
                decoration: AppDesign.cardDecorationOf(context, radius: 20),
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    AppDesign.iconBadge(
                      icon: Icons.receipt_long_outlined,
                      color: widget.primaryColor,
                      size: 52,
                      iconSize: 25,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _tickets.isEmpty
                          ? 'આ ટ્રીપમાં હજી કોઈ ટિકિટ બુક થઈ નથી.'
                          : 'તમારા સર્ચ મુજબ કોઈ બુકિંગ મળ્યું નથી.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppDesign.inkMutedOf(context),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              )
            else if (_groupByBoarding)
              ..._buildGroupedSections(filtered, activeTrip, matchedBus, matchedRoute)
            else
              _buildMemoCardGrid(
                filtered,
                activeTrip,
                matchedBus,
                matchedRoute,
              ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _heroStatPill({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmentedTab({
    required String title,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: active ? widget.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: widget.primaryColor.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? Colors.white : AppDesign.inkMutedOf(context),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? Colors.white : AppDesign.inkOf(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroupedSections(
    List<Ticket> tickets,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) {
    final grouped = <String, List<Ticket>>{};
    for (final t in tickets) {
      final key =
          t.boardingPoint.trim().isEmpty ? 'Unspecified Pickup' : t.boardingPoint.trim();
      grouped.putIfAbsent(key, () => []).add(t);
    }

    return grouped.entries.map((entry) {
      final pickupTime = _pickupTimeLabel(trip, route, entry.key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Premium Pickup Strip Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    widget.primaryColor.withValues(alpha: 0.12),
                    widget.primaryColor.withValues(alpha: 0.04),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: widget.primaryColor.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: widget.primaryColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14.5,
                            color: AppDesign.inkOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (pickupTime.isNotEmpty)
                          Text(
                            'Pickup ~$pickupTime',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: widget.primaryColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                  AppDesign.statusBadge(
                    label: '${entry.value.length} Pax',
                    color: widget.primaryColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildMemoCardGrid(entry.value, trip, bus, route),
          ],
        ),
      );
    }).toList();
  }

  Widget _buildMemoCardGrid(
    List<Ticket> items,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1060 ? 3 : (w >= 660 ? 2 : 1);
        if (cols == 1) {
          return Column(
            children: [
              for (final t in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildPassengerMemoCard(t, trip, bus, route),
                ),
            ],
          );
        }
        const spacing = 12.0;
        final cardWidth = (w - (spacing * (cols - 1))) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (t) => SizedBox(
                  width: cardWidth,
                  child: _buildPassengerMemoCard(t, trip, bus, route),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildPassengerMemoCard(
    Ticket ticket,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) {
    final printData = _toPrintData(ticket, trip, bus, route);
    final waNum = printData.effectiveWhatsappPhone;
    final pickupTime = printData.boardingTimeLabel;
    final seatTokens = ticket.seatNumber
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final initial = ticket.passengerName.trim().isNotEmpty
        ? ticket.passengerName.trim()[0].toUpperCase()
        : 'P';

    return Container(
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 20,
        shadowColor: widget.primaryColor,
      ),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Avatar + Passenger Name & Ticket ID + Status Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppDesign.obsidian,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ticket.passengerName,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: AppDesign.inkOf(context),
                        letterSpacing: -0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${ticket.id}  •  ${ticket.passengerPhone}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppDesign.inkMutedOf(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppDesign.statusBadge(
                label: ticket.isScanned ? 'Boarded' : 'Confirmed',
                color: ticket.isScanned ? AppDesign.emerald : Colors.indigo,
                showDot: ticket.isScanned,
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Row 2: Crisp Seat Chips (wraps cleanly without crushing any text!)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final seat in seatTokens)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.primaryColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: widget.primaryColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_seat_rounded,
                        size: 12.5,
                        color: widget.primaryColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        seat,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: widget.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              if (waNum.isNotEmpty && waNum != ticket.passengerPhone)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppDesign.emerald.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'WA: $waNum',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppDesign.emerald,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          // Row 3: Journey Boarding -> Drop Strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppDesign.surfaceSubtleOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppDesign.borderOf(context)),
            ),
            child: Row(
              children: [
                const Icon(Icons.trip_origin_rounded, size: 13, color: AppDesign.emerald),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${ticket.boardingPoint}${pickupTime.isNotEmpty ? " ($pickupTime)" : ""}  →  ${ticket.dropPoint}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppDesign.inkOf(context),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Row 4: Single-Row Sleek Action Dock (Zero awkward orphan wrap!)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: ticket.passengerPhone.trim().isEmpty
                      ? null
                      : () => _callPassenger(ticket.passengerPhone),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppDesign.inkOf(context),
                    side: BorderSide(color: AppDesign.borderOf(context)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  ),
                  icon: const Icon(Icons.call_rounded, size: 15),
                  label: const Text(
                    'Call',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: () => _sendWhatsAppPdf(ticket, trip, bus, route),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: const Text(
                    'WA PDF',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => downloadTicketPdf(printData),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.primaryColor,
                    side: BorderSide(color: widget.primaryColor.withValues(alpha: 0.35)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
                  label: const Text(
                    'PDF',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Tooltip(
                message: 'Cancel Ticket',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _confirmCancelTicket(ticket),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppDesign.coral.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppDesign.coral.withValues(alpha: 0.30),
                      ),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppDesign.coral,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
