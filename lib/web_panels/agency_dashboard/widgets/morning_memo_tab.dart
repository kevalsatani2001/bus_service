import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_pdf.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/printer.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_manage_sheet.dart';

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
  final CancellationPolicy policy;
  final VoidCallback? onBookingsChanged;
  final bool isBranchMode;
  final String? activeBranchId;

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
    this.policy = const CancellationPolicy(),
    this.onBookingsChanged,
    this.isBranchMode = false,
    this.activeBranchId,
  });

  @override
  State<MorningMemoTab> createState() => _MorningMemoTabState();
}

class _MorningMemoTabState extends State<MorningMemoTab> {
  String? _selectedTripId;
  List<Ticket> _tickets = [];
  List<TicketModificationRequest> _requests = [];
  final Map<String, Trip> _editedTrips = {};
  bool _isLoading = false;
  bool _groupByBoarding = true;
  int _memoSectionIndex = 0; // 0: Active, 1: Cancelled & Refunds, 2: Passenger Requests
  String _paymentFilter = 'all'; // 'all' | 'paid' | 'due'
  String? _stopFilter; // null = 'All Stops'
  String _branchFilter = 'all'; // 'all' | 'mine' | <branchName>
  String _refundFilter = 'all'; // 'all' | 'pending' | 'refunded'
  String _requestFilter = 'all'; // 'all' | 'pending' | 'approved' | 'rejected' | 'locked'
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  StreamSubscription<List<Ticket>>? _ticketsSub;
  StreamSubscription<List<TicketModificationRequest>>? _requestsSub;
  String? _watchedTripId;
  String? _watchedTenantId;

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    if (widget.isBranchMode && (widget.activeBranchId?.isNotEmpty ?? false)) {
      _branchFilter = 'mine';
    }
    _syncDefaultTrip();
    _attachLiveStreams();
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
      _attachLiveStreams();
      _loadTickets();
    } else if (widget.tenantId != oldWidget.tenantId) {
      _attachLiveStreams();
    }
  }

  @override
  void dispose() {
    _ticketsSub?.cancel();
    _requestsSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _attachLiveStreams() {
    if (_isTesting) return;
    final tripId = _selectedTripId;
    if (_watchedTenantId != widget.tenantId && widget.tenantId.isNotEmpty) {
      _watchedTenantId = widget.tenantId;
      _requestsSub?.cancel();
      _requestsSub = FirestoreService.instance
          .watchTicketRequestsForTenant(widget.tenantId)
          .listen((reqs) {
        if (!mounted) return;
        setState(() {
          _requests = reqs;
        });
      }, onError: (_) {});
    }
    if (tripId != _watchedTripId) {
      _watchedTripId = tripId;
      _ticketsSub?.cancel();
      if (tripId != null && tripId.isNotEmpty) {
        _ticketsSub = FirestoreService.instance
            .watchTripTickets(tripId, tenantId: widget.tenantId)
            .listen((tickets) {
          if (!mounted) return;
          setState(() {
            _tickets = tickets;
            _isLoading = false;
          });
        }, onError: (_) {});
      }
    }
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
    _attachLiveStreams();
    final tripId = _selectedTripId;
    if (tripId == null) {
      if (mounted) setState(() => _tickets = []);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        FirestoreService.instance.getTicketsForTrip(
          tripId,
          tenantId: widget.tenantId,
          forceRefresh: forceRefresh,
        ),
        FirestoreService.instance.getTicketRequestsForTenant(
          widget.tenantId,
          forceRefresh: forceRefresh,
        ),
      ]);
      if (mounted) {
        setState(() {
          _tickets = results[0] as List<Ticket>;
          _requests = results[1] as List<TicketModificationRequest>;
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
    final busNum = (trip != null && trip.isBusPendingAssign)
        ? ''
        : (bus?.busNumber ?? ticket.tripId);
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
      busNumber: busNum,
      routeName: route != null ? '${route.origin} -> ${route.destination}' : '',
      departureTimeLabel: dep != null ? _formatClockTime(dep) : '',
      boardingTimeLabel: _pickupTimeLabel(trip, route, ticket.boardingPoint),
      fareAmount: ticket.effectiveTotalFare,
      paidAmount: ticket.paidAmount,
      discountAmount: ticket.discountAmount,
      discountLabel: ticket.discountLabel,
      branchName: ticket.effectiveBranchLabel,
    );
  }

  Future<void> _sendWhatsAppConfirm(
    Ticket ticket,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) async {
    final l10n = AppL10n.read(context);
    final data = _toPrintData(ticket, trip, bus, route);
    final raw = data.effectiveWhatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.noWhatsappPhonePassenger)),
        );
      }
      return;
    }
    var target = raw;
    if (target.startsWith('0') && target.length == 11) {
      target = target.substring(1);
    }
    if (target.length == 10) target = '91$target';

    final timeNote = data.boardingTimeLabel.isNotEmpty
        ? ' (${data.boardingTimeLabel})'
        : (data.departureTimeLabel.isNotEmpty ? ' (${data.departureTimeLabel})' : '');
    final busNumDisplay = data.busNumber.isNotEmpty
        ? data.busNumber
        : l10n.busPendingTripDayBadge;
    final paymentNote = ticket.effectiveTotalFare > 0
        ? '💰 ${l10n.paidVsDueSummary(ticket.effectiveTotalFare, ticket.paidAmount, ticket.balanceDue)}'
        : '';
    final msg = l10n.waMorningConfirmMessage(
      passengerName: ticket.passengerName,
      agencyName: widget.agencyName,
      busNum: busNumDisplay,
      seatNum: ticket.seatNumber,
      boarding: ticket.boardingPoint,
      timeNote: timeNote,
      paymentNote: paymentNote,
      trackingUrl: data.trackingUrl,
    );
    await launchUrl(
      Uri.parse('https://wa.me/$target?text=${Uri.encodeComponent(msg)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _showCollectBalanceDialog(Ticket ticket) async {
    final l10n = AppL10n.read(context);
    final due = ticket.balanceDue;
    if (due <= 0) return;
    final amountCtrl = TextEditingController(text: due.toStringAsFixed(0));
    var method = 'Cash';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final entered = double.tryParse(amountCtrl.text.trim());
          String? amountErr;
          if (amountCtrl.text.trim().isEmpty) {
            amountErr = l10n.depositNegativeErr;
          } else if (entered == null || entered <= 0) {
            amountErr = l10n.depositNegativeErr;
          } else if (entered > due) {
            amountErr = l10n.collectExceedsDueErr(due);
          }
          return AlertDialog(
            title: Text(l10n.collectBalanceTitle(ticket.passengerName)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.paidVsDueSummary(
                    ticket.effectiveTotalFare,
                    ticket.paidAmount,
                    due,
                  ),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.depositPaidFieldLabel,
                    hintText: 'Max ₹${due.toStringAsFixed(0)}',
                    errorText: amountErr,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: ['Cash', 'UPI', 'Card'].map((m) {
                    return ChoiceChip(
                      label: Text(m),
                      selected: method == m,
                      onSelected: (_) => setDialogState(() => method = m),
                    );
                  }).toList(),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: amountErr != null
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: Text(l10n.collectBalanceBtn),
              ),
            ],
          );
        },
      ),
    );
    final rawCollected = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
    final collected = rawCollected.clamp(0.0, due);
    amountCtrl.dispose();
    if (confirmed == true && collected > 0) {
      await FirestoreService.instance.collectTicketBalance(
        ticket,
        additionalPaid: collected,
        method: method,
      );
      await _loadTickets();
      widget.onBookingsChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppDesign.emerald,
            content: Text(AppL10n.read(context).balanceCollectedSnack(collected)),
          ),
        );
      }
    }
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
    final l10n = AppL10n.read(context);
    final raw = data.effectiveWhatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.noWhatsappPhonePassenger),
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
    final msg = l10n.morningMemoWaMessage(
      passengerName: ticket.passengerName,
      agencyName: widget.agencyName,
      busNum: bus?.busNumber ?? ticket.tripId,
      seatNum: ticket.seatNumber,
      boarding: ticket.boardingPoint,
      timeNote: timeNote,
      trackingUrl: data.trackingUrl,
    );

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
      final snackL10n = AppL10n.read(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(
            handledDirect
                ? snackL10n.waPdfSentSnack
                : snackL10n.pdfDownloadedOpenWaSnack,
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
    final activeTickets = _tickets.where((t) => !t.isCancelled).toList();
    final bytes = await MorningMemoPdfBuilder.buildMemoPdf(
      agencyName: widget.agencyName,
      trip: trip,
      bus: bus,
      route: route,
      driver: driver,
      conductor: conductor,
      tickets: activeTickets,
    );
    await exportPdfBytes(bytes, 'Morning_Memo_${trip.id}.pdf');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(AppL10n.read(context).morningMemoPdfExportedSnack(trip.id)),
        ),
      );
    }
  }

  Future<void> _exportTripZReportPdf(
    Trip trip,
    Bus? bus,
    BusRoute? route,
  ) async {
    final l10n = AppL10n.read(context);
    try {
      final driver =
          widget.staff.where((s) => s.uid == trip.driverId).firstOrNull;
      final conductor =
          widget.staff.where((s) => s.uid == trip.conductorId).firstOrNull;
      final savedLocation =
          await ZReportAutoSaveService.instance.exportTripZReport(
        tenantId: widget.tenantId,
        agencyName: widget.agencyName,
        trip: trip,
        bus: bus,
        route: route,
        driver: driver,
        conductor: conductor,
        preloadedTickets: _tickets,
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

  Future<void> _openManageTicket(
    Ticket ticket, {
    int initialTabIndex = 0,
    TicketModificationRequest? sourceRequest,
  }) async {
    final currentTrip =
        widget.trips.where((t) => t.id == ticket.tripId).firstOrNull;
    final resultMsg = await Navigator.of(context).push<String>(
      AppDesign.slideFadeRoute(
        (_) => TicketManageScreen(
          ticket: ticket,
          currentTrip: currentTrip,
          allTrips: widget.trips,
          allBuses: widget.buses,
          allRoutes: widget.routes,
          policy: widget.policy,
          primaryColor: widget.primaryColor,
          agencyName: widget.agencyName,
          initialTabIndex: initialTabIndex,
          sourceRequest: sourceRequest,
          isBranchMode: widget.isBranchMode,
        ),
      ),
    );
    await _loadTickets();
    widget.onBookingsChanged?.call();
    if (resultMsg != null && resultMsg.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(resultMsg),
        ),
      );
    }
  }

  Future<void> _markRefundPaid(Ticket ticket, String method) async {
    await FirestoreService.instance
        .markTicketRefunded(ticket, refundMethod: method);
    await _loadTickets();
    widget.onBookingsChanged?.call();
    if (mounted) {
      final l10n = AppL10n.read(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(l10n.refundPaidChip(method)),
        ),
      );
    }
  }

  Future<void> _sendWaCancellationReceipt(Ticket ticket) async {
    final l10n = AppL10n.read(context);
    var target = ticket.effectiveWhatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (target.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.noWhatsappPhonePassenger)),
        );
      }
      return;
    }
    if (target.startsWith('0') && target.length == 11) {
      target = target.substring(1);
    }
    if (target.length == 10) target = '91$target';
    final statusTxt = ticket.refundStatus == RefundStatus.refunded
        ? l10n.refundPaidChip(ticket.refundMethod)
        : (ticket.refundAmount > 0 ? l10n.refundPendingChip : '₹0');
    final msg = l10n.waCancellationReceiptText(
      passengerName: ticket.passengerName,
      agencyName: widget.agencyName,
      ticketId: ticket.id,
      seats: ticket.seatNumber,
      fee: ticket.cancellationFee,
      refund: ticket.refundAmount,
      refundStatus: statusTxt,
    );
    await launchUrl(
      Uri.parse('https://wa.me/$target?text=${Uri.encodeComponent(msg)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _approvePassengerRequest(TicketModificationRequest req) async {
    Ticket? ticket = _tickets.where((t) => t.id == req.ticketId).firstOrNull;
    ticket ??= await FirestoreService.instance.getTicket(req.ticketId);
    if (!mounted || ticket == null) return;
    final tabIdx = switch (req.type) {
      TicketRequestType.seatChange => 0,
      TicketRequestType.reschedule => 1,
      TicketRequestType.cancel => 2,
    };
    await _openManageTicket(
      ticket,
      initialTabIndex: tabIdx,
      sourceRequest: req,
    );
  }

  Future<void> _rejectPassengerRequest(
    TicketModificationRequest req, {
    bool lockRequests = false,
  }) async {
    await FirestoreService.instance.resolveTicketRequest(
      req.id,
      status: TicketRequestStatus.rejected,
      resolutionNote: lockRequests
          ? 'Declined & locked by agency'
          : 'Declined by agency',
      lockRequests: lockRequests,
    );
    await _loadTickets();
  }

  Future<void> _toggleLockPassengerRequest(
    TicketModificationRequest req, {
    required bool lock,
  }) async {
    await FirestoreService.instance.resolveTicketRequest(
      req.id,
      status: req.status,
      resolutionNote: lock ? 'Locked by agency' : 'Unlocked by agency',
      lockRequests: lock,
    );
    await _loadTickets();
  }

  List<Ticket> _filteredTickets() {
    final q = _searchQuery.trim().toLowerCase();
    final activeOnly = _tickets.where((t) => !t.isCancelled).toList();
    return activeOnly.where((t) {
      if (_paymentFilter == 'paid' && !t.isFullyPaid) return false;
      if (_paymentFilter == 'due' && t.balanceDue <= 0) return false;
      if (_stopFilter != null &&
          t.boardingPoint.trim() != _stopFilter &&
          t.dropPoint.trim() != _stopFilter) {
        return false;
      }
      if (_branchFilter == 'mine' &&
          (widget.activeBranchId?.isNotEmpty ?? false)) {
        if (t.branchId != widget.activeBranchId) return false;
      } else if (_branchFilter != 'all' && _branchFilter != 'mine') {
        if (t.effectiveBranchLabel != _branchFilter) return false;
      }
      if (q.isEmpty) return true;
      return t.passengerName.toLowerCase().contains(q) ||
          t.passengerPhone.toLowerCase().contains(q) ||
          t.seatNumber.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q) ||
          t.boardingPoint.toLowerCase().contains(q) ||
          t.dropPoint.toLowerCase().contains(q) ||
          t.branchName.toLowerCase().contains(q) ||
          t.bookingAgentName.toLowerCase().contains(q) ||
          t.paymentMode.toLowerCase().contains(q);
    }).toList();
  }

  List<Ticket> _filteredCancelledTickets(List<Ticket> cancelled) {
    final q = _searchQuery.trim().toLowerCase();
    return cancelled.where((t) {
      final isPendingRefund =
          t.refundAmount > 0 && t.refundStatus == RefundStatus.pending;
      final isRefunded = t.refundStatus == RefundStatus.refunded;
      if (_refundFilter == 'pending' && !isPendingRefund) return false;
      if (_refundFilter == 'refunded' && !isRefunded) return false;
      if (q.isEmpty) return true;
      return t.passengerName.toLowerCase().contains(q) ||
          t.passengerPhone.toLowerCase().contains(q) ||
          t.seatNumber.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q);
    }).toList();
  }

  List<TicketModificationRequest> _filteredRequests(
    List<TicketModificationRequest> reqs,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    return reqs.where((r) {
      if (_requestFilter == 'pending' && !r.isPending) return false;
      if (_requestFilter == 'approved' &&
          r.status != TicketRequestStatus.approved) {
        return false;
      }
      if (_requestFilter == 'rejected' &&
          r.status != TicketRequestStatus.rejected) {
        return false;
      }
      if (_requestFilter == 'locked' && !r.requestsLocked) return false;
      if (q.isEmpty) return true;
      return r.passengerName.toLowerCase().contains(q) ||
          r.ticketId.toLowerCase().contains(q) ||
          r.reason.toLowerCase().contains(q) ||
          r.passengerPhone.toLowerCase().contains(q);
    }).toList();
  }

  Trip? _resolvedTrip(Trip? raw) =>
      raw == null ? null : (_editedTrips[raw.id] ?? raw);

  Future<void> _openExpensesSheet(Trip trip) async {
    final l10n = AppL10n.read(context);
    var curTrip = _resolvedTrip(trip) ?? trip;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String category = 'diesel';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cats = [
            ('diesel', l10n.catDiesel),
            ('toll', l10n.catToll),
            ('bhatta', l10n.catBhatta),
            ('maintenance', l10n.catMaintenance),
            ('other', l10n.catOther),
          ];
          return AlertDialog(
            title: Text('${l10n.tripExpensesBtn} • ${curTrip.id}'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: cats
                          .map((c) => ChoiceChip(
                                selected: category == c.$1,
                                label: Text(c.$2, style: const TextStyle(fontSize: 11.5)),
                                onSelected: (_) =>
                                    setDialogState(() => category = c.$1),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Amount (₹)',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.expenseNoteLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: Text(l10n.addExpenseBtn),
                      style: FilledButton.styleFrom(
                        backgroundColor: widget.primaryColor,
                      ),
                      onPressed: () async {
                        final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                        if (amt <= 0) return;
                        final exp = TripExpense(
                          id: 'EXP_${DateTime.now().millisecondsSinceEpoch}',
                          category: category,
                          amount: amt,
                          note: noteCtrl.text.trim(),
                          addedAt: DateTime.now(),
                        );
                        final updated = await FirestoreService.instance
                            .addTripExpense(curTrip.id, exp);
                        amountCtrl.clear();
                        noteCtrl.clear();
                        if (updated != null) {
                          _editedTrips[updated.id] = updated;
                          setDialogState(() => curTrip = updated);
                          if (mounted) setState(() {});
                        }
                      },
                    ),
                    const Divider(height: 18),
                    Text(
                      '${l10n.totalExpensesLabel}: ₹${curTrip.totalExpenses.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    for (final e in curTrip.expenses)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${e.category.toUpperCase()} • ₹${e.amount.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                        subtitle: e.note.isEmpty ? null : Text(e.note, style: const TextStyle(fontSize: 11.5)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                          onPressed: () async {
                            final updated = await FirestoreService.instance
                                .removeTripExpense(curTrip.id, e.id);
                            if (updated != null) {
                              _editedTrips[updated.id] = updated;
                              setDialogState(() => curTrip = updated);
                              if (mounted) setState(() {});
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.dismiss),
              ),
            ],
          );
        },
      ),
    );
    amountCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _openParcelsSheet(Trip trip, BusRoute? route) async {
    final l10n = AppL10n.read(context);
    var curTrip = _resolvedTrip(trip) ?? trip;
    final senderCtrl = TextEditingController();
    final receiverCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final freightCtrl = TextEditingController();
    final fromCtrl = TextEditingController(text: route?.origin ?? '');
    final toCtrl = TextEditingController(text: route?.destination ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text('${l10n.tripParcelsBtn} • ${curTrip.id}'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: fromCtrl,
                            decoration: InputDecoration(
                              labelText: l10n.boardingPointLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: toCtrl,
                            decoration: InputDecoration(
                              labelText: l10n.dropPointLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: senderCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.parcelSenderLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: receiverCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.parcelReceiverLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: descCtrl,
                            decoration: InputDecoration(
                              labelText: l10n.parcelDescLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: freightCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.parcelFreightLabel,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      icon: const Icon(Icons.inventory_2_outlined, size: 17),
                      label: Text(l10n.addParcelBtn),
                      style: FilledButton.styleFrom(
                        backgroundColor: widget.primaryColor,
                      ),
                      onPressed: () async {
                        final freight =
                            double.tryParse(freightCtrl.text.trim()) ?? 0;
                        if (receiverCtrl.text.trim().isEmpty || freight <= 0) {
                          return;
                        }
                        final lrNo =
                            'LR-${DateTime.now().millisecondsSinceEpoch % 100000}';
                        final parcel = TripParcel(
                          id: 'PRC_${DateTime.now().millisecondsSinceEpoch}',
                          lrNumber: lrNo,
                          senderName: senderCtrl.text.trim().isEmpty
                              ? 'Sender'
                              : senderCtrl.text.trim(),
                          receiverName: receiverCtrl.text.trim(),
                          fromStop: fromCtrl.text.trim().isEmpty
                              ? 'Origin'
                              : fromCtrl.text.trim(),
                          toStop: toCtrl.text.trim().isEmpty
                              ? 'Drop'
                              : toCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          freightAmount: freight,
                          paidAmount: freight,
                          createdAt: DateTime.now(),
                        );
                        final updated = await FirestoreService.instance
                            .addTripParcel(curTrip.id, parcel);
                        senderCtrl.clear();
                        receiverCtrl.clear();
                        descCtrl.clear();
                        freightCtrl.clear();
                        if (updated != null) {
                          _editedTrips[updated.id] = updated;
                          setDialogState(() => curTrip = updated);
                          if (mounted) setState(() {});
                        }
                      },
                    ),
                    const Divider(height: 18),
                    for (final p in curTrip.parcels)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${p.lrNumber} • ${p.fromStop} → ${p.toStop} (₹${p.freightAmount.toStringAsFixed(0)})',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                        subtitle: Text(
                          '${p.receiverName}${p.description.isNotEmpty ? " • ${p.description}" : ""}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            TextButton(
                              onPressed: () async {
                                final updated = await FirestoreService.instance
                                    .toggleTripParcelDelivered(
                                  curTrip.id,
                                  p.id,
                                  delivered: !p.isDelivered,
                                );
                                if (updated != null) {
                                  _editedTrips[updated.id] = updated;
                                  setDialogState(() => curTrip = updated);
                                  if (mounted) setState(() {});
                                }
                              },
                              child: Text(
                                p.isDelivered
                                    ? l10n.parcelDeliveredBadge
                                    : l10n.parcelMarkDelivered,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: p.isDelivered
                                      ? AppDesign.emerald
                                      : widget.primaryColor,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  size: 17, color: Colors.redAccent),
                              onPressed: () async {
                                final updated = await FirestoreService.instance
                                    .removeTripParcel(curTrip.id, p.id);
                                if (updated != null) {
                                  _editedTrips[updated.id] = updated;
                                  setDialogState(() => curTrip = updated);
                                  if (mounted) setState(() {});
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.dismiss),
              ),
            ],
          );
        },
      ),
    );
    senderCtrl.dispose();
    receiverCtrl.dispose();
    descCtrl.dispose();
    freightCtrl.dispose();
    fromCtrl.dispose();
    toCtrl.dispose();
  }

  Future<void> _exportTripCsv(Trip trip) async {
    final l10n = AppL10n.read(context);
    await ZReportAutoSaveService.instance.exportLedgerCsv(
      tenantId: widget.tenantId,
      tickets: _tickets,
      trips: [_resolvedTrip(trip) ?? trip],
      filenamePrefix: 'Trip_${trip.id}_Ledger',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(l10n.csvExportedSnack),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip = _resolvedTrip(
      widget.trips.where((t) => t.id == _selectedTripId).firstOrNull,
    );
    final matchedBus = activeTrip == null
        ? null
        : widget.buses.where((b) => b.id == activeTrip.busId).firstOrNull;
    final matchedRoute = activeTrip == null
        ? null
        : widget.routes.where((r) => r.id == activeTrip.routeId).firstOrNull;
    final activeTickets = _tickets.where((t) => !t.isCancelled).toList();
    final cancelledTickets = _tickets.where((t) => t.isCancelled).toList();
    final pendingRequests = _requests.where((r) => r.isPending).toList();
    final filtered = _filteredTickets();
    final filteredCancelled = _filteredCancelledTickets(cancelledTickets);
    final filteredRequests = _filteredRequests(_requests);
    final boardingStopSet = activeTickets
        .map((t) => t.boardingPoint.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (_stopFilter != null && !boardingStopSet.contains(_stopFilter)) {
      _stopFilter = null;
    }
    final branchNameSet = {
      ...activeTickets
          .map((t) => t.effectiveBranchLabel)
          .where((b) => b.isNotEmpty),
      ...widget.staff
          .where((s) => s.role == UserRole.branch)
          .map((s) => (s.branchName ?? '').trim().isNotEmpty
              ? s.branchName!.trim()
              : s.name.trim())
          .where((b) => b.isNotEmpty),
    }.toList()
      ..sort();

    final occupiedSeats = activeTickets.fold<int>(
      0,
      (sum, t) =>
          sum +
          t.seatNumber
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .length,
    );
    final l10n = AppL10n.of(context);
    final boardedCount = activeTickets.where((t) => t.isScanned).length;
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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
              children: [
                AppDesign.heroBlendArtwork(
                  assetPath: 'assets/images/agency_portal_hero.jpg',
                  width: 360,
                  opacity: 0.38,
                ),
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
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.morningTripMemoBookingsTitle,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 19,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      l10n.morningMemoSubtitle,
                                      style: const TextStyle(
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
                                label: l10n.ticketsCountChip(activeTickets.length),
                                color: Colors.white,
                              ),
                              _heroStatPill(
                                icon: Icons.event_seat_rounded,
                                label: l10n.seatsFractionChip(
                                  occupiedSeats,
                                  totalCapacity > 0 ? totalCapacity : null,
                                ),
                                color: const Color(0xFF93C5FD),
                              ),
                              _heroStatPill(
                                icon: Icons.verified_rounded,
                                label: l10n.boardedCountChipShort(boardedCount),
                                color: AppDesign.emerald,
                              ),
                              if (activeTrip != null && activeTrip.totalExpenses > 0)
                                _heroStatPill(
                                  icon: Icons.receipt_long_rounded,
                                  label: '${l10n.totalExpensesLabel}: ₹${activeTrip.totalExpenses.toStringAsFixed(0)}',
                                  color: AppDesign.coral,
                                ),
                              if (activeTrip != null && activeTrip.parcels.isNotEmpty)
                                _heroStatPill(
                                  icon: Icons.inventory_2_outlined,
                                  label: '${l10n.tripParcelsBtn}: ${activeTrip.parcels.length} (₹${activeTrip.totalParcelFreight.toStringAsFixed(0)})',
                                  color: AppDesign.amber,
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
                              label: Text(
                                l10n.morningMemoPdfBtn,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                          if (activeTrip != null)
                            OutlinedButton.icon(
                              onPressed: () => _exportTripZReportPdf(
                                activeTrip,
                                matchedBus,
                                matchedRoute,
                              ),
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
                              icon: const Icon(Icons.summarize_outlined, size: 17),
                              label: Text(
                                l10n.zReportBtn,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                          if (activeTrip != null && !widget.isBranchMode)
                            OutlinedButton.icon(
                              onPressed: () => _openExpensesSheet(activeTrip),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                              ),
                              icon: const Icon(Icons.receipt_long_rounded, size: 16),
                              label: Text(
                                l10n.tripExpensesBtn,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                          if (activeTrip != null && !widget.isBranchMode)
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _openParcelsSheet(activeTrip, matchedRoute),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                              ),
                              icon: const Icon(Icons.inventory_2_outlined, size: 16),
                              label: Text(
                                l10n.tripParcelsBtn,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                          if (activeTrip != null)
                            OutlinedButton.icon(
                              onPressed: () => _exportTripCsv(activeTrip),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                              ),
                              icon: const Icon(Icons.table_view_outlined, size: 16),
                              label: Text(
                                l10n.exportCsvBtn,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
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
                            label: Text(
                              l10n.refreshTtlBtn,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                        ],
                      );

                      if (isWideHero) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(flex: 5, child: headerInfo),
                            const SizedBox(width: 16),
                            Flexible(flex: 6, child: Align(alignment: Alignment.centerRight, child: heroActions)),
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
                      l10n.noTripsScheduledAddFirst,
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
                          labelText: l10n.selectTripLabel,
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
                          hintText: l10n.searchNamePhoneSeatHint,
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
                  // Clean Segmented Switcher + Booking Summary Pill
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      ConstrainedBox(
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
                                  title: l10n.byBoardingPointTab,
                                  icon: Icons.location_on_outlined,
                                  active: _groupByBoarding,
                                  onTap: () => setState(() => _groupByBoarding = true),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _segmentedTab(
                                  title: l10n.allBookedListTab,
                                  icon: Icons.format_list_bulleted_rounded,
                                  active: !_groupByBoarding,
                                  onTap: () => setState(() => _groupByBoarding = false),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      AppDesign.statusBadge(
                        label: l10n.bookingsSeatsSummaryChip(
                          filtered.length,
                          activeTickets.length,
                          occupiedSeats,
                        ),
                        color: widget.primaryColor,
                        icon: Icons.filter_list_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          selected: _memoSectionIndex == 0,
                          label: Text(
                            '${l10n.filterActiveBookings} (${activeTickets.length})',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          onSelected: (_) => setState(() => _memoSectionIndex = 0),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          selected: _memoSectionIndex == 1,
                          label: Text(
                            '${l10n.filterCancelledRefunds} (${cancelledTickets.length})',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          selectedColor: AppDesign.coral.withValues(alpha: 0.16),
                          onSelected: (_) => setState(() => _memoSectionIndex = 1),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          selected: _memoSectionIndex == 2,
                          label: Text(
                            '${l10n.filterPassengerRequests} (${pendingRequests.length})',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          selectedColor: AppDesign.amber.withValues(alpha: 0.2),
                          onSelected: (_) => setState(() => _memoSectionIndex = 2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Section-aware 0-quota sub-filters
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (_memoSectionIndex == 0) ...[
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterAll,
                            count: activeTickets.length,
                            selected: _paymentFilter == 'all' &&
                                _stopFilter == null &&
                                _branchFilter == 'all',
                            accent: widget.primaryColor,
                            onTap: () => setState(() {
                              _paymentFilter = 'all';
                              _stopFilter = null;
                              _branchFilter = 'all';
                            }),
                          ),
                          if (widget.isBranchMode &&
                              (widget.activeBranchId?.isNotEmpty ?? false)) ...[
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.myOfficeOnlyChip,
                              count: activeTickets
                                  .where((t) => t.branchId == widget.activeBranchId)
                                  .length,
                              selected: _branchFilter == 'mine',
                              accent: const Color(0xFF0EA5E9),
                              icon: Icons.apartment_rounded,
                              onTap: () => setState(() => _branchFilter =
                                  _branchFilter == 'mine' ? 'all' : 'mine'),
                            ),
                          ],
                          for (final br in branchNameSet) ...[
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: br,
                              count: activeTickets
                                  .where((t) => t.effectiveBranchLabel == br)
                                  .length,
                              selected: _branchFilter == br,
                              accent: const Color(0xFF0EA5E9),
                              icon: Icons.apartment_rounded,
                              onTap: () => setState(() => _branchFilter =
                                  _branchFilter == br ? 'all' : br),
                            ),
                          ],
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterPaidFullChip,
                            count: activeTickets.where((t) => t.isFullyPaid).length,
                            selected: _paymentFilter == 'paid',
                            accent: AppDesign.emerald,
                            onTap: () => setState(() => _paymentFilter =
                                _paymentFilter == 'paid' ? 'all' : 'paid'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterBalanceDueChip,
                            count: activeTickets.where((t) => t.balanceDue > 0).length,
                            selected: _paymentFilter == 'due',
                            accent: Colors.deepOrange,
                            onTap: () => setState(() => _paymentFilter =
                                _paymentFilter == 'due' ? 'all' : 'due'),
                          ),
                          for (final stop in boardingStopSet) ...[
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: stop,
                              selected: _stopFilter == stop,
                              accent: widget.primaryColor,
                              icon: Icons.location_on_outlined,
                              onTap: () => setState(() =>
                                  _stopFilter = _stopFilter == stop ? null : stop),
                            ),
                          ],
                        ] else if (_memoSectionIndex == 1) ...[
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterAll,
                            count: cancelledTickets.length,
                            selected: _refundFilter == 'all',
                            accent: AppDesign.coral,
                            onTap: () => setState(() => _refundFilter = 'all'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterRefundPendingChip,
                            count: cancelledTickets
                                .where((t) =>
                                    t.refundAmount > 0 &&
                                    t.refundStatus == RefundStatus.pending)
                                .length,
                            selected: _refundFilter == 'pending',
                            accent: AppDesign.amber,
                            onTap: () => setState(() => _refundFilter =
                                _refundFilter == 'pending' ? 'all' : 'pending'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterRefundedChip,
                            count: cancelledTickets
                                .where((t) =>
                                    t.refundStatus == RefundStatus.refunded)
                                .length,
                            selected: _refundFilter == 'refunded',
                            accent: AppDesign.emerald,
                            onTap: () => setState(() => _refundFilter =
                                _refundFilter == 'refunded' ? 'all' : 'refunded'),
                          ),
                        ] else ...[
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterAll,
                            count: _requests.length,
                            selected: _requestFilter == 'all',
                            accent: widget.primaryColor,
                            onTap: () => setState(() => _requestFilter = 'all'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterPendingChip,
                            count: _requests.where((r) => r.isPending).length,
                            selected: _requestFilter == 'pending',
                            accent: AppDesign.amber,
                            onTap: () => setState(() => _requestFilter =
                                _requestFilter == 'pending' ? 'all' : 'pending'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterApprovedChip,
                            count: _requests
                                .where((r) =>
                                    r.status == TicketRequestStatus.approved)
                                .length,
                            selected: _requestFilter == 'approved',
                            accent: AppDesign.emerald,
                            onTap: () => setState(() => _requestFilter =
                                _requestFilter == 'approved'
                                    ? 'all'
                                    : 'approved'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterRejectedChip,
                            count: _requests
                                .where((r) =>
                                    r.status == TicketRequestStatus.rejected)
                                .length,
                            selected: _requestFilter == 'rejected',
                            accent: AppDesign.coral,
                            onTap: () => setState(() => _requestFilter =
                                _requestFilter == 'rejected'
                                    ? 'all'
                                    : 'rejected'),
                          ),
                          const SizedBox(width: 6),
                          AppDesign.filterChipPill(
                            context,
                            label: l10n.filterLockedChip,
                            count: _requests
                                .where((r) => r.requestsLocked)
                                .length,
                            selected: _requestFilter == 'locked',
                            accent: Colors.deepPurple,
                            icon: Icons.lock_outline,
                            onTap: () => setState(() => _requestFilter =
                                _requestFilter == 'locked' ? 'all' : 'locked'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 3. Passenger Manifest / Cancelled Refunds / Requests Body
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_memoSectionIndex == 1)
              _buildCancelledSection(l10n, filteredCancelled)
            else if (_memoSectionIndex == 2)
              _buildRequestsSection(l10n, filteredRequests)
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
                      activeTickets.isEmpty
                          ? l10n.noTicketsBookedTripYet
                          : l10n.noBookingsMatchSearch,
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
              ..._buildGroupedSections(l10n, filtered, activeTrip, matchedBus, matchedRoute)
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
    AppL10n l10n,
    List<Ticket> tickets,
    Trip? trip,
    Bus? bus,
    BusRoute? route,
  ) {
    final grouped = <String, List<Ticket>>{};
    for (final t in tickets) {
      final key =
          t.boardingPoint.trim().isEmpty ? l10n.unspecifiedPickup : t.boardingPoint.trim();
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
                            l10n.pickupApproxTime(pickupTime),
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
                    label: l10n.paxCountBadge(entry.value.length),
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
    final l10n = AppL10n.of(context);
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
                label: ticket.isScanned ? l10n.boardedLabel : l10n.confirmedStatus,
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
              if (ticket.discountAmount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppDesign.emerald.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    l10n.discountBadgeText(
                      ticket.discountAmount,
                      ticket.discountLabel,
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppDesign.emerald,
                    ),
                  ),
                ),
              if (ticket.effectiveTotalFare > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (ticket.isFullyPaid ? AppDesign.emerald : Colors.deepOrange)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (ticket.isFullyPaid ? AppDesign.emerald : Colors.deepOrange)
                          .withValues(alpha: 0.30),
                    ),
                  ),
                  child: Text(
                    ticket.isFullyPaid
                        ? '${l10n.paidBadgeWord} ₹${ticket.paidAmount.toStringAsFixed(0)}'
                        : '₹${ticket.paidAmount.toStringAsFixed(0)} • ${l10n.dueBadgeAmount(ticket.balanceDue)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: ticket.isFullyPaid
                          ? AppDesign.emerald
                          : Colors.deepOrange.shade700,
                    ),
                  ),
                ),
              if (ticket.effectiveBranchLabel.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.30),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.apartment_rounded,
                        size: 12,
                        color: Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        ticket.effectiveBranchLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ],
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

          // Row 4: Clean Action Dock (Wraps neatly on narrow widths without overflow!)
          Wrap(
            spacing: 7,
            runSpacing: 7,
            alignment: WrapAlignment.spaceBetween,
            children: [
              OutlinedButton.icon(
                onPressed: ticket.passengerPhone.trim().isEmpty
                    ? null
                    : () => _callPassenger(ticket.passengerPhone),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppDesign.inkOf(context),
                  side: BorderSide(color: AppDesign.borderOf(context)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                ),
                icon: const Icon(Icons.call_rounded, size: 15),
                label: Text(
                  l10n.callBtn,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _sendWhatsAppConfirm(ticket, trip, bus, route),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: const Color(0xFF15803D),
                  side: const BorderSide(color: Color(0xFF86EFAC)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                ),
                icon: const Icon(Icons.verified_outlined, size: 15),
                label: Text(
                  l10n.waConfirmBtn,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _sendWhatsAppPdf(ticket, trip, bus, route),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 11),
                ),
                icon: const Icon(Icons.share_rounded, size: 15),
                label: Text(
                  l10n.waPdfBtn,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => downloadTicketPdf(printData),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: widget.primaryColor,
                  side: BorderSide(color: widget.primaryColor.withValues(alpha: 0.35)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
                label: Text(
                  l10n.pdfBtn,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              if (!ticket.isCancelled && ticket.balanceDue > 0)
                OutlinedButton.icon(
                  onPressed: () => _showCollectBalanceDialog(ticket),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.deepOrange.shade700,
                    side: BorderSide(color: Colors.deepOrange.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                  ),
                  icon: const Icon(Icons.currency_rupee_rounded, size: 15),
                  label: Text(
                    l10n.collectBalanceBtn,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              Tooltip(
                message: l10n.manageTicketBtn,
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => _openManageTicket(ticket),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: widget.primaryColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: widget.primaryColor.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: widget.primaryColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          l10n.manageTicketBtn,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                            color: widget.primaryColor,
                          ),
                        ),
                      ],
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

  Widget _buildCancelledSection(AppL10n l10n, List<Ticket> cancelled) {
    if (cancelled.isEmpty) {
      return Container(
        decoration: AppDesign.cardDecorationOf(context, radius: 20),
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Text(
            l10n.noCancelledTicketsYet,
            style: TextStyle(
              color: AppDesign.inkMutedOf(context),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Column(
      children: cancelled.map((t) {
        final isPendingRefund =
            t.refundAmount > 0 && t.refundStatus == RefundStatus.pending;
        final isRefunded = t.refundStatus == RefundStatus.refunded;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: AppDesign.cardDecorationOf(
            context,
            radius: 18,
            shadowColor: AppDesign.coral,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    '${t.passengerName} • ${t.id}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  AppDesign.statusBadge(
                    label: isRefunded
                        ? l10n.refundPaidChip(t.refundMethod)
                        : (isPendingRefund
                            ? l10n.refundPendingChip
                            : '₹0'),
                    color: isRefunded
                        ? AppDesign.emerald
                        : (isPendingRefund ? AppDesign.amber : AppDesign.coral),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Seat ${t.seatNumber} • ${t.boardingPoint} → ${t.dropPoint} • Fare ₹${t.fareAmount.toStringAsFixed(0)} • Fee ₹${t.cancellationFee.toStringAsFixed(0)} • Refund ₹${t.refundAmount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppDesign.inkMutedOf(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (t.cancellationReason.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  t.cancellationReason,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (isPendingRefund)
                    PopupMenuButton<String>(
                      onSelected: (method) => _markRefundPaid(t, method),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                            value: 'Cash', child: Text(l10n.refundCashOpt)),
                        PopupMenuItem(
                            value: 'UPI', child: Text(l10n.refundUpiOpt)),
                        PopupMenuItem(
                            value: 'Bank/Online',
                            child: Text(l10n.refundBankOpt)),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppDesign.emerald,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          l10n.markRefundPaidBtn,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _sendWaCancellationReceipt(t),
                    icon: const Icon(Icons.chat_outlined, size: 15),
                    label: Text(l10n.sendWaUpdateBtn),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRequestsSection(
    AppL10n l10n,
    List<TicketModificationRequest> reqs,
  ) {
    if (reqs.isEmpty) {
      return Container(
        decoration: AppDesign.cardDecorationOf(context, radius: 20),
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Text(
            l10n.noPassengerRequestsYet,
            style: TextStyle(
              color: AppDesign.inkMutedOf(context),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Column(
      children: reqs.map((r) {
        final typeLabel = switch (r.type) {
          TicketRequestType.cancel => l10n.reqCancelOpt,
          TicketRequestType.seatChange => l10n.reqSeatChangeOpt,
          TicketRequestType.reschedule => l10n.reqRescheduleOpt,
        };
        final color = r.status == TicketRequestStatus.approved
            ? AppDesign.emerald
            : (r.status == TicketRequestStatus.rejected
                ? AppDesign.coral
                : AppDesign.amber);
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: AppDesign.cardDecorationOf(context, radius: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    '${r.passengerName} • ${r.ticketId}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  AppDesign.statusBadge(
                    label: '$typeLabel • ${r.status.name.toUpperCase()}',
                    color: color,
                  ),
                  AppDesign.statusBadge(
                    label: l10n.requestAttemptsChip(
                      r.requestCount,
                      TicketModificationRequest.maxRequestsPerTicket,
                    ),
                    color: r.isLimitReached ? AppDesign.coral : AppDesign.royalIndigo,
                  ),
                  if (r.requestsLocked)
                    AppDesign.statusBadge(
                      label: l10n.requestsLockedBadge,
                      color: AppDesign.coral,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (r.currentSeat.isNotEmpty) 'Seat ${r.currentSeat}',
                  if (r.passengerPhone.isNotEmpty) r.passengerPhone,
                  if (r.requestedSeats.isNotEmpty) 'Wanted: ${r.requestedSeats}',
                  if (r.requestedDateOrTrip.isNotEmpty)
                    'Date/Trip: ${r.requestedDateOrTrip}',
                  if (r.type == TicketRequestType.cancel &&
                      (r.estimatedFee > 0 || r.estimatedRefund > 0))
                    'Est. Fee ₹${r.estimatedFee.toStringAsFixed(0)} • Refund ₹${r.estimatedRefund.toStringAsFixed(0)}',
                  if (r.reason.isNotEmpty) r.reason,
                ].join(' • '),
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppDesign.inkMutedOf(context),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (r.passengerPhone.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _callPassenger(r.passengerPhone),
                      icon: const Icon(Icons.call_rounded, size: 15),
                      label: Text(l10n.callBtn),
                    ),
                  if (r.isPending) ...[
                    FilledButton.icon(
                      onPressed: () => _approvePassengerRequest(r),
                      style: FilledButton.styleFrom(
                          backgroundColor: widget.primaryColor),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: Text(l10n.approveManageBtn),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _rejectPassengerRequest(r),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppDesign.coral),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: Text(l10n.rejectReqBtn),
                    ),
                    if (!r.requestsLocked)
                      FilledButton.icon(
                        onPressed: () =>
                            _rejectPassengerRequest(r, lockRequests: true),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppDesign.coral),
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: Text(l10n.rejectAndLockBtn),
                      ),
                  ],
                  if (r.requestsLocked)
                    OutlinedButton.icon(
                      onPressed: () =>
                          _toggleLockPassengerRequest(r, lock: false),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppDesign.emerald),
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: Text(l10n.unlockRequestsBtn),
                    ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
