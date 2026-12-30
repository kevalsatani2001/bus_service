import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/widgets/premium_form_dialog.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:url_launcher/url_launcher.dart';
import 'printer.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';

class TicketBookingForm extends StatefulWidget {
  final String tenantId;
  final Color? themeColor;
  final String? agencyName;
  final VoidCallback? onTicketBooked;
  final int refreshVersion;
  final bool isBookingLocked;

  const TicketBookingForm({
    super.key,
    required this.tenantId,
    this.themeColor,
    this.agencyName,
    this.onTicketBooked,
    this.refreshVersion = 0,
    this.isBookingLocked = false,
  });

  @override
  State<TicketBookingForm> createState() => _TicketBookingFormState();
}

class _TicketBookingFormState extends State<TicketBookingForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _whatsappPhoneController = TextEditingController();
  final _seatFareController = TextEditingController(text: '700');
  final _sofaFareController = TextEditingController();
  final _discountController = TextEditingController();
  final _depositController = TextEditingController(text: '700');
  final _agentNameController = TextEditingController();
  final _commissionController = TextEditingController();
  final _branchWaiveDiscountController = TextEditingController();
  bool _discountIsPercent = false;
  bool _depositCustomEdited = false;
  bool _hasSeparateWhatsapp = false;
  bool _includeGst5 = false;
  String _paymentMode = 'cash';

  String? _selectedTripId;
  final Set<String> _selectedSeats = {};
  bool _usePerSeatStops = false;
  final Map<String, String> _perSeatBoarding = {};
  final Map<String, String> _perSeatDrop = {};
  String? _selectedBoarding;
  String? _selectedDrop;
  List<Trip> _trips = [];
  List<BusRoute> _routes = [];
  List<Bus> _buses = [];
  List<String> _bookedSeats = [];
  BusRoute? _activeRoute;
  bool _activeTripsOnly = false;
  bool _loadingTrips = true;
  bool _isSubmitting = false;

  AuthUserSession? _currentSession() {
    try {
      return context.read<AuthBloc>().state.session;
    } catch (_) {
      return null;
    }
  }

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
    _whatsappPhoneController.dispose();
    _seatFareController.dispose();
    _sofaFareController.dispose();
    _discountController.dispose();
    _depositController.dispose();
    _agentNameController.dispose();
    _commissionController.dispose();
    _branchWaiveDiscountController.dispose();
    super.dispose();
  }

  bool get _isBranchUser => _currentSession()?.role == UserRole.branch;
  double get _branchCommPct => _currentSession()?.branchCommissionPercent ?? 0.0;

  ({
    double gross,
    double discountRs,
    double gstAmount,
    double netFare,
    String discountLabel,
    int sofaPairCount,
    double branchMaxComm,
    double branchEarnedComm,
    double mainOfficePayable,
  }) _computePricing() {
    final perSeat = double.tryParse(_seatFareController.text.trim()) ?? 0.0;
    final sofaCustom = double.tryParse(_sofaFareController.text.trim()) ?? 0.0;
    final matchedBus = _selectedTrip == null
        ? null
        : _buses.where((b) => b.id == _selectedTrip!.busId).firstOrNull;
    final isSleeper =
        (matchedBus?.layoutType ?? BusLayoutType.sleeper) == BusLayoutType.sleeper;
    final deckCap = matchedBus == null
        ? 15
        : (matchedBus.totalSeats / 2).ceil().clamp(6, 24);

    int sofaPairCount = 0;
    final counted = <String>{};
    if (isSleeper && _selectedSeats.isNotEmpty) {
      for (final s in _selectedSeats) {
        if (counted.contains(s)) continue;
        final partner = SleeperLayout.doublePartnerFor(s, seatsPerDeck: deckCap);
        if (partner != null && _selectedSeats.contains(partner)) {
          sofaPairCount++;
          counted.add(s);
          counted.add(partner);
        }
      }
    }

    final double gross;
    if (_selectedSeats.isEmpty) {
      gross = perSeat.clamp(0.0, double.infinity);
    } else if (sofaCustom > 0 && sofaPairCount > 0) {
      final singleCount = _selectedSeats.length - (sofaPairCount * 2);
      gross = ((sofaPairCount * sofaCustom) + (singleCount * perSeat))
          .clamp(0.0, double.infinity);
    } else {
      gross = (perSeat * _selectedSeats.length).clamp(0.0, double.infinity);
    }

    if (_isBranchUser) {
      final rawWaived =
          double.tryParse(_branchWaiveDiscountController.text.trim()) ?? 0.0;
      final settlement = Ticket.computeBranchSettlement(
        grossFare: gross,
        commissionPercent: _branchCommPct,
        waivedAsDiscount: rawWaived,
      );
      final gst = _includeGst5 && settlement.netFare > 0
          ? (settlement.netFare * 0.05).roundToDouble()
          : 0.0;
      return (
        gross: gross,
        discountRs: settlement.waivedDiscount,
        gstAmount: gst,
        netFare: settlement.netFare + gst,
        discountLabel: settlement.waivedDiscount > 0 ? 'Comm.' : '',
        sofaPairCount: sofaPairCount,
        branchMaxComm: settlement.maxCommission,
        branchEarnedComm: settlement.branchEarnedCommission,
        mainOfficePayable: settlement.mainAgencyPayable,
      );
    }

    final rawDisc = double.tryParse(_discountController.text.trim()) ?? 0.0;
    final res = Ticket.computeDiscount(
      grossFare: gross,
      value: rawDisc,
      isPercent: _discountIsPercent,
    );
    final gst =
        _includeGst5 && res.netFare > 0 ? (res.netFare * 0.05).roundToDouble() : 0.0;
    return (
      gross: gross,
      discountRs: res.discountRs,
      gstAmount: gst,
      netFare: res.netFare + gst,
      discountLabel: res.label,
      sofaPairCount: sofaPairCount,
      branchMaxComm: 0.0,
      branchEarnedComm: 0.0,
      mainOfficePayable: res.netFare,
    );
  }

  void _syncDepositIfAuto() {
    if (_depositCustomEdited) return;
    final pricing = _computePricing();
    _depositController.text = pricing.netFare.toStringAsFixed(0);
  }

  Color get _primaryColor => widget.themeColor ?? Colors.indigo;
  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Trip? get _selectedTrip =>
      _selectedTripId == null ? null : _trips.where((t) => t.id == _selectedTripId).firstOrNull;

  BusCharterBooking? get _activeTourCharterForSelectedTrip {
    final trip = _selectedTrip;
    if (trip == null || trip.isBusPendingAssign) return null;
    final bus = _buses.where((b) => b.id == trip.busId).firstOrNull;
    return bus?.activeCharterForDate(trip.startDateTime);
  }

  Future<void> _loadTrips({bool forceRefresh = false}) async {
    final results = await Future.wait([
      FirestoreService.instance.getTrips(widget.tenantId, forceRefresh: forceRefresh),
      FirestoreService.instance.getRoutes(widget.tenantId, forceRefresh: forceRefresh),
      FirestoreService.instance.getBuses(widget.tenantId, forceRefresh: forceRefresh),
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
    BusRoute? route;
    if (trip != null) {
      route = _routes.where((r) => r.id == trip.routeId).firstOrNull ??
          await FirestoreService.instance.getRoute(trip.routeId);
    }
    final seats = await FirestoreService.instance.getBookedSeats(
      tripId,
      tenantId: widget.tenantId,
      route: route,
      boardingPoint: _selectedBoarding,
      dropPoint: _selectedDrop,
    );
    if (!mounted) return;
    setState(() {
      _bookedSeats = seats;
      _activeRoute = route;
      if (trip != null && trip.seatFare > 0) {
        _seatFareController.text = trip.seatFare.toStringAsFixed(0);
      } else if (_isBranchUser) {
        _seatFareController.text = '700';
      }
      if (trip != null && trip.doubleSofaFare > 0) {
        _sofaFareController.text = trip.doubleSofaFare.toStringAsFixed(0);
      } else if (_isBranchUser) {
        _sofaFareController.text = '';
      }
      _syncDepositIfAuto();
      final validBoarding = _computeBoardingStops(route).map(_stopValue).toSet();
      if (_selectedBoarding == null || !validBoarding.contains(_selectedBoarding)) {
        _selectedBoarding = null;
      }
      final validDrops = _computeDropStops(route, _selectedBoarding).map(_stopValue).toSet();
      if (_selectedDrop == null || !validDrops.contains(_selectedDrop)) {
        _selectedDrop = null;
      }
      _perSeatBoarding.clear();
      _perSeatDrop.clear();
    });
  }

  Future<void> _refreshSegmentBookedSeats() async {
    final tripId = _selectedTripId;
    if (tripId == null) return;
    final seats = await FirestoreService.instance.getBookedSeats(
      tripId,
      tenantId: widget.tenantId,
      route: _activeRoute,
      boardingPoint: _selectedBoarding,
      dropPoint: _selectedDrop,
      seatBoardings: _usePerSeatStops ? _perSeatBoarding : null,
      seatDrops: _usePerSeatStops ? _perSeatDrop : null,
    );
    if (!mounted) return;
    setState(() {
      _bookedSeats = seats;
      _selectedSeats.removeWhere(seats.contains);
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

  String _tripLabel(Trip trip, AppL10n l10n) {
    final matchedRoute = _routes.where((r) => r.id == trip.routeId).firstOrNull;
    final matchedBus = _buses.where((b) => b.id == trip.busId).firstOrNull;
    final routeName = matchedRoute?.name ??
        switch (trip.routeId) {
          'RT001' => 'Surat - Bardoli - Vyara',
          'SURAT_RIRAMPUR' => 'Surat - Rirampur Express',
          _ => trip.routeId,
        };
    final busTag = matchedBus?.busNumber ?? trip.busId;
    final status = switch (trip.status) {
      TripStatus.live => l10n.statusLiveChip,
      TripStatus.scheduled => l10n.statusScheduledChip,
      TripStatus.completed => l10n.statusDoneChip,
    };
    final effDt = trip.effectiveDepartureTime();
    final delayMin = trip.effectiveDelayMinutes();
    final dateStr =
        '${effDt.day.toString().padLeft(2, '0')}/${effDt.month.toString().padLeft(2, '0')} ${_formatClockTime(effDt)}';
    final delayTag = delayMin > 0 ? ' • ${l10n.lateMinsChip(delayMin)}' : '';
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
                  .where((s) => RouteDiscoveryService.matchesPlaceQuery(
                        query,
                        name: s.name,
                        nameGuj: s.nameGuj,
                      ))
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
                        decoration: InputDecoration(
                          hintText: ctx.l10n.searchStopHint,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(child: Text(ctx.l10n.noMatchingStopRoute))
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

  Future<void> _openTripSearchModal(List<Trip> trips) async {
    var query = '';
    final pickedTripId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final l10n = ctx.l10n;
          final filtered = query.isEmpty
              ? trips
              : trips.where((t) {
                  final r = _routes.where((rt) => rt.id == t.routeId).firstOrNull;
                  final busNum =
                      _buses.where((b) => b.id == t.busId).firstOrNull?.busNumber ??
                          t.busId;
                  if (t.id.toLowerCase().contains(query) ||
                      busNum.toLowerCase().contains(query)) {
                    return true;
                  }
                  if (r != null) {
                    return RouteDiscoveryService.matchesRouteQuery(
                      query,
                      routeName: r.name,
                      routeId: r.id,
                      origin: r.origin,
                      destination: r.destination,
                      stops: r.stops.map((s) => (name: s.name, nameGuj: s.nameGuj)),
                    );
                  }
                  return t.routeId.toLowerCase().contains(query);
                }).toList();
          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            minChildSize: 0.45,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.selectScheduledTripRouteLabel,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        autofocus: true,
                        onChanged: (v) =>
                            setModalState(() => query = v.trim().toLowerCase()),
                        decoration: InputDecoration(
                          hintText: l10n.searchTripRouteHint,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(child: Text(l10n.noMatchingStopRoute))
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final trip = filtered[idx];
                            return ListTile(
                              dense: true,
                              leading: Icon(Icons.directions_bus_rounded,
                                  color: _primaryColor, size: 20),
                              title: Text(_tripLabel(trip, l10n),
                                  style: const TextStyle(fontSize: 13)),
                              onTap: () => Navigator.of(ctx).pop(trip.id),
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
    if (pickedTripId != null) {
      setState(() {
        _selectedTripId = pickedTripId;
        _selectedSeats.clear();
        _selectedBoarding = null;
        _selectedDrop = null;
      });
      _onTripSelected(pickedTripId);
    }
  }

  Future<void> _submitForm() async {
    final l10n = context.l10n;
    if (widget.isBookingLocked) {
      _showSnack(l10n.subscriptionLockedTitle);
      return;
    }
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (_selectedTripId == null) {
      _showSnack(l10n.pleaseSelectTripSnack);
      return;
    }
    final activeCharter = _activeTourCharterForSelectedTrip;
    if (activeCharter != null) {
      final busNum = _buses
              .where((b) => b.id == _selectedTrip!.busId)
              .firstOrNull
              ?.busNumber ??
          _selectedTrip!.busId;
      _showSnack(l10n.tourSeatBookingLockedErr(busNum, activeCharter.destination));
      return;
    }
    if (_selectedSeats.isEmpty) {
      _showSnack(l10n.pleaseSelectSeatSnack);
      return;
    }
    if (_selectedBoarding == null) {
      _showSnack(l10n.pleaseSelectBoardingSnack);
      return;
    }
    if (_selectedDrop == null) {
      _showSnack(l10n.pleaseSelectDropSnack);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final chosenList = _sortedSelectedSeats();
      final seatBoardingOverrides = <String, String>{};
      final seatDropOverrides = <String, String>{};
      if (_usePerSeatStops && chosenList.length >= 2) {
        for (final s in chosenList) {
          final b = _perSeatBoarding[s]?.trim() ?? '';
          final d = _perSeatDrop[s]?.trim() ?? '';
          if (b.isNotEmpty && b != _selectedBoarding) {
            seatBoardingOverrides[s] = b;
          }
          if (d.isNotEmpty && d != _selectedDrop) {
            seatDropOverrides[s] = d;
          }
        }
      }
      if (!_isTesting) {
        final latestBooked = await FirestoreService.instance.getBookedSeats(
          _selectedTripId!,
          tenantId: widget.tenantId,
          route: _activeRoute,
          boardingPoint: _selectedBoarding,
          dropPoint: _selectedDrop,
          seatBoardings: seatBoardingOverrides.isNotEmpty ? seatBoardingOverrides : null,
          seatDrops: seatDropOverrides.isNotEmpty ? seatDropOverrides : null,
          forceRefresh: true,
        );
        final conflict = chosenList.where(latestBooked.contains).toList();
        if (conflict.isNotEmpty) {
          if (!mounted) return;
          setState(() {
            _bookedSeats = latestBooked;
            _selectedSeats.removeAll(conflict);
            _isSubmitting = false;
          });
          _showSnack(l10n.seatsAlreadyBookedSnack(conflict.join(', ')));
          return;
        }
      }

      final bookedSeatLabel = chosenList.join(', ');
      final ticketId = await FirestoreService.instance
          .generateTicketId(tenantId: widget.tenantId);

      final trackingUrl = AppConfig.trackingUrl(ticketId);
      final passengerName = _nameController.text.trim();
      final passengerPhone = _phoneController.text.trim();
      final altWaPhone = _hasSeparateWhatsapp ? _whatsappPhoneController.text.trim() : '';

      final trip = _selectedTrip;
      final matchedBus =
          trip == null ? null : _buses.where((b) => b.id == trip.busId).firstOrNull;
      final busNumber = (trip != null && trip.isBusPendingAssign)
          ? ''
          : (matchedBus?.busNumber ?? trip?.busId ?? '');
      final routeName = _activeRoute?.name ?? trip?.routeId ?? '';
      final depDt = trip?.effectiveDepartureTime();
      final depLabel = depDt != null
          ? '${depDt.day.toString().padLeft(2, '0')}/${depDt.month.toString().padLeft(2, '0')} ${_formatClockTime(depDt)}'
          : '';
      final boardingStop = _findStopByValue(_computeBoardingStops(_activeRoute), _selectedBoarding);
      final pickupTimeLabel = (depDt != null && boardingStop?.estimatedMinutesFromOrigin != null)
          ? _formatClockTime(depDt.add(Duration(minutes: boardingStop!.estimatedMinutesFromOrigin!)))
          : depLabel;

      final pricing = _computePricing();
      final totalFare = pricing.netFare;
      final parsedDepositText = _depositController.text.trim();
      final rawDeposit = parsedDepositText.isEmpty
          ? (_depositCustomEdited ? 0.0 : totalFare)
          : double.tryParse(parsedDepositText);
      if (rawDeposit == null || rawDeposit < 0) {
        setState(() => _isSubmitting = false);
        _showSnack(l10n.depositNegativeErr);
        return;
      }
      if (totalFare > 0 && rawDeposit > totalFare) {
        setState(() => _isSubmitting = false);
        _showSnack(l10n.depositExceedsFareErr(totalFare));
        return;
      }
      final paidAmount = rawDeposit;
      final balanceDue =
          (totalFare - paidAmount) < 0 ? 0.0 : (totalFare - paidAmount);
      final session = _currentSession();
      final isBranchUser = session?.role == UserRole.branch;
      final autoBranchId = session?.uid ?? '';
      final autoBranchName = isBranchUser
          ? session!.effectiveBranchName
          : (session?.role == UserRole.agent ? l10n.mainOfficeLabel : '');
      final typedAgent = _agentNameController.text.trim();
      final agentName = isBranchUser
          ? session!.effectiveBranchName
          : typedAgent;
      final agentComm = isBranchUser
          ? pricing.branchEarnedComm
          : (double.tryParse(_commissionController.text.trim()) ?? 0.0)
              .clamp(0.0, totalFare > 0 ? totalFare : double.infinity);
      final bookedPaymentMode = _paymentMode;
      final now = DateTime.now();

      final ticket = Ticket(
        id: ticketId,
        tenantId: widget.tenantId,
        tripId: _selectedTripId!,
        passengerName: passengerName,
        passengerPhone: passengerPhone,
        whatsappPhone: altWaPhone,
        seatNumber: bookedSeatLabel,
        boardingPoint: _selectedBoarding!,
        dropPoint: _selectedDrop!,
        qrHash: ticketId,
        trackingUrl: trackingUrl,
        isScanned: false,
        bookedAt: now,
        fareAmount: totalFare,
        paidAmount: paidAmount,
        discountAmount: pricing.discountRs,
        discountLabel: pricing.discountLabel,
        seatBoardings: seatBoardingOverrides,
        seatDrops: seatDropOverrides,
        paymentMode: bookedPaymentMode,
        bookingAgentName: agentName,
        branchId: autoBranchId,
        branchName: autoBranchName,
        agentCommission: agentComm,
        gstAmount: pricing.gstAmount,
        modificationHistory: [
          TicketChangeLog(
            timestamp: now,
            action: 'booked',
            summary:
                'Booked $bookedSeatLabel${totalFare > 0 ? " (Net ₹${totalFare.toStringAsFixed(0)}${pricing.discountRs > 0 ? ", Disc -₹${pricing.discountRs.toStringAsFixed(0)}" : ""} • ${bookedPaymentMode.toUpperCase()} Paid ₹${paidAmount.toStringAsFixed(0)} • Due ₹${balanceDue.toStringAsFixed(0)})" : ""}',
          ),
        ],
      );

      if (!_isTesting) {
        await FirestoreService.instance.saveTicket(ticket);
      }

      widget.onTicketBooked?.call();

      final tripId = _selectedTripId!;
      final boarding = _selectedBoarding!;
      final drop = _selectedDrop!;

      _nameController.clear();
      _phoneController.clear();
      _whatsappPhoneController.clear();
      _discountController.clear();
      _commissionController.clear();
      _branchWaiveDiscountController.clear();
      setState(() {
        _hasSeparateWhatsapp = false;
        _discountIsPercent = false;
        _depositCustomEdited = false;
        _includeGst5 = false;
        _paymentMode = 'cash';
        _usePerSeatStops = false;
        _perSeatBoarding.clear();
        _perSeatDrop.clear();
        _bookedSeats = [..._bookedSeats, ...chosenList];
        _selectedSeats.clear();
        _syncDepositIfAuto();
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
          whatsappPhone: altWaPhone,
          boarding: boarding,
          drop: drop,
          busNumber: busNumber,
          routeName: routeName,
          departureTimeLabel: depLabel,
          boardingTimeLabel: pickupTimeLabel,
          fareAmount: totalFare,
          paidAmount: paidAmount,
          discountAmount: pricing.discountRs,
          discountLabel: pricing.discountLabel,
          paymentMode: bookedPaymentMode,
          gstAmount: pricing.gstAmount,
          branchName: autoBranchName,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        _showSnack(l10n.failedBookTicketSnack(e));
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
    String whatsappPhone = '',
    required String boarding,
    required String drop,
    String busNumber = '',
    String routeName = '',
    String departureTimeLabel = '',
    String boardingTimeLabel = '',
    double fareAmount = 0.0,
    double paidAmount = 0.0,
    double discountAmount = 0.0,
    String discountLabel = '',
    String paymentMode = 'cash',
    double gstAmount = 0.0,
    String branchName = '',
  }) {
    final l10n = context.l10n;
    final basePrintData = TicketPrintData(
      ticketId: ticketId,
      passengerName: passengerName,
      passengerPhone: passengerPhone,
      whatsappPhone: whatsappPhone,
      seatNumber: seatNo,
      tripId: tripId,
      boardingPoint: boarding,
      dropPoint: drop,
      trackingUrl: trackingUrl,
      qrData: trackingUrl,
      agencyName: widget.agencyName ?? l10n.travelAgencyFallback,
      busNumber: busNumber,
      routeName: routeName,
      departureTimeLabel: departureTimeLabel,
      boardingTimeLabel: boardingTimeLabel,
      fareAmount: fareAmount,
      paidAmount: paidAmount,
      discountAmount: discountAmount,
      discountLabel: discountLabel,
      paymentMode: paymentMode,
      gstAmount: gstAmount,
      branchName: branchName,
    );

    final waController = TextEditingController(
      text: whatsappPhone.trim().isNotEmpty ? whatsappPhone.trim() : passengerPhone,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final currentPrintData = TicketPrintData(
              ticketId: basePrintData.ticketId,
              passengerName: basePrintData.passengerName,
              passengerPhone: basePrintData.passengerPhone,
              whatsappPhone: waController.text.trim(),
              seatNumber: basePrintData.seatNumber,
              tripId: basePrintData.tripId,
              boardingPoint: basePrintData.boardingPoint,
              dropPoint: basePrintData.dropPoint,
              trackingUrl: basePrintData.trackingUrl,
              qrData: basePrintData.qrData,
              agencyName: basePrintData.agencyName,
              busNumber: basePrintData.busNumber,
              routeName: basePrintData.routeName,
              departureTimeLabel: basePrintData.departureTimeLabel,
              boardingTimeLabel: basePrintData.boardingTimeLabel,
              fareAmount: basePrintData.fareAmount,
              paidAmount: basePrintData.paidAmount,
              discountAmount: basePrintData.discountAmount,
              discountLabel: basePrintData.discountLabel,
              paymentMode: basePrintData.paymentMode,
              gstAmount: basePrintData.gstAmount,
              branchName: basePrintData.branchName,
            );

            return Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  decoration: AppDesign.cardDecoration(radius: 28, shadowColor: _primaryColor),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppDesign.glowingIconBox(
                          icon: Icons.verified_rounded,
                          color: AppDesign.emerald,
                          size: 58,
                          iconSize: 30,
                          radius: 18,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l10n.ticketBookedSuccessTitle,
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19.5, color: AppDesign.inkOf(context), letterSpacing: -0.3),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        AppDesign.statusBadge(label: l10n.ticketPassReadyBadge(ticketId), color: _primaryColor),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppDesign.borderOf(context)),
                          ),
                          child: QrImageView(
                            data: trackingUrl,
                            version: QrVersions.auto,
                            size: 160.0,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          trackingUrl,
                          style: TextStyle(color: _primaryColor, fontSize: 11, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        AppDesign.ticketPerforation(holeColor: AppDesign.canvas, dashColor: AppDesign.border),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _primaryColor.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _primaryColor.withValues(alpha: 0.16)),
                          ),
                          child: Column(
                            children: [
                              _detailRow(l10n.seatDetailKey, seatNo),
                              _detailRow(
                                l10n.busNoDetailKey,
                                busNumber.isNotEmpty
                                    ? busNumber
                                    : l10n.busPendingTripDayBadge,
                              ),
                              if (departureTimeLabel.isNotEmpty) _detailRow(l10n.departureDetailKey, departureTimeLabel),
                              _detailRow(l10n.tripDetailKey, tripId),
                              _detailRow(l10n.boardingTabLabel, boardingTimeLabel.isNotEmpty ? '$boarding ($boardingTimeLabel)' : boarding),
                              _detailRow(l10n.dropTabLabel, drop),
                              if (discountAmount > 0)
                                _detailRow(
                                  l10n.discountFieldLabel,
                                  l10n.discountSummaryPill(
                                    discountAmount,
                                    discountLabel,
                                  ),
                                ),
                              if (fareAmount > 0)
                                _detailRow(
                                  l10n.balanceDueTitle,
                                  l10n.paidVsDueSummary(
                                    fareAmount,
                                    paidAmount,
                                    (fareAmount - paidAmount) < 0 ? 0 : (fareAmount - paidAmount),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Editable target WhatsApp number (supports alternate number cleanly)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.whatsappSendNumberLabel,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (waController.text.trim() != passengerPhone && passengerPhone.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: () => setDialogState(() => waController.text = passengerPhone),
                                      child: Text(
                                        l10n.resetBtn,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF15803D)),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: waController,
                                keyboardType: TextInputType.phone,
                                onChanged: (_) => setDialogState(() {}),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  hintText: l10n.enterDiffWhatsappHint,
                                  prefixIcon: const Icon(Icons.phone_android_rounded, size: 17, color: Color(0xFF16A34A)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                                label: Text(l10n.downloadSharePdfBtn, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                                onPressed: () => shareTicketPdf(currentPrintData),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.print_outlined, size: 17),
                                label: Text(l10n.printTicketBtn, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                                onPressed: () => printTicket(currentPrintData),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.share_rounded, size: 18),
                            label: Text(l10n.shareToWaBtn, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                            onPressed: () => _shareWhatsApp(
                              printData: currentPrintData,
                              phone: waController.text.trim().isNotEmpty
                                  ? waController.text.trim()
                                  : passengerPhone,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: Text(l10n.dismiss, style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(waController.dispose);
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
    required TicketPrintData printData,
    required String phone,
  }) async {
    final l10n = context.l10n;
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      digits = '91$digits';
    }
    final busInfo = printData.busNumber.isNotEmpty
        ? '\n${l10n.busNoDetailKey}: ${printData.busNumber}'
        : '';
    final timeInfo = printData.boardingTimeLabel.isNotEmpty
        ? '\n${l10n.departureDetailKey}: ${printData.boardingTimeLabel}'
        : (printData.departureTimeLabel.isNotEmpty
            ? '\n${l10n.departureDetailKey}: ${printData.departureTimeLabel}'
            : '');
    final message = l10n.whatsappTicketMemoMsg(
      ticketId: printData.ticketId,
      busInfo: busInfo,
      seatNo: printData.seatNumber,
      tripId: printData.tripId,
      boarding: printData.boardingPoint,
      timeInfo: timeInfo,
      drop: printData.dropPoint,
      trackingUrl: printData.trackingUrl,
    );

    final handledDirectPdf = await sharePdfToWhatsApp(
      printData,
      targetPhone: digits,
      message: message,
    );
    if (handledDirectPdf) return;

    final encodedMsg = Uri.encodeComponent(message);
    final waWebUri = Uri.parse(
      digits.isNotEmpty
          ? 'https://wa.me/$digits?text=$encodedMsg'
          : 'https://wa.me/?text=$encodedMsg',
    );
    var launched = false;
    try {
      launched = await launchUrl(waWebUri, mode: LaunchMode.externalApplication);
    } catch (_) {}

    if (!mounted) return;
    if (launched) {
      _showSnack(l10n.pdfDownloadedAttachWaSnack);
    } else {
      _showSnack(l10n.couldNotOpenWaPdfSnack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visibleTrips = _activeTripsOnly
        ? _trips.where((t) => t.status != TripStatus.completed).toList()
        : _trips;
    final completedTripCount =
        _trips.where((t) => t.status == TripStatus.completed).length;

    final tripSelector = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (completedTripCount > 0 && visibleTrips.length < _trips.length ||
            completedTripCount > 0) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AppDesign.filterChipPill(
                  context,
                  label: l10n.filterAll,
                  count: _trips.length,
                  selected: !_activeTripsOnly,
                  accent: _primaryColor,
                  onTap: () => setState(() => _activeTripsOnly = false),
                ),
                const SizedBox(width: 6),
                AppDesign.filterChipPill(
                  context,
                  label: l10n.filterActiveTripsOnlyChip,
                  count: _trips.length - completedTripCount,
                  selected: _activeTripsOnly,
                  accent: AppDesign.emerald,
                  onTap: () => setState(() {
                    _activeTripsOnly = true;
                    final next = _trips
                        .where((t) => t.status != TripStatus.completed)
                        .toList();
                    if (next.isNotEmpty &&
                        !next.any((t) => t.id == _selectedTripId)) {
                      _selectedTripId = next.first.id;
                      _onTripSelected(next.first.id);
                    }
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: visibleTrips.any((t) => t.id == _selectedTripId)
                    ? _selectedTripId
                    : null,
                isExpanded: true,
                menuMaxHeight: 360,
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.selectScheduledTripRouteLabel,
                  prefixIcon: Icons.route_outlined,
                  accent: _primaryColor,
                ),
                items: visibleTrips
                    .map((t) => DropdownMenuItem(
                          value: t.id,
                          child: Text(_tripLabel(t, l10n), overflow: TextOverflow.ellipsis),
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
                tooltip: l10n.searchTripRouteHint,
                style: IconButton.styleFrom(
                  backgroundColor:
                      _primaryColor.withValues(alpha: isDark ? 0.16 : 0.08),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _openTripSearchModal(visibleTrips),
                icon: Icon(Icons.search_rounded, color: _primaryColor),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 54,
              child: IconButton(
                tooltip: l10n.refreshTripsRoutesTooltip,
                style: IconButton.styleFrom(
                  backgroundColor:
                      _primaryColor.withValues(alpha: isDark ? 0.16 : 0.08),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _loadTrips(forceRefresh: true),
                icon: Icon(Icons.refresh_rounded, color: _primaryColor),
              ),
            ),
          ],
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
            hasRoute
                ? l10n.chooseBoardingStopHint
                : l10n.selectTripRouteAboveFirstHint,
            overflow: TextOverflow.ellipsis,
          ),
          decoration: premiumInputDecoration(
            context,
            label: l10n.boardingPointLabel,
            prefixIcon: Icons.location_on_outlined,
            accent: _primaryColor,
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
                  _refreshSegmentBookedSeats();
                }
              : null,
        ),
        if (hasRoute && boardingStops.length > 3)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.search, size: 15),
              label: Text(l10n.searchStopsCountBtn(boardingStops.length),
                  style: const TextStyle(fontSize: 11.5)),
              onPressed: () => _openStopSearchModal(
                title: l10n.searchBoardingStopTitle,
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
                  _refreshSegmentBookedSeats();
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
                ? l10n.selectTripRouteAboveFirstHint
                : (safeBoarding == null
                    ? l10n.chooseDropStopHint
                    : l10n.stopsAfterHint(safeBoarding)),
            overflow: TextOverflow.ellipsis,
          ),
          decoration: premiumInputDecoration(
            context,
            label: l10n.dropPointLabel,
            prefixIcon: Icons.flag_outlined,
            accent: _primaryColor,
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
          onChanged: hasRoute
              ? (v) {
                  setState(() => _selectedDrop = v);
                  _refreshSegmentBookedSeats();
                }
              : null,
        ),
        if (hasRoute && dropStops.length > 3)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.search, size: 15),
              label: Text(l10n.searchStopsCountBtn(dropStops.length),
                  style: const TextStyle(fontSize: 11.5)),
              onPressed: () => _openStopSearchModal(
                title: l10n.searchDropStopTitle,
                stops: dropStops,
                trip: activeTrip,
                onSelected: (v) {
                  setState(() => _selectedDrop = v);
                  _refreshSegmentBookedSeats();
                },
              ),
            ),
          ),
      ],
    );

    final nameField = TextFormField(
      controller: _nameController,
      decoration: premiumInputDecoration(
        context,
        label: l10n.passengerNameLabel,
        prefixIcon: Icons.person_outline,
        accent: _primaryColor,
      ),
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? l10n.enterPassengerNameError : null,
    );

    final phoneField = TextFormField(
      controller: _phoneController,
      keyboardType: TextInputType.phone,
      decoration: premiumInputDecoration(
        context,
        label: l10n.phoneNumberLabel,
        prefixIcon: Icons.phone_outlined,
        accent: _primaryColor,
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return l10n.enterPhoneNumberError;
        if (v.trim().length < 8) return l10n.enterValidPhoneError;
        return null;
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTwoColumnStudio =
            constraints.maxWidth >= 880 && _selectedTripId != null;
        final isCompact = isTwoColumnStudio || constraints.maxWidth < 560;

        final selectedTourCharter = _activeTourCharterForSelectedTrip;
        final submitBtn = AppDesign.primaryButton(
          label: selectedTourCharter != null
              ? l10n.tourLockedBannerTitle
              : l10n.confirmSeatBookTicketBtn,
          color: selectedTourCharter != null ? AppDesign.coral : _primaryColor,
          icon: selectedTourCharter != null
              ? Icons.lock_clock_rounded
              : Icons.confirmation_number_rounded,
          loading: _isSubmitting,
          onPressed: selectedTourCharter != null ? null : _submitForm,
        );

        final Widget? seatSelectorSection = _selectedTripId == null
            ? null
            : Builder(
                builder: (context) {
                  final matchedBus = activeTrip == null
                      ? null
                      : _buses.where((b) => b.id == activeTrip.busId).firstOrNull;
                  final activeTourCharter = activeTrip == null
                      ? null
                      : matchedBus?.activeCharterForDate(activeTrip.startDateTime);
                  final isTbaSeater =
                      activeTrip?.busId == Trip.tbaSeaterBusId;
                  final isSeater = matchedBus != null
                      ? matchedBus.layoutType == BusLayoutType.seater
                      : isTbaSeater;
                  final busLabel = matchedBus != null
                      ? matchedBus.busNumber
                      : (activeTrip != null && activeTrip.isBusPendingAssign
                          ? l10n.busPendingTripDayBadge
                          : activeTrip?.busId);
                  final deckCapacity =
                      (matchedBus != null && matchedBus.totalSeats > 0)
                          ? (matchedBus.totalSeats ~/ 2).clamp(
                              Bus.minSleeperSeats ~/ 2,
                              Bus.maxSleeperSeats ~/ 2,
                            )
                          : 18;
                  final seaterTotal =
                      (matchedBus != null && matchedBus.totalSeats > 0)
                          ? matchedBus.totalSeats.clamp(
                              Bus.minSeaterSeats,
                              Bus.maxSeaterSeats,
                            )
                          : 40;
                  final orderedSelected = _sortedSelectedSeats();
                  final totalCapacity = isSeater ? seaterTotal : deckCapacity * 2;
                  final bookedOnTrip = _bookedSeats.toSet().length;
                  final remainingSeats =
                      (totalCapacity - bookedOnTrip).clamp(0, totalCapacity);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSeater
                            ? l10n.selectSeatFrom2x2Seater
                            : l10n.selectSeatFrom2x1Sleeper,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppDesign.inkOf(context)),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceOf(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppDesign.borderOf(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.seatsFreeBanner(
                                      busLabel,
                                      remainingSeats,
                                      totalCapacity,
                                    ),
                                    style: TextStyle(
                                        color: AppDesign.inkMutedOf(context),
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
                                        ? _primaryColor.withValues(alpha: 0.14)
                                        : AppDesign.surfaceSubtleOf(context),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: orderedSelected.isNotEmpty
                                          ? _primaryColor.withValues(alpha: 0.45)
                                          : AppDesign.borderOf(context),
                                    ),
                                  ),
                                  child: Text(
                                    orderedSelected.isEmpty
                                        ? l10n.noneSelected
                                        : l10n.selectedSeatsCount(
                                            orderedSelected.length,
                                            orderedSelected.join(', '),
                                          ),
                                    style: TextStyle(
                                      color: orderedSelected.isNotEmpty
                                          ? _primaryColor
                                          : AppDesign.inkMutedOf(context),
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
                                      child: Text(l10n.clearAllBtn,
                                          style: const TextStyle(fontSize: 11.5)),
                                    ),
                                ],
                              ),
                            ],
                            if (activeTourCharter != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppDesign.coral.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppDesign.coral.withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.tour_rounded,
                                      color: AppDesign.coral,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            l10n.tourLockedBannerTitle,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 13.5,
                                              color: AppDesign.coral,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            l10n.tourLockedBannerBody(
                                              matchedBus?.busNumber ?? activeTrip!.busId,
                                              activeTourCharter.destination,
                                              '${BusCharterBooking.dateKey(activeTourCharter.startDate)} → ${BusCharterBooking.dateKey(activeTourCharter.endDate)}',
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: AppDesign.inkOf(context),
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const Divider(height: 20),
                            IgnorePointer(
                              ignoring: activeTourCharter != null,
                              child: Opacity(
                                opacity: activeTourCharter != null ? 0.42 : 1.0,
                                child: SleeperLayout(
                                  key: ValueKey(
                                      'sleeper_${_selectedTripId}_${matchedBus?.layoutType.name}_${_bookedSeats.length}_${activeTrip?.activeHeldSeatSet().length ?? 0}_${activeTourCharter?.id ?? ''}'),
                                  bookedSeats: _bookedSeats,
                                  heldSeats:
                                      activeTrip?.activeHeldSeatSet() ?? const {},
                                  selectedSeats: _selectedSeats,
                                  seatsPerDeck: deckCapacity,
                                  layoutType:
                                      matchedBus?.layoutType ?? BusLayoutType.sleeper,
                                  totalSeaterSeats: seaterTotal,
                                  multiSelect: true,
                                  showBothDecksOnWide: true,
                                  themeColor: _primaryColor,
                                  onSeatSelected: (_) {},
                                  onSeatsChanged: (nextSet) {
                                    setState(() {
                                      _selectedSeats
                                        ..clear()
                                        ..addAll(nextSet);
                                      _syncDepositIfAuto();
                                    });
                                  },
                                ),
                              ),
                            ),
                            if (_selectedTripId != null &&
                                (orderedSelected.isNotEmpty ||
                                    (activeTrip
                                            ?.activeHeldSeatSet()
                                            .isNotEmpty ??
                                        false))) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (orderedSelected.isNotEmpty)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.hourglass_bottom_rounded,
                                        size: 15,
                                      ),
                                      label: Text(
                                        l10n.holdSeats15mBtn,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onPressed: () async {
                                        final until = DateTime.now()
                                            .add(const Duration(minutes: 15));
                                        final holds = orderedSelected
                                            .map((s) => SeatHold(
                                                  seat: s,
                                                  heldUntil: until,
                                                  note: _nameController.text
                                                      .trim(),
                                                ))
                                            .toList();
                                        final updated = await FirestoreService
                                            .instance
                                            .holdTripSeats(
                                                _selectedTripId!, holds);
                                        if (!mounted) return;
                                        setState(() {
                                          if (updated != null) {
                                            _trips = _trips
                                                .map((t) =>
                                                    t.id == updated.id
                                                        ? updated
                                                        : t)
                                                .toList();
                                          }
                                          _selectedSeats.clear();
                                        });
                                        _showSnack(
                                            l10n.seatsHeldSnack(holds.length));
                                      },
                                    ),
                                  if (activeTrip
                                          ?.activeHeldSeatSet()
                                          .isNotEmpty ??
                                      false)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.lock_open_rounded,
                                        size: 15,
                                      ),
                                      label: Text(
                                        '${l10n.releaseHoldsBtn} (${activeTrip!.activeHeldSeatSet().length})',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onPressed: () async {
                                        Trip? latestTrip = activeTrip;
                                        for (final s in activeTrip
                                            .activeHeldSeatSet()) {
                                          latestTrip = await FirestoreService
                                              .instance
                                              .releaseTripSeatHold(
                                                  _selectedTripId!, s);
                                        }
                                        if (!mounted) return;
                                        setState(() {
                                          if (latestTrip != null) {
                                            _trips = _trips
                                                .map((t) =>
                                                    t.id == latestTrip!.id
                                                        ? latestTrip
                                                        : t)
                                                .toList();
                                          }
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              );

        final formStepsColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
              // Step 1: Select Bus & Scheduled Trip Route FIRST
              PremiumFormSection(
                title: l10n.tripAndRouteSection,
                icon: Icons.route_rounded,
                accent: _primaryColor,
                children: [
                  if (_loadingTrips)
                    const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                  else
                    tripSelector,
                  const SizedBox(height: 12),
                  if (!hasRoute)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.amber.withValues(alpha: 0.14) : Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.amber.withValues(alpha: 0.35) : Colors.amber.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 18,
                            color: isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.selectRouteAboveInfo,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.amber.shade100 : Colors.amber.shade900,
                              ),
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
                        color: _primaryColor.withValues(alpha: isDark ? 0.16 : 0.07),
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
                            l10n.stopsKmSummary(
                              boardingStops.length,
                              dropStops.length,
                              _activeRoute!.totalDistanceKm != null
                                  ? ' • ${_activeRoute!.totalDistanceKm!.toStringAsFixed(0)} km'
                                  : '',
                              _activeRoute!.estimatedDurationMinutes != null
                                  ? ' • ~${RouteDiscoveryService.formatDuration(_activeRoute!.estimatedDurationMinutes!)}'
                                  : '',
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? const Color(0xFF94A3B8) : Colors.grey.shade700,
                            ),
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
                        color: isDark ? Colors.amber.withValues(alpha: 0.14) : Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.amber.withValues(alpha: 0.35) : Colors.amber.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.schedule_send_rounded,
                            size: 16,
                            color: isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.busLateBookingBanner(
                                activeTrip.effectiveDelayMinutes(),
                                _formatClockTime(activeTrip.startDateTime),
                                _formatClockTime(activeTrip.effectiveDepartureTime()),
                              ),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.amber.shade100 : Colors.amber.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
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
                    l10n.journeyDistanceSummary(
                      selectedBoardingStop.name,
                      selectedDropStop.name,
                      (selectedBoardingStop.distanceFromOriginKm != null && selectedDropStop.distanceFromOriginKm != null)
                          ? ' (${(selectedBoardingStop.distanceFromOriginKm! - selectedBoardingStop.distanceFromOriginKm!).abs().toStringAsFixed(0)} km)'
                          : '',
                      (selectedBoardingStop.estimatedMinutesFromOrigin != null && selectedDropStop.estimatedMinutesFromOrigin != null)
                          ? ' • ~${RouteDiscoveryService.formatDuration((selectedDropStop.estimatedMinutesFromOrigin! - selectedBoardingStop.estimatedMinutesFromOrigin!).abs())}'
                          : '',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade900,
                    ),
                  ),
                ),
              ],
              if (hasRoute && _selectedSeats.length >= 2) ...[
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() => _usePerSeatStops = !_usePerSeatStops);
                    _refreshSegmentBookedSeats();
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _usePerSeatStops,
                        visualDensity: VisualDensity.compact,
                        activeColor: _primaryColor,
                        onChanged: (v) {
                          setState(() => _usePerSeatStops = v ?? false);
                          _refreshSegmentBookedSeats();
                        },
                      ),
                      Flexible(
                        child: Text(
                          l10n.differentStopsPerSeatQuestion,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_usePerSeatStops)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppDesign.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppDesign.borderOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final seat in _sortedSelectedSeats()) ...[
                          Text(
                            l10n.perSeatStopsTitle(seat),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: boardingValues.contains(_perSeatBoarding[seat])
                                      ? _perSeatBoarding[seat]
                                      : safeBoarding,
                                  isExpanded: true,
                                  decoration: premiumInputDecoration(
                                    context,
                                    label: l10n.boardingPointLabel,
                                    prefixIcon: Icons.location_on_outlined,
                                    accent: _primaryColor,
                                  ),
                                  items: boardingStops
                                      .map((s) => DropdownMenuItem(
                                            value: _stopValue(s),
                                            child: Text(
                                              _stopDisplayLabel(s, activeTrip),
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val == null) return;
                                    setState(() => _perSeatBoarding[seat] = val);
                                    _refreshSegmentBookedSeats();
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: _sortedRouteStops(_activeRoute)
                                          .map(_stopValue)
                                          .contains(_perSeatDrop[seat])
                                      ? _perSeatDrop[seat]
                                      : safeDrop,
                                  isExpanded: true,
                                  decoration: premiumInputDecoration(
                                    context,
                                    label: l10n.dropPointLabel,
                                    prefixIcon: Icons.flag_outlined,
                                    accent: _primaryColor,
                                  ),
                                  items: _sortedRouteStops(_activeRoute)
                                      .map((s) => DropdownMenuItem(
                                            value: _stopValue(s),
                                            child: Text(
                                              _stopDisplayLabel(s, activeTrip),
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val == null) return;
                                    setState(() => _perSeatDrop[seat] = val);
                                    _refreshSegmentBookedSeats();
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 16),

              // Step 3: Passenger Name, Calling Phone & Optional Alternate WhatsApp Number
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
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final pricing = _computePricing();
                final computedTotal = pricing.netFare;
                final rawDeposit = double.tryParse(_depositController.text.trim()) ??
                    (_depositCustomEdited ? 0.0 : computedTotal);
                final clampedDeposit = rawDeposit < 0
                    ? 0.0
                    : (computedTotal > 0 && rawDeposit > computedTotal
                        ? computedTotal
                        : rawDeposit);
                final balanceDue = (computedTotal - clampedDeposit) < 0
                    ? 0.0
                    : (computedTotal - clampedDeposit);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isBranchUser) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF0EA5E9).withValues(alpha: 0.30),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: Color(0xFF0284C7),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.mainOfficeLockedBadge,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0284C7),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    l10n.branchRateLockedHint,
                                    style: TextStyle(
                                      fontSize: 11.2,
                                      color: AppDesign.inkMutedOf(context),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _seatFareController,
                            readOnly: _isBranchUser,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(_syncDepositIfAuto),
                            decoration: premiumInputDecoration(
                              context,
                              label: l10n.perSeatFareLabel,
                              prefixIcon: _isBranchUser
                                  ? Icons.lock_outline_rounded
                                  : Icons.currency_rupee_rounded,
                              accent: _primaryColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _sofaFareController,
                            readOnly: _isBranchUser,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(_syncDepositIfAuto),
                            decoration: premiumInputDecoration(
                              context,
                              label: l10n.doubleSofaRateLabel,
                              hint: 'Auto (2x)',
                              prefixIcon: _isBranchUser
                                  ? Icons.lock_outline_rounded
                                  : Icons.weekend_rounded,
                              accent: _primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _depositController,
                            keyboardType: TextInputType.number,
                            autovalidateMode: AutovalidateMode.onUserInteraction,
                            onChanged: (_) =>
                                setState(() => _depositCustomEdited = true),
                            validator: (val) {
                              final txt = (val ?? '').trim();
                              if (txt.isEmpty) return null;
                              final parsed = double.tryParse(txt);
                              if (parsed == null || parsed < 0) {
                                return l10n.depositNegativeErr;
                              }
                              final maxAllowed = _computePricing().netFare;
                              if (maxAllowed > 0 && parsed > maxAllowed) {
                                return l10n.depositExceedsFareErr(maxAllowed);
                              }
                              return null;
                            },
                            decoration: premiumInputDecoration(
                              context,
                              label: l10n.depositPaidFieldLabel,
                              hint: 'Max ₹${computedTotal.toStringAsFixed(0)}',
                              prefixIcon: Icons.account_balance_wallet_outlined,
                              accent: AppDesign.emerald,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Checkbox(
                                value: _includeGst5,
                                visualDensity: VisualDensity.compact,
                                activeColor: _primaryColor,
                                onChanged: (v) => setState(() {
                                  _includeGst5 = v ?? false;
                                  _syncDepositIfAuto();
                                }),
                              ),
                              Expanded(
                                child: Text(
                                  l10n.includeGst5Label,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${l10n.paymentModeLabel}:',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppDesign.inkMutedOf(context),
                          ),
                        ),
                        for (final mode in [
                          ('cash', l10n.modeCash),
                          ('upi', l10n.modeUpi),
                          ('card', l10n.modeCard),
                          ('credit', l10n.modeCredit),
                        ])
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            selected: _paymentMode == mode.$1,
                            label: Text(
                              mode.$2,
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                            onSelected: (_) =>
                                setState(() => _paymentMode = mode.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Builder(
                      builder: (context) {
                        final cur = _currentSession();
                        final tagLabel = cur?.role == UserRole.branch
                            ? cur!.effectiveBranchName
                            : (cur?.role == UserRole.agent
                                ? l10n.mainOfficeLabel
                                : '');
                        if (tagLabel.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _primaryColor.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _primaryColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.apartment_rounded,
                                  size: 14,
                                  color: _primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    l10n.autoTaggedBranchBadge(tagLabel),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: _primaryColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (!_isBranchUser) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _agentNameController,
                              decoration: premiumInputDecoration(
                                context,
                                label: l10n.bookingAgentFieldLabel,
                                prefixIcon: Icons.storefront_outlined,
                                accent: _primaryColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _commissionController,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                context,
                                label: l10n.agentCommissionLabel,
                                hint: '₹0',
                                prefixIcon: Icons.percent_rounded,
                                accent: _primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _discountController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(_syncDepositIfAuto),
                              decoration: premiumInputDecoration(
                                context,
                                label: l10n.discountFieldLabel,
                                hint: _discountIsPercent ? '10%' : '₹100',
                                prefixIcon: Icons.local_offer_outlined,
                                accent: AppDesign.emerald,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            selected: !_discountIsPercent,
                            label: Text(l10n.flatDiscountChip,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            onSelected: (_) => setState(() {
                              _discountIsPercent = false;
                              _syncDepositIfAuto();
                            }),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            selected: _discountIsPercent,
                            label: Text(l10n.percentDiscountChip,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            onSelected: (_) => setState(() {
                              _discountIsPercent = true;
                              _syncDepositIfAuto();
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('5%', style: TextStyle(fontSize: 11)),
                            onPressed: () => setState(() {
                              _discountIsPercent = true;
                              _discountController.text = '5';
                              _syncDepositIfAuto();
                            }),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('10%', style: TextStyle(fontSize: 11)),
                            onPressed: () => setState(() {
                              _discountIsPercent = true;
                              _discountController.text = '10';
                              _syncDepositIfAuto();
                            }),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('₹100', style: TextStyle(fontSize: 11)),
                            onPressed: () => setState(() {
                              _discountIsPercent = false;
                              _discountController.text = '100';
                              _syncDepositIfAuto();
                            }),
                          ),
                          if (pricing.discountRs > 0)
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(l10n.clearBtn, style: const TextStyle(fontSize: 11)),
                              onPressed: () => setState(() {
                                _discountController.clear();
                                _syncDepositIfAuto();
                              }),
                            ),
                        ],
                      ),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppDesign.borderOf(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.branchCommSplitTitle,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppDesign.inkOf(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (_branchCommPct <= 0)
                              Text(
                                l10n.branchNoCommDiscountHint,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppDesign.inkMutedOf(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else ...[
                              TextFormField(
                                controller: _branchWaiveDiscountController,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(_syncDepositIfAuto),
                                decoration: premiumInputDecoration(
                                  context,
                                  label: l10n.waiveCommAsDiscountLabel,
                                  hint: 'Max ₹${pricing.branchMaxComm.toStringAsFixed(0)}',
                                  prefixIcon: Icons.volunteer_activism_outlined,
                                  accent: AppDesign.emerald,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(l10n.keepAllCommChip, style: const TextStyle(fontSize: 11)),
                                    onPressed: () => setState(() {
                                      _branchWaiveDiscountController.clear();
                                      _syncDepositIfAuto();
                                    }),
                                  ),
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(l10n.halfCommChip, style: const TextStyle(fontSize: 11)),
                                    onPressed: () => setState(() {
                                      _branchWaiveDiscountController.text =
                                          (pricing.branchMaxComm / 2).round().toString();
                                      _syncDepositIfAuto();
                                    }),
                                  ),
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(l10n.fullCommDiscountChip, style: const TextStyle(fontSize: 11)),
                                    onPressed: () => setState(() {
                                      _branchWaiveDiscountController.text =
                                          pricing.branchMaxComm.toStringAsFixed(0);
                                      _syncDepositIfAuto();
                                    }),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  AppDesign.statusBadge(
                                    label: l10n.branchCommMaxPill(pricing.branchMaxComm, _branchCommPct),
                                    color: _primaryColor,
                                  ),
                                  AppDesign.statusBadge(
                                    label: l10n.branchKeptCommPill(pricing.branchEarnedComm),
                                    color: AppDesign.emerald,
                                  ),
                                  AppDesign.statusBadge(
                                    label: l10n.mainOfficePayablePill(pricing.mainOfficePayable),
                                    color: Colors.indigo,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (pricing.discountRs > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppDesign.emerald.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: AppDesign.emerald.withValues(alpha: 0.35)),
                            ),
                            child: Text(
                              l10n.discountSummaryPill(
                                pricing.discountRs,
                                pricing.discountLabel,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: AppDesign.emerald,
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _primaryColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: _primaryColor.withValues(alpha: 0.25)),
                          ),
                          child: Text(
                            pricing.discountRs > 0
                                ? l10n.netFarePill(computedTotal)
                                : l10n.totalFarePill(computedTotal),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: _primaryColor,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: (balanceDue <= 0
                                    ? AppDesign.emerald
                                    : Colors.deepOrange)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (balanceDue <= 0
                                      ? AppDesign.emerald
                                      : Colors.deepOrange)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            l10n.balanceDuePill(balanceDue),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: balanceDue <= 0
                                  ? AppDesign.emerald
                                  : Colors.deepOrange.shade700,
                            ),
                          ),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(l10n.fullPaidPresetBtn,
                              style: const TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _depositCustomEdited = false;
                            _depositController.text =
                                computedTotal.toStringAsFixed(0);
                          }),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(l10n.payLaterPresetBtn,
                              style: const TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _depositCustomEdited = true;
                            _depositController.text = '0';
                          }),
                        ),
                      ],
                    ),
                  ],
                );
              }),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _hasSeparateWhatsapp = !_hasSeparateWhatsapp),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _hasSeparateWhatsapp,
                      visualDensity: VisualDensity.compact,
                      activeColor: _primaryColor,
                      onChanged: (v) => setState(() => _hasSeparateWhatsapp = v ?? false),
                    ),
                    Flexible(
                      child: Text(
                        l10n.differentWhatsappQuestion,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppDesign.inkMutedOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
              if (_hasSeparateWhatsapp) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _whatsappPhoneController,
                  keyboardType: TextInputType.phone,
                  decoration: premiumInputDecoration(
                    context,
                    label: l10n.alternateWhatsappLabel,
                    prefixIcon: Icons.chat_outlined,
                    accent: const Color(0xFF16A34A),
                  ),
                  validator: (v) {
                    if (!_hasSeparateWhatsapp) return null;
                    if (v == null || v.trim().isEmpty) return l10n.enterAlternateWhatsappError;
                    if (v.trim().length < 8) return l10n.enterValidWhatsappError;
                    return null;
                  },
                ),
              ],
            ],
          );

        return Form(
          key: _formKey,
          child: isTwoColumnStudio
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          formStepsColumn,
                          const SizedBox(height: 20),
                          submitBtn,
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: constraints.maxWidth >= 1060 ? 7 : 5,
                      child: seatSelectorSection!,
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    formStepsColumn,
                    if (seatSelectorSection != null) ...[
                      const SizedBox(height: 22),
                      seatSelectorSection,
                    ],
                    const SizedBox(height: 24),
                    submitBtn,
                  ],
                ),
        );
      },
    );
  }
}
