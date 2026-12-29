import 'package:flutter/material.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';

/// Unified Agency Ticket Lifecycle Studio:
/// 1) Seat & Stop modification (same trip)
/// 2) Date / Trip Reschedule (with live target trip seat map & fare adjustment)
/// 3) Full or Partial Cancellation with Indian time-slab calculator & refund tracking
/// 4) Audit Trail / Modification History
class TicketManageScreen extends StatefulWidget {
  final Ticket ticket;
  final Trip? currentTrip;
  final List<Trip> allTrips;
  final List<Bus> allBuses;
  final List<BusRoute> allRoutes;
  final CancellationPolicy policy;
  final Color primaryColor;
  final String agencyName;
  final int initialTabIndex;
  final TicketModificationRequest? sourceRequest;
  final bool isBranchMode;

  const TicketManageScreen({
    super.key,
    required this.ticket,
    required this.currentTrip,
    required this.allTrips,
    required this.allBuses,
    required this.allRoutes,
    required this.policy,
    required this.primaryColor,
    required this.agencyName,
    this.initialTabIndex = 0,
    this.sourceRequest,
    this.isBranchMode = false,
  });

  @override
  State<TicketManageScreen> createState() => _TicketManageScreenState();
}

class _TicketManageScreenState extends State<TicketManageScreen> {
  late int _tabIndex;
  bool _submitting = false;
  String? _errorText;

  // Tab 0: Seat / Stop
  List<String> _sameTripOtherBooked = [];
  late Set<String> _selectedNewSeats;
  String? _boardingStop;
  String? _dropStop;
  late TextEditingController _seatFareCtrl;
  final _seatNoteCtrl = TextEditingController();
  bool _loadingSameTripSeats = true;

  // Tab 1: Reschedule
  String? _targetTripId;
  List<String> _targetTripBooked = [];
  final Set<String> _targetSelectedSeats = {};
  String? _targetBoarding;
  String? _targetDrop;
  late TextEditingController _targetFareCtrl;
  late TextEditingController _rescheduleFeeCtrl;
  bool _waiveRescheduleFee = false;
  bool _loadingTargetSeats = false;
  final _rescheduleNoteCtrl = TextEditingController();

  // Tab 2: Cancel & Refund
  late bool _isPartialCancel;
  final Set<String> _seatsToCancel = {};
  bool _busCancelledByAgency = false;
  bool _markRefundedNow = false;
  String _refundMethod = 'UPI';
  final _customRefundCtrl = TextEditingController();
  final _cancelReasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 3);
    final ticketSeats = widget.ticket.seatList;
    _selectedNewSeats = ticketSeats.toSet();
    _boardingStop =
        widget.ticket.boardingPoint.isNotEmpty ? widget.ticket.boardingPoint : null;
    _dropStop = widget.ticket.dropPoint.isNotEmpty ? widget.ticket.dropPoint : null;
    _seatFareCtrl = TextEditingController(
      text: widget.ticket.fareAmount > 0
          ? widget.ticket.fareAmount.toStringAsFixed(0)
          : '0',
    );

    // Reschedule defaults
    final otherTrips = widget.allTrips
        .where((t) =>
            t.id != widget.ticket.tripId && t.status != TripStatus.completed)
        .toList();
    _targetTripId = otherTrips.isNotEmpty ? otherTrips.first.id : null;
    _targetFareCtrl = TextEditingController(
      text: widget.ticket.fareAmount > 0
          ? widget.ticket.fareAmount.toStringAsFixed(0)
          : '0',
    );
    _rescheduleFeeCtrl = TextEditingController(
      text: widget.policy.rescheduleFee.toStringAsFixed(0),
    );
    if (widget.sourceRequest != null) {
      if (widget.sourceRequest!.reason.isNotEmpty) {
        _cancelReasonCtrl.text = widget.sourceRequest!.reason;
        _seatNoteCtrl.text = widget.sourceRequest!.reason;
        _rescheduleNoteCtrl.text = widget.sourceRequest!.reason;
      }
      if (widget.sourceRequest!.requestedBoardingPoint.isNotEmpty) {
        _boardingStop = widget.sourceRequest!.requestedBoardingPoint;
      }
      if (widget.sourceRequest!.requestedDropPoint.isNotEmpty) {
        _dropStop = widget.sourceRequest!.requestedDropPoint;
      }
    }

    // Cancel defaults
    _isPartialCancel = false;
    if (ticketSeats.isNotEmpty) {
      _seatsToCancel.add(ticketSeats.last);
    }

    _loadSameTripSeats();
    if (_targetTripId != null) {
      _loadTargetTripSeats(_targetTripId!);
    }
  }

  @override
  void dispose() {
    _seatFareCtrl.dispose();
    _seatNoteCtrl.dispose();
    _targetFareCtrl.dispose();
    _rescheduleFeeCtrl.dispose();
    _rescheduleNoteCtrl.dispose();
    _customRefundCtrl.dispose();
    _cancelReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSameTripSeats() async {
    final allBooked = await FirestoreService.instance.getBookedSeats(
      widget.ticket.tripId,
      tenantId: widget.ticket.tenantId,
    );
    final own = widget.ticket.seatList.toSet();
    if (!mounted) return;
    setState(() {
      _sameTripOtherBooked =
          allBooked.where((s) => !own.contains(s)).toList();
      _loadingSameTripSeats = false;
    });
  }

  Future<void> _loadTargetTripSeats(String tripId) async {
    setState(() {
      _loadingTargetSeats = true;
      _targetSelectedSeats.clear();
    });
    final booked = await FirestoreService.instance.getBookedSeats(
      tripId,
      tenantId: widget.ticket.tenantId,
    );
    if (!mounted) return;
    final trip = widget.allTrips.where((t) => t.id == tripId).firstOrNull;
    final route = trip == null
        ? null
        : widget.allRoutes.where((r) => r.id == trip.routeId).firstOrNull;
    final stopNames = route?.stops.map((s) => s.name).toSet() ?? {};
    setState(() {
      _targetTripBooked = booked;
      _targetBoarding = stopNames.contains(widget.ticket.boardingPoint)
          ? widget.ticket.boardingPoint
          : (route != null && route.stops.isNotEmpty ? route.stops.first.name : null);
      _targetDrop = stopNames.contains(widget.ticket.dropPoint)
          ? widget.ticket.dropPoint
          : (route != null && route.stops.length > 1 ? route.stops.last.name : null);
      _loadingTargetSeats = false;
    });
  }

  Bus? _busForTrip(Trip? trip) => trip == null
      ? null
      : widget.allBuses.where((b) => b.id == trip.busId).firstOrNull;

  BusRoute? _routeForTrip(Trip? trip) => trip == null
      ? null
      : widget.allRoutes.where((r) => r.id == trip.routeId).firstOrNull;

  Future<void> _resolveSourceRequestIfNeeded(String note) async {
    final req = widget.sourceRequest;
    if (req == null || !req.isPending) return;
    await FirestoreService.instance.resolveTicketRequest(
      req.id,
      status: TicketRequestStatus.approved,
      resolutionNote: note,
    );
  }

  Future<void> _submitSeatStopChange() async {
    final l10n = context.l10n;
    if (_selectedNewSeats.isEmpty) {
      setState(() => _errorText = l10n.selectAtLeastOneSeatErr);
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final newSeats = _selectedNewSeats.toList()..sort();
      final double fareVal;
      if (widget.isBranchMode) {
        final origCount =
            widget.ticket.seatList.isEmpty ? 1 : widget.ticket.seatList.length;
        final unitFare = widget.ticket.fareAmount / origCount;
        final computed = (unitFare * newSeats.length).roundToDouble();
        fareVal = computed < widget.ticket.fareAmount
            ? widget.ticket.fareAmount
            : computed;
      } else {
        fareVal =
            double.tryParse(_seatFareCtrl.text.trim()) ?? widget.ticket.fareAmount;
      }
      final extraAdj = fareVal - widget.ticket.fareAmount;
      await FirestoreService.instance.changeTicketSeatsAndStops(
        ticket: widget.ticket,
        newSeats: newSeats,
        newBoardingPoint: _boardingStop,
        newDropPoint: _dropStop,
        newFareAmount: fareVal,
        extraAdjustment: extraAdj,
        note: _seatNoteCtrl.text.trim(),
      );
      await _resolveSourceRequestIfNeeded('Seat updated to ${newSeats.join(", ")}');
      if (mounted) {
        Navigator.of(context).pop(
          l10n.seatStopUpdatedSnack(widget.ticket.id, newSeats.join(', ')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  Future<void> _submitReschedule() async {
    final l10n = context.l10n;
    if (_targetTripId == null || _targetSelectedSeats.isEmpty) {
      setState(() => _errorText = l10n.selectAtLeastOneSeatErr);
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final newSeats = _targetSelectedSeats.toList()..sort();
      final double newFare;
      final double fee;
      if (widget.isBranchMode) {
        newFare = widget.ticket.fareAmount;
        fee = widget.policy.rescheduleFee;
      } else {
        newFare =
            double.tryParse(_targetFareCtrl.text.trim()) ?? widget.ticket.fareAmount;
        fee = _waiveRescheduleFee
            ? 0.0
            : (double.tryParse(_rescheduleFeeCtrl.text.trim()) ?? 0.0);
      }
      await FirestoreService.instance.rescheduleTicket(
        ticket: widget.ticket,
        newTripId: _targetTripId!,
        newSeats: newSeats,
        newBoardingPoint: _targetBoarding,
        newDropPoint: _targetDrop,
        newFareAmount: newFare,
        rescheduleFee: fee,
        note: _rescheduleNoteCtrl.text.trim(),
      );
      await _resolveSourceRequestIfNeeded(
          'Rescheduled to $_targetTripId (${newSeats.join(", ")})');
      if (mounted) {
        Navigator.of(context).pop(
          l10n.ticketRescheduledSnack(
            widget.ticket.id,
            _targetTripId!,
            newSeats.join(', '),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  Future<void> _submitCancellation() async {
    final l10n = context.l10n;
    final allSeats = widget.ticket.seatList;
    final toCancel = _isPartialCancel && allSeats.length > 1
        ? _seatsToCancel.toList()
        : allSeats;
    if (toCancel.isEmpty) {
      setState(() => _errorText = l10n.selectAtLeastOneSeatErr);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final dep = widget.currentTrip?.effectiveDepartureTime() ??
          widget.ticket.bookedAt.add(const Duration(hours: 24));
      final overrideRefund = widget.isBranchMode
          ? null
          : double.tryParse(_customRefundCtrl.text.trim());
      final quote = await FirestoreService.instance.cancelTicket(
        ticket: widget.ticket,
        seatsToCancel: toCancel,
        policy: widget.policy,
        departureTime: dep,
        busCancelledByAgency: widget.isBranchMode ? false : _busCancelledByAgency,
        reason: _cancelReasonCtrl.text.trim(),
        refundMethod: _refundMethod,
        markRefundedImmediately: _markRefundedNow,
        overrideRefundAmount: overrideRefund,
        overrideFeeAmount: overrideRefund != null
            ? (widget.ticket.fareAmount - overrideRefund)
                .clamp(0.0, widget.ticket.fareAmount)
            : null,
      );
      await _resolveSourceRequestIfNeeded(
        'Cancelled ${toCancel.join(", ")} (Refund ₹${quote.refundAmount.toStringAsFixed(0)})',
      );
      if (mounted) {
        Navigator.of(context).pop(
          l10n.ticketCancelledRefundSnack(
            widget.ticket.id,
            toCancel.join(', '),
            quote.refundAmount,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  String _submitLabelForTab(AppL10n l10n) => switch (_tabIndex) {
        0 => l10n.saveSeatStopChangesBtn,
        1 => l10n.confirmRescheduleBtn,
        2 => l10n.confirmCancelTicketBtn,
        _ => l10n.gotItOk,
      };

  Future<void> _onSubmitCurrentTab() async {
    switch (_tabIndex) {
      case 0:
        await _submitSeatStopChange();
      case 1:
        await _submitReschedule();
      case 2:
        await _submitCancellation();
      default:
        if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final req = widget.sourceRequest;

    return PremiumFormScreen(
      title: l10n.manageTicketTitle(widget.ticket.id),
      subtitle:
          '${widget.ticket.passengerName} • ${widget.ticket.passengerPhone} • Seat ${widget.ticket.seatNumber}',
      badgeLabel: widget.ticket.fareAmount > 0
          ? '₹${widget.ticket.fareAmount.toStringAsFixed(0)}'
          : widget.ticket.tripId,
      icon: Icons.confirmation_number_rounded,
      accentColor:
          _tabIndex == 2 ? AppDesign.coral : widget.primaryColor,
      submitLabel: _submitLabelForTab(l10n),
      isSubmitting: _submitting,
      errorText: _errorText,
      onSubmit: _onSubmitCurrentTab,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (req != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.campaign_rounded,
                      color: AppDesign.amber, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.requestStatusLine(req.type.name, req.status.name),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        if (req.requestedSeats.isNotEmpty ||
                            req.requestedDateOrTrip.isNotEmpty ||
                            req.reason.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              [
                                if (req.requestedSeats.isNotEmpty)
                                  'Seats/Stop: ${req.requestedSeats}',
                                if (req.requestedDateOrTrip.isNotEmpty)
                                  'Date/Trip: ${req.requestedDateOrTrip}',
                                if (req.reason.isNotEmpty) req.reason,
                              ].join(' • '),
                              style: TextStyle(
                                fontSize: 12,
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
            const SizedBox(height: 14),
          ],

          // Tab Switcher
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _tabPill(0, Icons.event_seat_rounded, l10n.tabSeatStop,
                    widget.primaryColor),
                const SizedBox(width: 8),
                _tabPill(1, Icons.calendar_month_rounded, l10n.tabReschedule,
                    widget.primaryColor),
                const SizedBox(width: 8),
                _tabPill(2, Icons.cancel_outlined, l10n.tabCancelRefund,
                    AppDesign.coral),
                const SizedBox(width: 8),
                _tabPill(3, Icons.history_rounded, l10n.tabHistory,
                    AppDesign.inkMutedOf(context)),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_tabIndex == 0) _buildSeatStopTab(l10n),
          if (_tabIndex == 1) _buildRescheduleTab(l10n),
          if (_tabIndex == 2) _buildCancelRefundTab(l10n),
          if (_tabIndex == 3) _buildHistoryTab(l10n),
        ],
      ),
    );
  }

  Widget _tabPill(int index, IconData icon, String label, Color accent) {
    final active = _tabIndex == index;
    return ChoiceChip(
      selected: active,
      avatar: Icon(icon, size: 16, color: active ? Colors.white : accent),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12.5,
          color: active ? Colors.white : AppDesign.inkOf(context),
        ),
      ),
      selectedColor: accent,
      onSelected: (_) => setState(() {
        _tabIndex = index;
        _errorText = null;
      }),
    );
  }

  Widget _buildSeatStopTab(AppL10n l10n) {
    final bus = _busForTrip(widget.currentTrip);
    final route = _routeForTrip(widget.currentTrip);
    final stops = route?.stops ?? const <RouteStop>[];
    final stopNames = stops.map((s) => s.name).toList();
    final deckCapacity = (bus != null && bus.totalSeats > 0)
        ? (bus.totalSeats ~/ 2)
            .clamp(Bus.minSleeperSeats ~/ 2, Bus.maxSleeperSeats ~/ 2)
        : 18;
    final seaterTotal = (bus != null && bus.totalSeats > 0)
        ? bus.totalSeats.clamp(Bus.minSeaterSeats, Bus.maxSeaterSeats)
        : 40;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stopNames.isNotEmpty)
          PremiumFormSection(
            title: '${l10n.boardingPointLabel} & ${l10n.dropPointLabel}',
            icon: Icons.alt_route_rounded,
            accent: widget.primaryColor,
            children: [
              DropdownButtonFormField<String>(
                initialValue:
                    stopNames.contains(_boardingStop) ? _boardingStop : null,
                isExpanded: true,
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.boardingPointLabel,
                  prefixIcon: Icons.location_on_outlined,
                  accent: widget.primaryColor,
                ),
                items: stopNames
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _boardingStop = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: stopNames.contains(_dropStop) ? _dropStop : null,
                isExpanded: true,
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.dropPointLabel,
                  prefixIcon: Icons.flag_outlined,
                  accent: widget.primaryColor,
                ),
                items: stopNames
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _dropStop = v),
              ),
            ],
          ),
        const SizedBox(height: 14),
        PremiumFormSection(
          title: l10n.chooseNewSeatsLabel,
          icon: Icons.event_seat_rounded,
          accent: widget.primaryColor,
          children: [
            if (_loadingSameTripSeats)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              SleeperLayout(
                bookedSeats: _sameTripOtherBooked,
                selectedSeats: _selectedNewSeats,
                seatsPerDeck: deckCapacity,
                layoutType: bus?.layoutType ?? BusLayoutType.sleeper,
                totalSeaterSeats: seaterTotal,
                multiSelect: true,
                showBothDecksOnWide: true,
                themeColor: widget.primaryColor,
                onSeatSelected: (seat) {
                  setState(() {
                    if (_selectedNewSeats.contains(seat)) {
                      _selectedNewSeats.remove(seat);
                    } else {
                      _selectedNewSeats.add(seat);
                    }
                  });
                },
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _seatFareCtrl,
              readOnly: widget.isBranchMode,
              keyboardType: TextInputType.number,
              decoration: premiumInputDecoration(
                context,
                label: l10n.updatedTotalFareLabel,
                prefixIcon: widget.isBranchMode
                    ? Icons.lock_outline_rounded
                    : Icons.currency_rupee_rounded,
                accent: widget.primaryColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _seatNoteCtrl,
              decoration: premiumInputDecoration(
                context,
                label: l10n.changeNoteHint,
                prefixIcon: Icons.edit_note_rounded,
                accent: widget.primaryColor,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRescheduleTab(AppL10n l10n) {
    final candidateTrips = widget.allTrips
        .where((t) =>
            t.id != widget.ticket.tripId && t.status != TripStatus.completed)
        .toList();
    final targetTrip = _targetTripId == null
        ? null
        : candidateTrips.where((t) => t.id == _targetTripId).firstOrNull;
    final targetBus = _busForTrip(targetTrip);
    final targetRoute = _routeForTrip(targetTrip);
    final targetStops = targetRoute?.stops.map((s) => s.name).toList() ?? [];

    final newFare =
        double.tryParse(_targetFareCtrl.text.trim()) ?? widget.ticket.fareAmount;
    final fee = _waiveRescheduleFee
        ? 0.0
        : (double.tryParse(_rescheduleFeeCtrl.text.trim()) ?? 0.0);
    final netAdj = (newFare - widget.ticket.fareAmount) + fee;

    if (candidateTrips.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          l10n.noTripsScheduledAddFirst,
          style: TextStyle(color: AppDesign.inkMutedOf(context)),
        ),
      );
    }

    final deckCapacity = (targetBus != null && targetBus.totalSeats > 0)
        ? (targetBus.totalSeats ~/ 2)
            .clamp(Bus.minSleeperSeats ~/ 2, Bus.maxSleeperSeats ~/ 2)
        : 18;
    final seaterTotal = (targetBus != null && targetBus.totalSeats > 0)
        ? targetBus.totalSeats.clamp(Bus.minSeaterSeats, Bus.maxSeaterSeats)
        : 40;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumFormSection(
          title: l10n.targetTripRouteLabel,
          icon: Icons.calendar_month_rounded,
          accent: widget.primaryColor,
          children: [
            DropdownButtonFormField<String>(
              initialValue: candidateTrips.any((t) => t.id == _targetTripId)
                  ? _targetTripId
                  : null,
              isExpanded: true,
              decoration: premiumInputDecoration(
                context,
                label: l10n.targetTripRouteLabel,
                prefixIcon: Icons.directions_bus_rounded,
                accent: widget.primaryColor,
              ),
              items: candidateTrips.map((t) {
                final b = _busForTrip(t);
                final r = _routeForTrip(t);
                final dep = t.effectiveDepartureTime();
                final d =
                    '${dep.day.toString().padLeft(2, '0')}/${dep.month.toString().padLeft(2, '0')} ${dep.hour % 12 == 0 ? 12 : dep.hour % 12}:${dep.minute.toString().padLeft(2, '0')} ${dep.hour >= 12 ? "PM" : "AM"}';
                return DropdownMenuItem(
                  value: t.id,
                  child: Text(
                    '${b?.busNumber ?? t.busId} • ${r != null ? "${r.origin} → ${r.destination}" : t.routeId} ($d)',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _targetTripId = v);
                  _loadTargetTripSeats(v);
                }
              },
            ),
            if (targetStops.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue:
                    targetStops.contains(_targetBoarding) ? _targetBoarding : null,
                isExpanded: true,
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.boardingPointLabel,
                  prefixIcon: Icons.location_on_outlined,
                  accent: widget.primaryColor,
                ),
                items: targetStops
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _targetBoarding = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue:
                    targetStops.contains(_targetDrop) ? _targetDrop : null,
                isExpanded: true,
                decoration: premiumInputDecoration(
                  context,
                  label: l10n.dropPointLabel,
                  prefixIcon: Icons.flag_outlined,
                  accent: widget.primaryColor,
                ),
                items: targetStops
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _targetDrop = v),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        PremiumFormSection(
          title: l10n.selectTargetTripSeatHint,
          icon: Icons.event_seat_rounded,
          accent: widget.primaryColor,
          children: [
            if (_loadingTargetSeats)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              SleeperLayout(
                bookedSeats: _targetTripBooked,
                selectedSeats: _targetSelectedSeats,
                seatsPerDeck: deckCapacity,
                layoutType: targetBus?.layoutType ?? BusLayoutType.sleeper,
                totalSeaterSeats: seaterTotal,
                multiSelect: true,
                showBothDecksOnWide: true,
                themeColor: widget.primaryColor,
                onSeatSelected: (seat) {
                  setState(() {
                    if (_targetSelectedSeats.contains(seat)) {
                      _targetSelectedSeats.remove(seat);
                    } else {
                      _targetSelectedSeats.add(seat);
                    }
                  });
                },
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _targetFareCtrl,
                    readOnly: widget.isBranchMode,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: premiumInputDecoration(
                      context,
                      label: l10n.updatedTotalFareLabel,
                      prefixIcon: widget.isBranchMode
                          ? Icons.lock_outline_rounded
                          : Icons.currency_rupee_rounded,
                      accent: widget.primaryColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _rescheduleFeeCtrl,
                    readOnly: widget.isBranchMode,
                    enabled: widget.isBranchMode || !_waiveRescheduleFee,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: premiumInputDecoration(
                      context,
                      label: l10n.rescheduleFeeInputLabel,
                      prefixIcon: widget.isBranchMode
                          ? Icons.lock_outline_rounded
                          : Icons.receipt_long_rounded,
                      accent: widget.primaryColor,
                    ),
                  ),
                ),
              ],
            ),
            if (!widget.isBranchMode) ...[
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () =>
                    setState(() => _waiveRescheduleFee = !_waiveRescheduleFee),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.waiveFeeToggle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: _waiveRescheduleFee,
                      onChanged: (v) => setState(() => _waiveRescheduleFee = v),
                    ),
                  ],
                ),
              ),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.primaryColor.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.netAdjustmentLabel(netAdj),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: widget.primaryColor,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _rescheduleNoteCtrl,
              decoration: premiumInputDecoration(
                context,
                label: l10n.changeNoteHint,
                prefixIcon: Icons.edit_note_rounded,
                accent: widget.primaryColor,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCancelRefundTab(AppL10n l10n) {
    final allSeats = widget.ticket.seatList;
    final dep = widget.currentTrip?.effectiveDepartureTime() ??
        widget.ticket.bookedAt.add(const Duration(hours: 24));
    final seatsCancelledCount = _isPartialCancel && allSeats.length > 1
        ? _seatsToCancel.length
        : allSeats.length;
    final quote = widget.policy.calculateQuote(
      fareAmount: widget.ticket.fareAmount,
      departureTime: dep,
      isScanned: widget.ticket.isScanned,
      busCancelledByAgency: _busCancelledByAgency,
      seatsToCancel: seatsCancelledCount < 1 ? 1 : seatsCancelledCount,
      totalSeats: allSeats.isEmpty ? 1 : allSeats.length,
    );
    final customRefund = double.tryParse(_customRefundCtrl.text.trim());
    final effectiveRefund = customRefund ?? quote.refundAmount;
    final effectiveFee = customRefund != null
        ? (quote.originalFare - customRefund).clamp(0.0, quote.originalFare)
        : quote.cancellationFee;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allSeats.length > 1) ...[
          PremiumFormSection(
            title: l10n.cancellationScopeTitle,
            icon: Icons.airline_seat_recline_normal_rounded,
            accent: AppDesign.coral,
            children: [
              PremiumSegmentedOption<bool>(
                value: _isPartialCancel,
                accent: AppDesign.coral,
                options: [
                  (
                    value: false,
                    label: l10n.fullTicketCancelOpt,
                    icon: Icons.cancel_rounded,
                  ),
                  (
                    value: true,
                    label: l10n.partialSeatsCancelOpt,
                    icon: Icons.checklist_rounded,
                  ),
                ],
                onChanged: (v) => setState(() => _isPartialCancel = v),
              ),
              if (_isPartialCancel) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: allSeats.map((s) {
                    final checked = _seatsToCancel.contains(s);
                    return FilterChip(
                      selected: checked,
                      label: Text(
                        s,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      selectedColor: AppDesign.coral.withValues(alpha: 0.18),
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _seatsToCancel.add(s);
                          } else if (_seatsToCancel.length > 1) {
                            _seatsToCancel.remove(s);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
        ],

        PremiumFormSection(
          title: l10n.indianPolicyCalcTitle,
          icon: Icons.calculate_rounded,
          accent: AppDesign.coral,
          children: [
            if (!widget.isBranchMode)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(
                    () => _busCancelledByAgency = !_busCancelledByAgency),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.busCancelledFullRefundToggle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: _busCancelledByAgency,
                      onChanged: (v) =>
                          setState(() => _busCancelledByAgency = v),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppDesign.coral.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: AppDesign.coral.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.slabTierLabel(quote.tier.name, quote.hoursRemaining),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: AppDesign.coral,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _quoteRow(
                    l10n.sliceFareLabel,
                    '₹${quote.originalFare.toStringAsFixed(0)}',
                  ),
                  _quoteRow(
                    l10n.cancellationFeePctLabel(quote.feePercent),
                    '- ₹${effectiveFee.toStringAsFixed(0)}',
                  ),
                  const Divider(height: 14),
                  _quoteRow(
                    l10n.refundAmountLabel,
                    '₹${effectiveRefund.toStringAsFixed(0)}',
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (!widget.isBranchMode) ...[
                  Expanded(
                    child: TextField(
                      controller: _customRefundCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: premiumInputDecoration(
                        context,
                        label: l10n.overrideRefundLabel,
                        prefixIcon: Icons.currency_rupee_rounded,
                        accent: AppDesign.coral,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _refundMethod,
                    decoration: premiumInputDecoration(
                      context,
                      label: l10n.refundMethodFieldLabel,
                      prefixIcon: Icons.payments_outlined,
                      accent: AppDesign.coral,
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 'Cash', child: Text(l10n.refundCashOpt)),
                      DropdownMenuItem(
                          value: 'UPI', child: Text(l10n.refundUpiOpt)),
                      DropdownMenuItem(
                          value: 'Bank/Online',
                          child: Text(l10n.refundBankOpt)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _refundMethod = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _markRefundedNow = !_markRefundedNow),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.markRefundedNowOpt,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _markRefundedNow,
                    onChanged: (v) => setState(() => _markRefundedNow = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _cancelReasonCtrl,
              decoration: premiumInputDecoration(
                context,
                label: l10n.cancellationReasonFieldLabel,
                prefixIcon: Icons.notes_rounded,
                accent: AppDesign.coral,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _quoteRow(String left, String right, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            left,
            style: TextStyle(
              fontSize: bold ? 14 : 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: AppDesign.inkOf(context),
            ),
          ),
          Text(
            right,
            style: TextStyle(
              fontSize: bold ? 16 : 13,
              fontWeight: FontWeight.w900,
              color: bold ? AppDesign.emerald : AppDesign.inkOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(AppL10n l10n) {
    final logs = widget.ticket.modificationHistory.reversed.toList();
    if (logs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          l10n.noHistoryYet,
          style: TextStyle(color: AppDesign.inkMutedOf(context)),
        ),
      );
    }
    return Column(
      children: logs.map((entry) {
        final ts =
            '${entry.timestamp.day.toString().padLeft(2, '0')}/${entry.timestamp.month.toString().padLeft(2, '0')} ${entry.timestamp.hour.toString().padLeft(2, '0')}:${entry.timestamp.minute.toString().padLeft(2, '0')}';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: AppDesign.cardDecorationOf(context, radius: 14),
          child: Row(
            children: [
              AppDesign.iconBadge(
                icon: entry.action.contains('cancel')
                    ? Icons.cancel_outlined
                    : (entry.action == 'refunded'
                        ? Icons.payments_rounded
                        : Icons.history_rounded),
                color: entry.action.contains('cancel')
                    ? AppDesign.coral
                    : widget.primaryColor,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.summary,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$ts • ${entry.actor}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppDesign.inkMutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
