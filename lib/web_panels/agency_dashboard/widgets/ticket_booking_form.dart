import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:url_launcher/url_launcher.dart';
import 'printer.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';

class TicketBookingForm extends StatefulWidget {
  final String tenantId;
  final Color? themeColor;
  final VoidCallback? onTicketBooked;
  final int refreshVersion;

  const TicketBookingForm({
    super.key,
    required this.tenantId,
    this.themeColor,
    this.onTicketBooked,
    this.refreshVersion = 0,
  });

  @override
  State<TicketBookingForm> createState() => _TicketBookingFormState();
}

class _TicketBookingFormState extends State<TicketBookingForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  String? _selectedTripId;
  final Set<String> _selectedSeats = {};
  String? _selectedBoarding;
  String? _selectedDrop;
  List<Trip> _trips = [];
  List<BusRoute> _routes = [];
  List<Bus> _buses = [];
  List<String> _bookedSeats = [];
  BusRoute? _activeRoute;
  bool _loadingTrips = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadTrips();
  }

  @override
  void didUpdateWidget(covariant TicketBookingForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion ||
        oldWidget.tenantId != widget.tenantId) {
      _loadTrips();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Color get _primaryColor => widget.themeColor ?? Colors.indigo;
  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Trip? get _selectedTrip =>
      _selectedTripId == null ? null : _trips.where((t) => t.id == _selectedTripId).firstOrNull;

  Future<void> _loadTrips() async {
    final results = await Future.wait([
      FirestoreService.instance.getTrips(widget.tenantId),
      FirestoreService.instance.getRoutes(widget.tenantId),
      FirestoreService.instance.getBuses(widget.tenantId),
    ]);
    if (!mounted) return;
    final loadedTrips = results[0] as List<Trip>;
    final loadedRoutes = results[1] as List<BusRoute>;
    final loadedBuses = results[2] as List<Bus>;

    setState(() {
      _trips = loadedTrips;
      _routes = loadedRoutes;
      _buses = loadedBuses;
      _loadingTrips = false;
      if (_selectedTripId != null) {
        final activeTrip = loadedTrips.where((t) => t.id == _selectedTripId).firstOrNull;
        if (activeTrip != null) {
          _activeRoute =
              loadedRoutes.where((r) => r.id == activeTrip.routeId).firstOrNull ?? _activeRoute;
        } else {
          _selectedTripId = null;
          _activeRoute = null;
          _selectedBoarding = null;
          _selectedDrop = null;
        }
      }
    });
  }

  Future<void> _onTripSelected(String tripId) async {
    final trip = _trips.where((t) => t.id == tripId).firstOrNull;
    final seats = await FirestoreService.instance.getBookedSeats(tripId);
    BusRoute? route;
    if (trip != null) {
      route = _routes.where((r) => r.id == trip.routeId).firstOrNull ??
          await FirestoreService.instance.getRoute(trip.routeId);
    }
    if (!mounted) return;
    setState(() {
      _bookedSeats = seats;
      _activeRoute = route;
      final validBoarding = _computeBoardingStops(route).map(_stopValue).toSet();
      if (_selectedBoarding == null || !validBoarding.contains(_selectedBoarding)) {
        _selectedBoarding = null;
      }
      final validDrops = _computeDropStops(route, _selectedBoarding).map(_stopValue).toSet();
      if (_selectedDrop == null || !validDrops.contains(_selectedDrop)) {
        _selectedDrop = null;
      }
    });
  }

  String _stopValue(RouteStop s) =>
      s.nameGuj.trim().isNotEmpty ? s.nameGuj.trim() : s.name.trim();

  String _formatClockTime(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$m $period';
  }

  List<String> _sortedSelectedSeats() {
    final list = _selectedSeats.toList();
    list.sort((a, b) {
      final aPrefix = a.isNotEmpty ? a[0] : '';
      final bPrefix = b.isNotEmpty ? b[0] : '';
      if (aPrefix != bPrefix) return aPrefix.compareTo(bPrefix);
      final aNum = int.tryParse(a.length > 1 ? a.substring(1) : '') ?? 0;
      final bNum = int.tryParse(b.length > 1 ? b.substring(1) : '') ?? 0;
      return aNum.compareTo(bNum);
    });
    return list;
  }

  String _stopDisplayLabel(RouteStop s, Trip? trip) {
    final primary = s.name.trim().isNotEmpty ? s.name.trim() : s.nameGuj.trim();
    final hasGujDiff =
        s.nameGuj.trim().isNotEmpty && s.nameGuj.trim().toLowerCase() != primary.toLowerCase();
    final namePart = hasGujDiff ? '$primary (${s.nameGuj.trim()})' : primary;
    final meta = <String>[];
    if (trip != null && s.estimatedMinutesFromOrigin != null) {
      final baseDep = trip.effectiveDepartureTime();
      meta.add(
        _formatClockTime(
          baseDep.add(Duration(minutes: s.estimatedMinutesFromOrigin!)),
        ),
      );
    }
    if (s.distanceFromOriginKm != null && s.distanceFromOriginKm! > 0) {
      meta.add('${s.distanceFromOriginKm!.toStringAsFixed(0)} km');
    }
    return meta.isEmpty ? namePart : '$namePart • ${meta.join(' • ')}';
  }

  List<RouteStop> _sortedRouteStops(BusRoute? route) {
    if (route == null || route.stops.isEmpty) return const [];
    return List<RouteStop>.from(route.stops)
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  }

  List<RouteStop> _dedupeStops(List<RouteStop> raw) {
    final seen = <String>{};
    final out = <RouteStop>[];
    for (final s in raw) {
      final val = _stopValue(s);
      if (val.isEmpty || !seen.add(val)) continue;
      out.add(s);
    }
    return out;
  }

  List<RouteStop> _computeBoardingStops(BusRoute? route) {
    final stops = _sortedRouteStops(route);
    if (stops.isEmpty) return const [];
    final explicit = stops.where((s) => s.isBoardingPoint).toList();
    if (explicit.isNotEmpty) return _dedupeStops(explicit);
    return _dedupeStops(stops.length > 1 ? stops.sublist(0, stops.length - 1) : stops);
  }

  RouteStop? _findStopByValue(List<RouteStop> stops, String? value) {
    if (value == null) return null;
    for (final s in stops) {
      if (_stopValue(s) == value) return s;
    }
    return null;
  }

  List<RouteStop> _computeDropStops(BusRoute? route, String? boardingValue) {
    final stops = _sortedRouteStops(route);
    if (stops.isEmpty) return const [];
    final boardingStop = _findStopByValue(stops, boardingValue);
    final minOrder = boardingStop?.orderIndex ?? stops.first.orderIndex;

    final forwardDrops = stops
        .where((s) =>
            s.isDropPoint &&
            s.orderIndex > minOrder &&
            _stopValue(s) != boardingValue)
        .toList();
    if (forwardDrops.isNotEmpty) return _dedupeStops(forwardDrops);

    final fallbackForward = stops
        .where((s) => s.orderIndex > minOrder && _stopValue(s) != boardingValue)
        .toList();
    if (fallbackForward.isNotEmpty) return _dedupeStops(fallbackForward);
    return _dedupeStops(stops.where((s) => s.isDropPoint).toList());
  }

  String _tripLabel(Trip trip) {
    final matchedRoute = _routes.where((r) => r.id == trip.routeId).firstOrNull;
    final matchedBus = _buses.where((b) => b.id == trip.busId).firstOrNull;
    final routeName = matchedRoute?.name ??
        switch (trip.routeId) {
          'RT001' => 'Surat - Bardoli - Vyara',
          'SURAT_RIRAMPUR' => 'Surat - Rirampur Express',
          _ => trip.routeId,
        };
    final busTag = matchedBus?.busNumber ?? trip.busId;
    final status = trip.status == TripStatus.live ? 'Live' : trip.status.name;
    final effDt = trip.effectiveDepartureTime();
    final delayMin = trip.effectiveDelayMinutes();
    final dateStr =
        '${effDt.day.toString().padLeft(2, '0')}/${effDt.month.toString().padLeft(2, '0')} ${_formatClockTime(effDt)}';
    final delayTag = delayMin > 0 ? ' • +${delayMin}m Late' : '';
    return '$busTag • $routeName ($dateStr • $status$delayTag)';
  }

  Future<void> _openStopSearchModal({
    required String title,
    required List<RouteStop> stops,
    required Trip? trip,
    required ValueChanged<String> onSelected,
  }) async {
    var query = '';
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = query.isEmpty
              ? stops
              : stops
                  .where((s) =>
                      s.name.toLowerCase().contains(query) ||
                      s.nameGuj.toLowerCase().contains(query))
                  .toList();
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            minChildSize: 0.45,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 10),
                      TextField(
                        autofocus: true,
                        onChanged: (v) =>
                            setModalState(() => query = v.trim().toLowerCase()),
                        decoration: const InputDecoration(
                          hintText: 'Search village / stop name...',
                          prefixIcon: Icon(Icons.search, size: 18),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching stop on this route'))
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final stop = filtered[idx];
                            final val = _stopValue(stop);
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 12,
                                backgroundColor: _primaryColor.withValues(alpha: 0.12),
                                child: Text(
                                  '${stop.orderIndex + 1}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _primaryColor),
                                ),
                              ),
                              title: Text(_stopDisplayLabel(stop, trip),
                                  style: const TextStyle(fontSize: 13.5)),
                              onTap: () => Navigator.of(ctx).pop(val),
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
    if (picked != null && mounted) {
      onSelected(picked);
    }
  }

  Future<void> _submitForm() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (_selectedTripId == null) {
      _showSnack('Please select a trip');
      return;
    }
    if (_selectedSeats.isEmpty) {
      _showSnack('Please select at least one sleeper seat');
      return;
    }
    if (_selectedBoarding == null) {
      _showSnack('Please select boarding point');
      return;
    }
    if (_selectedDrop == null) {
      _showSnack('Please select drop point');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final chosenList = _sortedSelectedSeats();
      if (!_isTesting) {
        final latestBooked =
            await FirestoreService.instance.getBookedSeats(_selectedTripId!);
        final conflict = chosenList.where(latestBooked.contains).toList();
        if (conflict.isNotEmpty) {
          if (!mounted) return;
          setState(() {
            _bookedSeats = latestBooked;
            _selectedSeats.removeAll(conflict);
            _isSubmitting = false;
          });
          _showSnack('Seat(s) ${conflict.join(', ')} already booked — please pick another berth.');
          return;
        }
      }

      final bookedSeatLabel = chosenList.join(', ');
      final ticketId = _isTesting
          ? 'TICK-${DateTime.now().millisecondsSinceEpoch % 100000}'
          : await FirestoreService.instance.generateTicketId();

      final trackingUrl = AppConfig.trackingUrl(ticketId);

      final ticket = Ticket(
        id: ticketId,
        tenantId: widget.tenantId,
        tripId: _selectedTripId!,
        passengerName: _nameController.text.trim(),
        passengerPhone: _phoneController.text.trim(),
        seatNumber: bookedSeatLabel,
        boardingPoint: _selectedBoarding!,
        dropPoint: _selectedDrop!,
        qrHash: ticketId,
        trackingUrl: trackingUrl,
        isScanned: false,
        bookedAt: DateTime.now(),
      );

      if (!_isTesting) {
        await FirestoreService.instance.saveTicket(ticket);
      }

      widget.onTicketBooked?.call();

      final tripId = _selectedTripId!;
      final passengerName = _nameController.text.trim();
      final passengerPhone = _phoneController.text.trim();
      final boarding = _selectedBoarding!;
      final drop = _selectedDrop!;

      _nameController.clear();
      _phoneController.clear();
      setState(() {
        _bookedSeats = [..._bookedSeats, ...chosenList];
        _selectedSeats.clear();
        _selectedBoarding = null;
        _selectedDrop = null;
        _isSubmitting = false;
      });

      if (mounted) {
        _showSuccessModal(
          ticketId: ticketId,
          tripId: tripId,
          seatNo: bookedSeatLabel,
          trackingUrl: trackingUrl,
          passengerName: passengerName,
          passengerPhone: passengerPhone,
          boarding: boarding,
          drop: drop,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        _showSnack('Failed to book ticket: $e');
      }
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showSuccessModal({
    required String ticketId,
    required String tripId,
    required String seatNo,
    required String trackingUrl,
    required String passengerName,
    required String passengerPhone,
    required String boarding,
    required String drop,
  }) {
    final printData = TicketPrintData(
      ticketId: ticketId,
      passengerName: passengerName,
      passengerPhone: passengerPhone,
      seatNumber: seatNo,
      tripId: tripId,
      boardingPoint: boarding,
      dropPoint: drop,
      trackingUrl: trackingUrl,
      qrData: trackingUrl,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.green.shade50, shape: BoxShape.circle),
                    child: const Icon(Icons.check_circle, color: Colors.green, size: 48),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Ticket Booked Successfully!',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.black87),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(ticketId, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: QrImageView(
                      data: trackingUrl,
                      version: QrVersions.auto,
                      size: 180.0,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    trackingUrl,
                    style: TextStyle(color: _primaryColor, fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _primaryColor.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _detailRow('Seat', seatNo),
                        _detailRow('Trip', tripId),
                        _detailRow('Boarding', boarding),
                        _detailRow('Drop', drop),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: const Text('Print Ticket', style: TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                          onPressed: () => printTicket(printData),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Share to WA', style: TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                          onPressed: () => _shareWhatsApp(
                            phone: passengerPhone,
                            ticketId: ticketId,
                            seatNo: seatNo,
                            tripId: tripId,
                            trackingUrl: trackingUrl,
                            boarding: boarding,
                            drop: drop,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Dismiss', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _shareWhatsApp({
    required String phone,
    required String ticketId,
    required String seatNo,
    required String tripId,
    required String trackingUrl,
    required String boarding,
    required String drop,
  }) async {
    final formattedPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final message =
        'નમસ્કાર! તમારી બસની ટિકિટ સફળતાપૂર્વક બુક થઈ ગઈ છે.\n'
        'ટિકિટ ID: $ticketId\n'
        'સીટ: $seatNo | ટ્રિપ: $tripId\n'
        'બેસવાનું: $boarding\n'
        'ઉતરવાનું: $drop\n'
        'લાઇવ ટ્રેકિંગ: $trackingUrl';

    final uri = Uri.parse('https://wa.me/$formattedPhone?text=${Uri.encodeComponent(message)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip = _selectedTrip;
    final hasRoute = _selectedTripId != null && _activeRoute != null;
    final boardingStops = hasRoute ? _computeBoardingStops(_activeRoute) : const <RouteStop>[];
    final boardingValues = boardingStops.map(_stopValue).toSet();
    final safeBoarding = boardingValues.contains(_selectedBoarding) ? _selectedBoarding : null;

    final dropStops = hasRoute ? _computeDropStops(_activeRoute, safeBoarding) : const <RouteStop>[];
    final dropValues = dropStops.map(_stopValue).toSet();
    final safeDrop = dropValues.contains(_selectedDrop) ? _selectedDrop : null;

    final selectedBoardingStop = _findStopByValue(boardingStops, safeBoarding);
    final selectedDropStop = _findStopByValue(dropStops, safeDrop);

    final tripSelector = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: _trips.any((t) => t.id == _selectedTripId) ? _selectedTripId : null,
            isExpanded: true,
            menuMaxHeight: 360,
            decoration: const InputDecoration(
              labelText: 'Select Scheduled Trip Route',
              prefixIcon: Icon(Icons.route_outlined),
              border: OutlineInputBorder(),
            ),
            items: _trips
                .map((t) => DropdownMenuItem(
                      value: t.id,
                      child: Text(_tripLabel(t), overflow: TextOverflow.ellipsis),
                    ))
                .toList(),
            onChanged: (value) {
              setState(() {
                _selectedTripId = value;
                _selectedSeats.clear();
                _selectedBoarding = null;
                _selectedDrop = null;
              });
              if (value != null) _onTripSelected(value);
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 54,
          child: IconButton(
            tooltip: 'Refresh Trips & Routes',
            onPressed: _loadTrips,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
      ],
    );

    final boardingField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: safeBoarding,
          isExpanded: true,
          menuMaxHeight: 360,
          hint: Text(
            hasRoute ? 'Choose boarding stop' : 'Select trip route above first',
            overflow: TextOverflow.ellipsis,
          ),
          decoration: const InputDecoration(
            labelText: 'Boarding Point (બેસવાનું)',
            prefixIcon: Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(),
          ),
          items: boardingStops
              .map((s) => DropdownMenuItem(
                    value: _stopValue(s),
                    child: Text(
                      _stopDisplayLabel(s, activeTrip),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(),
          onChanged: hasRoute
              ? (v) {
                  setState(() {
                    _selectedBoarding = v;
                    final nextDrops =
                        _computeDropStops(_activeRoute, v).map(_stopValue).toSet();
                    if (_selectedDrop != null && !nextDrops.contains(_selectedDrop)) {
                      _selectedDrop = null;
                    }
                  });
                }
              : null,
        ),
        if (hasRoute && boardingStops.length > 8)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.search, size: 15),
              label: Text('Search (${boardingStops.length} stops)',
                  style: const TextStyle(fontSize: 11.5)),
              onPressed: () => _openStopSearchModal(
                title: 'Search Boarding Stop (બેસવાનું)',
                stops: boardingStops,
                trip: activeTrip,
                onSelected: (v) {
                  setState(() {
                    _selectedBoarding = v;
                    final nextDrops =
                        _computeDropStops(_activeRoute, v).map(_stopValue).toSet();
                    if (_selectedDrop != null && !nextDrops.contains(_selectedDrop)) {
                      _selectedDrop = null;
                    }
                  });
                },
              ),
            ),
          ),
      ],
    );

    final dropField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: safeDrop,
          isExpanded: true,
          menuMaxHeight: 360,
          hint: Text(
            !hasRoute
                ? 'Select trip route above first'
                : (safeBoarding == null
                    ? 'Choose drop stop'
                    : 'Stops after $safeBoarding'),
            overflow: TextOverflow.ellipsis,
          ),
          decoration: const InputDecoration(
            labelText: 'Drop Point (ઉતરવાનું ગામ)',
            prefixIcon: Icon(Icons.flag_outlined),
            border: OutlineInputBorder(),
          ),
          items: dropStops
              .map((s) => DropdownMenuItem(
                    value: _stopValue(s),
                    child: Text(
                      _stopDisplayLabel(s, activeTrip),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(),
          onChanged: hasRoute ? (v) => setState(() => _selectedDrop = v) : null,
        ),
        if (hasRoute && dropStops.length > 8)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.search, size: 15),
              label: Text('Search (${dropStops.length} stops)',
                  style: const TextStyle(fontSize: 11.5)),
              onPressed: () => _openStopSearchModal(
                title: 'Search Drop Stop (ઉતરવાનું ગામ)',
                stops: dropStops,
                trip: activeTrip,
                onSelected: (v) => setState(() => _selectedDrop = v),
              ),
            ),
          ),
      ],
    );

    final nameField = TextFormField(
      controller: _nameController,
      decoration: const InputDecoration(
        labelText: 'Passenger Name (પેસેન્જર નામ)',
        prefixIcon: Icon(Icons.person_outline),
        border: OutlineInputBorder(),
      ),
      validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter passenger name' : null,
    );

    final phoneField = TextFormField(
      controller: _phoneController,
      keyboardType: TextInputType.phone,
      decoration: const InputDecoration(
        labelText: 'Phone Number (મોબાઇલ)',
        prefixIcon: Icon(Icons.phone_outlined),
        border: OutlineInputBorder(),
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'Please enter phone number';
        if (v.trim().length < 8) return 'Enter a valid phone number';
        return null;
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 560;

        return Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step 1: Select Bus & Scheduled Trip Route FIRST
              if (_loadingTrips)
                const Center(child: CircularProgressIndicator())
              else
                tripSelector,
              const SizedBox(height: 12),
              if (!hasRoute)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, size: 18, color: Colors.amber.shade900),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'પહેલા ઉપરથી Bus & Scheduled Trip Route પસંદ કરો — તે રૂટ મુજબ જ Boarding અને Drop સ્ટોપ ખુલશે.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _primaryColor.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _primaryColor.withValues(alpha: 0.25)),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.alt_route, size: 16, color: _primaryColor),
                          const SizedBox(width: 6),
                          Text(
                            '${_activeRoute!.origin} → ${_activeRoute!.destination}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: _primaryColor,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '• ${boardingStops.length} Boarding / ${dropStops.length} Drop stops'
                        '${_activeRoute!.totalDistanceKm != null ? ' • ${_activeRoute!.totalDistanceKm!.toStringAsFixed(0)} km' : ''}'
                        '${_activeRoute!.estimatedDurationMinutes != null ? ' • ~${RouteDiscoveryService.formatDuration(_activeRoute!.estimatedDurationMinutes!)}' : ''}',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              if (hasRoute && activeTrip != null && activeTrip.effectiveDelayMinutes() > 0) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_send_rounded,
                          size: 16, color: Colors.amber.shade900),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'બસ +${activeTrip.effectiveDelayMinutes()} min મોડી છે (Scheduled: ${_formatClockTime(activeTrip.startDateTime)} → Actual: ${_formatClockTime(activeTrip.effectiveDepartureTime())}) — બધા સ્ટોપનો સમય અપડેટ કરેલ છે.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Step 2: Route-ordered Boarding -> Drop
              if (isCompact) ...[
                boardingField,
                const SizedBox(height: 14),
                dropField,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: boardingField),
                    const SizedBox(width: 16),
                    Expanded(child: dropField),
                  ],
                ),
              if (selectedBoardingStop != null && selectedDropStop != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Text(
                    'Journey: ${selectedBoardingStop.name} → ${selectedDropStop.name}'
                    '${(selectedBoardingStop.distanceFromOriginKm != null && selectedDropStop.distanceFromOriginKm != null) ? ' (${(selectedDropStop.distanceFromOriginKm! - selectedBoardingStop.distanceFromOriginKm!).abs().toStringAsFixed(0)} km)' : ''}'
                    '${(selectedBoardingStop.estimatedMinutesFromOrigin != null && selectedDropStop.estimatedMinutesFromOrigin != null) ? ' • ~${RouteDiscoveryService.formatDuration((selectedDropStop.estimatedMinutesFromOrigin! - selectedBoardingStop.estimatedMinutesFromOrigin!).abs())}' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade900,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Step 3: Passenger Name & Phone
              if (isCompact) ...[
                nameField,
                const SizedBox(height: 16),
                phoneField,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: nameField),
                    const SizedBox(width: 16),
                    Expanded(child: phoneField),
                  ],
                ),
              if (_selectedTripId != null) ...[
                const SizedBox(height: 24),
                Text(
                  'Select Seat from Layout Berth (2x1 Sleeper)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.grey.shade800),
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    final matchedBus = activeTrip == null
                        ? null
                        : _buses.where((b) => b.id == activeTrip.busId).firstOrNull;
                    final deckCapacity =
                        (matchedBus != null && matchedBus.totalSeats > 0)
                            ? (matchedBus.totalSeats ~/ 2).clamp(12, 24)
                            : 15;
                    final orderedSelected = _sortedSelectedSeats();
                    final totalCapacity = deckCapacity * 2;
                    final bookedOnTrip = _bookedSeats.toSet().length;
                    final remainingSeats =
                        (totalCapacity - bookedOnTrip).clamp(0, totalCapacity);

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  matchedBus != null
                                      ? '${matchedBus.busNumber} • $remainingSeats/$totalCapacity Seats Free'
                                      : '$remainingSeats/$totalCapacity Seats Free',
                                  style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: orderedSelected.isNotEmpty
                                      ? _primaryColor.withValues(alpha: 0.12)
                                      : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: orderedSelected.isNotEmpty
                                        ? _primaryColor.withValues(alpha: 0.4)
                                        : Colors.grey.shade300,
                                  ),
                                ),
                                child: Text(
                                  orderedSelected.isEmpty
                                      ? 'None Selected'
                                      : '${orderedSelected.length} Seat${orderedSelected.length > 1 ? "s" : ""}: ${orderedSelected.join(", ")}',
                                  style: TextStyle(
                                    color: orderedSelected.isNotEmpty
                                        ? _primaryColor
                                        : Colors.grey.shade600,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (orderedSelected.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final s in orderedSelected)
                                  InputChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(s,
                                        style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold)),
                                    onDeleted: () =>
                                        setState(() => _selectedSeats.remove(s)),
                                  ),
                                if (orderedSelected.length > 1)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () =>
                                        setState(() => _selectedSeats.clear()),
                                    child: const Text('Clear all',
                                        style: TextStyle(fontSize: 11.5)),
                                  ),
                              ],
                            ),
                          ],
                          const Divider(height: 20),
                          SleeperLayout(
                            key: ValueKey('sleeper_${_selectedTripId}_${_bookedSeats.length}'),
                            bookedSeats: _bookedSeats,
                            selectedSeats: _selectedSeats,
                            seatsPerDeck: deckCapacity,
                            multiSelect: true,
                            themeColor: _primaryColor,
                            onSeatSelected: (seatLabel) {
                              setState(() {
                                if (_selectedSeats.contains(seatLabel)) {
                                  _selectedSeats.remove(seatLabel);
                                } else {
                                  _selectedSeats.add(seatLabel);
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isSubmitting ? null : _submitForm,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                        )
                      : const Text(
                          'Confirm Seat & Book Ticket',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
