import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';

/// Full Bus Tour / Charter booking studio + fleet charter ledger.
/// Includes Origin -> Optional Via -> Destination road discovery with KM options
/// (NO intermediate village stops) and Main Agency Edit/Change/Cancel controls.
class TourCharterTab extends StatefulWidget {
  final String tenantId;
  final String agencyName;
  final String agencyPhone;
  final List<Bus> buses;
  final Color primaryColor;
  final bool isBranchMode;
  final String? branchId;
  final String? branchName;
  final double branchCharterCommissionPercent;
  final bool isBookingLocked;
  final VoidCallback onChartersChanged;
  final RouteDiscoveryService? discoveryService;

  const TourCharterTab({
    super.key,
    required this.tenantId,
    required this.agencyName,
    this.agencyPhone = '',
    required this.buses,
    required this.primaryColor,
    this.isBranchMode = false,
    this.branchId,
    this.branchName,
    this.branchCharterCommissionPercent = 0.0,
    this.isBookingLocked = false,
    required this.onChartersChanged,
    this.discoveryService,
  });

  @override
  State<TourCharterTab> createState() => _TourCharterTabState();
}

class _TourCharterTabState extends State<TourCharterTab> {
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _originCtrl = TextEditingController();
  final _destinationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totalAmountCtrl = TextEditingController();
  final _advancePaidCtrl = TextEditingController(text: '0');
  final _customCommPctCtrl = TextEditingController(text: '0');
  final _searchCtrl = TextEditingController();

  late final RouteDiscoveryService _discovery;
  List<String> _viaNames = [];
  String _selectedRoadSummary = '';
  double _selectedDistanceKm = 0.0;
  int _selectedDurationMinutes = 0;
  bool _isRoundTrip = false;
  int _routeSelectorResetNonce = 0;

  String? _selectedBusId;
  DateTime _startDate =
      BusCharterBooking.dateOnly(DateTime.now().add(const Duration(days: 1)));
  DateTime _endDate =
      BusCharterBooking.dateOnly(DateTime.now().add(const Duration(days: 1)));
  TimeOfDay _departureTime = const TimeOfDay(hour: 6, minute: 0);
  bool _confirmedWithAgency = false;
  bool _submitting = false;
  String _statusFilter = 'all'; // 'all' | 'confirmed' | 'cancelled'
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _discovery = widget.discoveryService ?? RouteDiscoveryService();
    if (widget.buses.isNotEmpty) {
      _selectedBusId = widget.buses.first.id;
    }
  }

  @override
  void didUpdateWidget(covariant TourCharterTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedBusId == null && widget.buses.isNotEmpty) {
      _selectedBusId = widget.buses.first.id;
    } else if (_selectedBusId != null &&
        !widget.buses.any((b) => b.id == _selectedBusId)) {
      _selectedBusId = widget.buses.firstOrNull?.id;
    }
  }

  @override
  void dispose() {
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _originCtrl.dispose();
    _destinationCtrl.dispose();
    _notesCtrl.dispose();
    _totalAmountCtrl.dispose();
    _advancePaidCtrl.dispose();
    _customCommPctCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Bus? get _selectedBus =>
      _selectedBusId == null
          ? null
          : widget.buses.where((b) => b.id == _selectedBusId).firstOrNull;

  double get _effectiveCommPct {
    if (widget.isBranchMode) {
      return widget.branchCharterCommissionPercent.clamp(0.0, 50.0).toDouble();
    }
    return (double.tryParse(_customCommPctCtrl.text.trim()) ?? 0.0)
        .clamp(0.0, 50.0)
        .toDouble();
  }

  String _fmtDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  String _fmtTimeOfDay(TimeOfDay t) {
    final h12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '${h12.toString().padLeft(2, '0')}:$m $period';
  }

  TimeOfDay _parseTimeOfDay(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false)
        .firstMatch(raw.trim());
    if (match == null) return const TimeOfDay(hour: 6, minute: 0);
    var hour = int.tryParse(match.group(1)!) ?? 6;
    final minute = (int.tryParse(match.group(2)!) ?? 0).clamp(0, 59);
    final period = match.group(3)?.toUpperCase();
    if (period == 'PM' && hour < 12) hour += 12;
    if (period == 'AM' && hour == 12) hour = 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute);
  }

  Future<void> _pickDepartureTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _departureTime,
    );
    if (picked == null) return;
    setState(() => _departureTime = picked);
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final today = BusCharterBooking.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today.subtract(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    final norm = BusCharterBooking.dateOnly(picked);
    setState(() {
      if (isStart) {
        _startDate = norm;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = norm.isBefore(_startDate) ? _startDate : norm;
      }
    });
  }

  Future<void> _callMainAgency() async {
    final phone = widget.agencyPhone.trim();
    if (phone.isEmpty) return;
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: clean);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppDesign.coral : AppDesign.emerald,
      ),
    );
  }

  Future<void> _submitCharter() async {
    final l10n = context.l10n;
    if (widget.isBookingLocked) {
      _showSnack(l10n.subscriptionLockedTitle, isError: true);
      return;
    }
    if (widget.isBranchMode && !_confirmedWithAgency) {
      _showSnack(l10n.tourConfirmAgencyRequiredErr, isError: true);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final bus = _selectedBus;
    if (bus == null) {
      _showSnack(l10n.tourNoBusesHint, isError: true);
      return;
    }
    if (_endDate.isBefore(_startDate)) {
      _showSnack(l10n.tourEndBeforeStartErr, isError: true);
      return;
    }

    final totalAmt = double.tryParse(_totalAmountCtrl.text.trim()) ?? 0.0;
    if (totalAmt <= 0) {
      _showSnack(l10n.tourInvalidFareErr, isError: true);
      return;
    }
    final advanceAmt = double.tryParse(_advancePaidCtrl.text.trim()) ?? 0.0;
    if (advanceAmt < 0) {
      _showSnack(l10n.depositNegativeErr, isError: true);
      return;
    }
    if (advanceAmt > totalAmt + 0.001) {
      _showSnack(l10n.depositExceedsFareErr(totalAmt), isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      await FirestoreService.instance.bookBusCharter(
        tenantId: widget.tenantId,
        busId: bus.id,
        startDate: _startDate,
        endDate: _endDate,
        customerName: _customerNameCtrl.text.trim(),
        customerPhone: _customerPhoneCtrl.text.trim(),
        origin: _originCtrl.text.trim(),
        viaStops: _viaNames,
        destination: _destinationCtrl.text.trim(),
        selectedRoadSummary: _selectedRoadSummary,
        distanceKm: _selectedDistanceKm,
        durationMinutes: _selectedDurationMinutes,
        departureTime: _fmtTimeOfDay(_departureTime),
        isRoundTrip: _isRoundTrip,
        notes: _notesCtrl.text.trim(),
        totalAmount: totalAmt,
        advancePaid: advanceAmt,
        commissionPercent: _effectiveCommPct,
        branchId: widget.isBranchMode ? (widget.branchId ?? '') : '',
        branchName: widget.isBranchMode ? (widget.branchName ?? '') : '',
        confirmedWithAgency: !widget.isBranchMode || _confirmedWithAgency,
      );
      if (!mounted) return;
      _customerNameCtrl.clear();
      _customerPhoneCtrl.clear();
      _originCtrl.clear();
      _destinationCtrl.clear();
      _notesCtrl.clear();
      _totalAmountCtrl.clear();
      _advancePaidCtrl.text = '0';
      setState(() {
        _submitting = false;
        _confirmedWithAgency = false;
        _viaNames = [];
        _selectedRoadSummary = '';
        _selectedDistanceKm = 0.0;
        _selectedDurationMinutes = 0;
        _isRoundTrip = false;
        _departureTime = const TimeOfDay(hour: 6, minute: 0);
        _routeSelectorResetNonce++;
      });
      _showSnack(l10n.tourBookingSuccessSnack);
      widget.onChartersChanged();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  /// Main Agency ONLY: edit or change route/via/road, bus, dates, or fare on a charter.
  Future<void> _showEditCharterDialog(Bus bus, BusCharterBooking charter) async {
    final l10n = context.l10n;
    final editFormKey = GlobalKey<FormState>();
    var editBusId = bus.id;
    var editStart = charter.startDate;
    var editEnd = charter.endDate;
    final nameCtrl = TextEditingController(text: charter.customerName);
    final phoneCtrl = TextEditingController(text: charter.customerPhone);
    final originCtrl = TextEditingController(text: charter.origin);
    final destCtrl = TextEditingController(text: charter.destination);
    final notesCtrl = TextEditingController(text: charter.notes);
    final totalCtrl =
        TextEditingController(text: charter.totalAmount.toStringAsFixed(0));
    final advCtrl =
        TextEditingController(text: charter.advancePaid.toStringAsFixed(0));
    final commCtrl = TextEditingController(
      text: charter.commissionPercent.toStringAsFixed(
        charter.commissionPercent == charter.commissionPercent.roundToDouble()
            ? 0
            : 1,
      ),
    );
    var editVias = List<String>.from(charter.viaStops);
    var editRoadSummary = charter.selectedRoadSummary;
    var editDistanceKm = charter.distanceKm;
    var editDurationMin = charter.durationMinutes;
    var editIsRoundTrip = charter.isRoundTrip;
    var editDepartureTime = charter.departureTime.isNotEmpty
        ? _parseTimeOfDay(charter.departureTime)
        : const TimeOfDay(hour: 6, minute: 0);
    var saving = false;
    String? dialogErr;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final adaptiveAccent =
              AppDesign.adaptiveAccent(ctx, widget.primaryColor);
          final parsedTot = double.tryParse(totalCtrl.text.trim()) ?? 0.0;
          final parsedPct = (double.tryParse(commCtrl.text.trim()) ?? 0.0)
              .clamp(0.0, 50.0)
              .toDouble();
          final previewComm = (parsedTot * parsedPct / 100.0).roundToDouble();

          return AlertDialog(
            title: Text(
              l10n.tourEditCharterTitle,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
            content: SizedBox(
              width: 660,
              child: SingleChildScrollView(
                child: Form(
                  key: editFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (charter.branchName.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppDesign.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${charter.branchName} • ${charter.commissionPercent.toStringAsFixed(charter.commissionPercent == charter.commissionPercent.roundToDouble() ? 0 : 1)}% ${l10n.tourCommShort}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: AppDesign.amber,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      DropdownButtonFormField<String>(
                        key: ValueKey('edit_bus_$editBusId'),
                        initialValue: widget.buses.any((b) => b.id == editBusId)
                            ? editBusId
                            : widget.buses.firstOrNull?.id,
                        isExpanded: true,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.tourSelectBusLabel,
                          prefixIcon: Icons.directions_bus_rounded,
                          accent: adaptiveAccent,
                        ),
                        items: widget.buses
                            .map((b) => DropdownMenuItem<String>(
                                  value: b.id,
                                  child: Text(
                                    '${b.busNumber} • ${b.layoutType == BusLayoutType.sleeper ? "Sleeper" : "Seater"} (${b.totalSeats})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDlg(() => editBusId = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _DatePickerTile(
                              label: l10n.tourStartDateLabel,
                              dateText: _fmtDate(editStart),
                              accent: adaptiveAccent,
                              onTap: () async {
                                final today =
                                    BusCharterBooking.dateOnly(DateTime.now());
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: editStart,
                                  firstDate: today.subtract(
                                      const Duration(days: 30)),
                                  lastDate:
                                      today.add(const Duration(days: 365)),
                                );
                                if (picked == null) return;
                                setDlg(() {
                                  editStart =
                                      BusCharterBooking.dateOnly(picked);
                                  if (editEnd.isBefore(editStart)) {
                                    editEnd = editStart;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DatePickerTile(
                              label: l10n.tourEndDateLabel,
                              dateText: _fmtDate(editEnd),
                              accent: adaptiveAccent,
                              onTap: () async {
                                final today =
                                    BusCharterBooking.dateOnly(DateTime.now());
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: editEnd.isBefore(editStart)
                                      ? editStart
                                      : editEnd,
                                  firstDate: editStart,
                                  lastDate:
                                      today.add(const Duration(days: 365)),
                                );
                                if (picked == null) return;
                                setDlg(() {
                                  editEnd = BusCharterBooking.dateOnly(picked);
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _DatePickerTile(
                        label: l10n.tourDepartureTimeLabel,
                        dateText: _fmtTimeOfDay(editDepartureTime),
                        accent: adaptiveAccent,
                        icon: Icons.schedule_rounded,
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: editDepartureTime,
                          );
                          if (picked == null) return;
                          setDlg(() => editDepartureTime = picked);
                        },
                      ),
                      const SizedBox(height: 12),
                      _TourRouteSelectorSection(
                        discovery: _discovery,
                        originController: originCtrl,
                        destinationController: destCtrl,
                        initialViaNames: editVias,
                        initialRoadSummary: editRoadSummary,
                        initialDistanceKm: editDistanceKm,
                        initialDurationMinutes: editDurationMin,
                        initialIsRoundTrip: editIsRoundTrip,
                        accent: adaptiveAccent,
                        onRouteChanged: ({
                          required List<String> viaNames,
                          required String roadSummary,
                          required double distanceKm,
                          required int durationMinutes,
                          required bool isRoundTrip,
                        }) {
                          setDlg(() {
                            editVias = viaNames;
                            editRoadSummary = roadSummary;
                            editDistanceKm = distanceKm;
                            editDurationMin = durationMinutes;
                            editIsRoundTrip = isRoundTrip;
                          });
                        },
                        onApplyEstimatedFare: (amt) {
                          totalCtrl.text = amt.toStringAsFixed(0);
                          setDlg(() {});
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: nameCtrl,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.passengerNameLabel,
                                prefixIcon: Icons.person_outline_rounded,
                                accent: adaptiveAccent,
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? l10n.enterPassengerNameError
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.phoneNumberLabel,
                                prefixIcon: Icons.phone_outlined,
                                accent: adaptiveAccent,
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 8)
                                      ? l10n.enterValidPhoneError
                                      : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: notesCtrl,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.tourNotesOptLabel,
                          prefixIcon: Icons.notes_rounded,
                          accent: adaptiveAccent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: totalCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setDlg(() {}),
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourTotalFareLabel,
                                prefixIcon: Icons.currency_rupee_rounded,
                                accent: adaptiveAccent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: advCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setDlg(() {}),
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourAdvancePaidLabel,
                                prefixIcon:
                                    Icons.account_balance_wallet_outlined,
                                accent: AppDesign.emerald,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: commCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setDlg(() {}),
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourCommissionRateLabel,
                                prefixIcon: Icons.percent_rounded,
                                accent: AppDesign.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (parsedTot > 0) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            AppDesign.statusBadge(
                              label:
                                  '${l10n.tourCommShort}: ₹${previewComm.toStringAsFixed(0)}',
                              color: Colors.amber.shade700,
                              backgroundColor:
                                  Colors.amber.withValues(alpha: 0.16),
                            ),
                            if (editDistanceKm > 0)
                              AppDesign.statusBadge(
                                label:
                                    '${editDistanceKm.toStringAsFixed(0)} km • $editRoadSummary',
                                color: adaptiveAccent,
                                backgroundColor:
                                    adaptiveAccent.withValues(alpha: 0.14),
                              ),
                          ],
                        ),
                      ],
                      if (dialogErr != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          dialogErr!,
                          style: const TextStyle(
                            color: AppDesign.coral,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.primaryColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: saving
                    ? null
                    : () async {
                        if (!editFormKey.currentState!.validate()) return;
                        final tot =
                            double.tryParse(totalCtrl.text.trim()) ?? 0.0;
                        final adv =
                            double.tryParse(advCtrl.text.trim()) ?? 0.0;
                        final pct =
                            double.tryParse(commCtrl.text.trim()) ?? 0.0;
                        setDlg(() {
                          saving = true;
                          dialogErr = null;
                        });
                        try {
                          await FirestoreService.instance.updateBusCharter(
                            tenantId: widget.tenantId,
                            oldBusId: bus.id,
                            charterId: charter.id,
                            newBusId: editBusId,
                            startDate: editStart,
                            endDate: editEnd,
                            customerName: nameCtrl.text.trim(),
                            customerPhone: phoneCtrl.text.trim(),
                            origin: originCtrl.text.trim(),
                            viaStops: editVias,
                            destination: destCtrl.text.trim(),
                            selectedRoadSummary: editRoadSummary,
                            distanceKm: editDistanceKm,
                            durationMinutes: editDurationMin,
                            departureTime: _fmtTimeOfDay(editDepartureTime),
                            isRoundTrip: editIsRoundTrip,
                            notes: notesCtrl.text.trim(),
                            totalAmount: tot,
                            advancePaid: adv,
                            commissionPercent: pct,
                          );
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          setDlg(() {
                            saving = false;
                            dialogErr = e
                                .toString()
                                .replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(l10n.saveChangesBtn),
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    phoneCtrl.dispose();
    originCtrl.dispose();
    destCtrl.dispose();
    notesCtrl.dispose();
    totalCtrl.dispose();
    advCtrl.dispose();
    commCtrl.dispose();

    if (saved == true && mounted) {
      _showSnack(l10n.tourUpdatedSnack);
      widget.onChartersChanged();
    }
  }

  Future<void> _showCollectBalanceDialog(
    Bus bus,
    BusCharterBooking charter,
  ) async {
    final l10n = context.l10n;
    final ctrl = TextEditingController(
      text: charter.balanceDue.toStringAsFixed(0),
    );
    String? err;
    final collected = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l10n.tourBalanceCollectBtn),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${bus.busNumber} • ${charter.routeDisplayLabel}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                'Balance Due: ₹${charter.balanceDue.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppDesign.coral,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  if (err != null) setDlg(() => err = null);
                },
                decoration: premiumInputDecoration(
                  ctx,
                  label: l10n.collectBalanceBtn,
                  prefixIcon: Icons.currency_rupee_rounded,
                  accent: AppDesign.emerald,
                ).copyWith(errorText: err),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppDesign.emerald,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final val = double.tryParse(ctrl.text.trim()) ?? 0.0;
                if (val <= 0) {
                  setDlg(() => err = l10n.depositNegativeErr);
                  return;
                }
                if (val > charter.balanceDue + 0.001) {
                  setDlg(() => err = l10n.collectExceedsDueErr(charter.balanceDue));
                  return;
                }
                Navigator.pop(ctx, val);
              },
              child: Text(l10n.saveChangesBtn),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (collected == null || !mounted) return;
    try {
      await FirestoreService.instance.collectCharterBalance(
        tenantId: widget.tenantId,
        busId: bus.id,
        charterId: charter.id,
        additionalPaid: collected,
      );
      _showSnack(l10n.saveChangesBtn);
      widget.onChartersChanged();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _confirmCancelCharter(Bus bus, BusCharterBooking charter) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tourCancelCharterBtn),
        content: Text(
          l10n.tourCancelConfirmBody(bus.busNumber, charter.routeDisplayLabel),
        ),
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
            child: Text(l10n.tourCancelCharterBtn),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await FirestoreService.instance.cancelBusCharter(
        tenantId: widget.tenantId,
        busId: bus.id,
        charterId: charter.id,
      );
      _showSnack(l10n.tourCancelCharterBtn);
      widget.onChartersChanged();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isMobile = MediaQuery.of(context).size.width < 680;
    final adaptiveAccent = AppDesign.adaptiveAccent(context, widget.primaryColor);
    final selectedBus = _selectedBus;
    final overlappingCharter =
        selectedBus?.charterOverlappingRange(_startDate, _endDate);
    final daysCount = _endDate.difference(_startDate).inDays + 1;

    final parsedTotal = double.tryParse(_totalAmountCtrl.text.trim()) ?? 0.0;
    final parsedAdvance = double.tryParse(_advancePaidCtrl.text.trim()) ?? 0.0;
    final commPct = _effectiveCommPct;
    final commAmt = parsedTotal > 0
        ? (parsedTotal * commPct / 100.0).roundToDouble()
        : 0.0;
    final agencyShare =
        (parsedTotal - commAmt) > 0 ? (parsedTotal - commAmt) : 0.0;
    final balanceDue =
        (parsedTotal - parsedAdvance) > 0 ? (parsedTotal - parsedAdvance) : 0.0;

    // Gather all charters across fleet sorted by startDate desc
    final allEntries = <({Bus bus, BusCharterBooking charter})>[];
    for (final bus in widget.buses) {
      for (final c in bus.charterBookings) {
        allEntries.add((bus: bus, charter: c));
      }
    }
    allEntries.sort((a, b) => b.charter.startDate.compareTo(a.charter.startDate));

    final q = _searchQuery.trim().toLowerCase();
    final filteredEntries = allEntries.where((entry) {
      if (_statusFilter == 'confirmed' && !entry.charter.isActive) return false;
      if (_statusFilter == 'cancelled' && entry.charter.isActive) return false;
      if (q.isEmpty) return true;
      return entry.bus.busNumber.toLowerCase().contains(q) ||
          entry.charter.customerName.toLowerCase().contains(q) ||
          entry.charter.customerPhone.toLowerCase().contains(q) ||
          entry.charter.routeDisplayLabel.toLowerCase().contains(q) ||
          entry.charter.selectedRoadSummary.toLowerCase().contains(q) ||
          entry.charter.branchName.toLowerCase().contains(q);
    }).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Card
          Container(
            width: double.infinity,
            decoration: AppDesign.cardDecorationOf(
              context,
              radius: 26,
              shadowColor: widget.primaryColor,
            ),
            padding: EdgeInsets.all(isMobile ? 16 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppDesign.glowingIconBox(
                      icon: Icons.tour_rounded,
                      color: widget.primaryColor,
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
                            l10n.tourCharterBannerTitle,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              color: AppDesign.inkOf(context),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            l10n.tourCharterBannerSub,
                            style: TextStyle(
                              color: AppDesign.inkMutedOf(context),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Mandatory Pre-Booking Agency Call Notice
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppDesign.amber.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppDesign.amber.withValues(alpha: 0.55),
                      width: 1.4,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppDesign.amber.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.phone_in_talk_rounded,
                              color: AppDesign.amber,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.tourCallAgencyTitle,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: AppDesign.inkOf(context),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.tourCallAgencyBody,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: AppDesign.inkMutedOf(context),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (widget.isBranchMode) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (widget.agencyPhone.trim().isNotEmpty)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppDesign.amber,
                                  foregroundColor: Colors.black87,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _callMainAgency,
                                icon: const Icon(Icons.call_rounded, size: 17),
                                label: Text(
                                  '${l10n.callMainAgencyBtn} (${widget.agencyPhone.trim()})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            AppDesign.statusBadge(
                              label:
                                  '${l10n.tourCommissionRateLabel}: ${commPct.toStringAsFixed(commPct == commPct.roundToDouble() ? 0 : 1)}%',
                              color: AppDesign.emerald,
                              backgroundColor:
                                  AppDesign.emerald.withValues(alpha: 0.16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(
                            () => _confirmedWithAgency = !_confirmedWithAgency,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _confirmedWithAgency
                                  ? AppDesign.emerald.withValues(alpha: 0.12)
                                  : AppDesign.surfaceOf(context)
                                      .withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _confirmedWithAgency
                                    ? AppDesign.emerald
                                    : AppDesign.amber.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: _confirmedWithAgency,
                                  activeColor: AppDesign.emerald,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(
                                    () => _confirmedWithAgency = v ?? false,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    l10n.tourConfirmAgencyCheckbox,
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
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // New Full Bus Charter Form
                if (widget.buses.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppDesign.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppDesign.borderOf(context)),
                    ),
                    child: Center(
                      child: Text(
                        l10n.tourNoBusesHint,
                        style: TextStyle(
                          color: AppDesign.inkMutedOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  Form(
                    key: _formKey,
                    child: LayoutBuilder(
                      builder: (ctx, constraints) {
                        final twoColumn = constraints.maxWidth >= 940;

                        final scheduleSection = PremiumFormSection(
                          title: l10n.tourScheduleSection,
                          icon: Icons.directions_bus_filled_rounded,
                          accent: adaptiveAccent,
                          children: [
                            DropdownButtonFormField<String>(
                              key: ValueKey('tour_bus_${_selectedBusId ?? 'none'}'),
                              initialValue: _selectedBusId,
                              isExpanded: true,
                              decoration: premiumInputDecoration(
                                context,
                                label: l10n.tourSelectBusLabel,
                                prefixIcon: Icons.directions_bus_rounded,
                                accent: adaptiveAccent,
                              ),
                              items: widget.buses
                                  .map(
                                    (b) => DropdownMenuItem<String>(
                                      value: b.id,
                                      child: Text(
                                        '${b.busNumber} • ${b.layoutType == BusLayoutType.sleeper ? "Sleeper" : "Seater"} (${b.totalSeats} seats)${b.activeCharters.isNotEmpty ? " • ${b.activeCharters.length} tour(s)" : ""}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() => _selectedBusId = v),
                            ),
                            if (selectedBus != null &&
                                selectedBus.activeCharters.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: selectedBus.activeCharters
                                    .take(4)
                                    .map(
                                      (c) => AppDesign.statusBadge(
                                        label:
                                            '${_fmtDate(c.startDate)}→${_fmtDate(c.endDate)}: ${c.routeDisplayLabel}',
                                        color: AppDesign.amber,
                                        backgroundColor:
                                            AppDesign.amber.withValues(alpha: 0.14),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            const SizedBox(height: 14),
                            LayoutBuilder(
                              builder: (cCtx, c) {
                                final wide = c.maxWidth >= 560;
                                final startTile = _DatePickerTile(
                                  label: l10n.tourStartDateLabel,
                                  dateText: _fmtDate(_startDate),
                                  accent: adaptiveAccent,
                                  onTap: () => _pickDate(isStart: true),
                                );
                                final timeTile = _DatePickerTile(
                                  label: l10n.tourDepartureTimeLabel,
                                  dateText: _fmtTimeOfDay(_departureTime),
                                  accent: adaptiveAccent,
                                  icon: Icons.schedule_rounded,
                                  onTap: _pickDepartureTime,
                                );
                                final endTile = _DatePickerTile(
                                  label: l10n.tourEndDateLabel,
                                  dateText: _fmtDate(_endDate),
                                  accent: adaptiveAccent,
                                  badge: l10n.tourDaysCount(daysCount),
                                  onTap: () => _pickDate(isStart: false),
                                );
                                if (wide) {
                                  return Row(
                                    children: [
                                      Expanded(child: startTile),
                                      const SizedBox(width: 10),
                                      Expanded(child: timeTile),
                                      const SizedBox(width: 10),
                                      Expanded(child: endTile),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: startTile),
                                        const SizedBox(width: 10),
                                        Expanded(child: timeTile),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    endTile,
                                  ],
                                );
                              },
                            ),
                            if (overlappingCharter != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppDesign.coral.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppDesign.coral.withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.block_rounded,
                                      color: AppDesign.coral,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l10n.tourBookedDatesWarn(
                                          overlappingCharter.routeDisplayLabel,
                                          '${_fmtDate(overlappingCharter.startDate)} → ${_fmtDate(overlappingCharter.endDate)}',
                                        ),
                                        style: const TextStyle(
                                          color: AppDesign.coral,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );

                        final routeSection = PremiumFormSection(
                          title: l10n.tourRouteSection,
                          icon: Icons.alt_route_rounded,
                          accent: adaptiveAccent,
                          children: [
                            _TourRouteSelectorSection(
                              key: ValueKey('tour_route_sel_$_routeSelectorResetNonce'),
                              discovery: _discovery,
                              originController: _originCtrl,
                              destinationController: _destinationCtrl,
                              initialViaNames: _viaNames,
                              initialRoadSummary: _selectedRoadSummary,
                              initialDistanceKm: _selectedDistanceKm,
                              initialDurationMinutes: _selectedDurationMinutes,
                              initialIsRoundTrip: _isRoundTrip,
                              accent: adaptiveAccent,
                              onRouteChanged: ({
                                required List<String> viaNames,
                                required String roadSummary,
                                required double distanceKm,
                                required int durationMinutes,
                                required bool isRoundTrip,
                              }) {
                                setState(() {
                                  _viaNames = viaNames;
                                  _selectedRoadSummary = roadSummary;
                                  _selectedDistanceKm = distanceKm;
                                  _selectedDurationMinutes = durationMinutes;
                                  _isRoundTrip = isRoundTrip;
                                });
                              },
                              onApplyEstimatedFare: (amt) {
                                _totalAmountCtrl.text = amt.toStringAsFixed(0);
                                setState(() {});
                              },
                            ),
                          ],
                        );

                        final billingSection = PremiumFormSection(
                          title: l10n.tourBillingSection,
                          icon: Icons.payments_outlined,
                          accent: AppDesign.emerald,
                          children: [
                            LayoutBuilder(
                              builder: (bCtx, bc) {
                                final wide = bc.maxWidth >= 460;
                                final nameField = TextFormField(
                                  controller: _customerNameCtrl,
                                  decoration: premiumInputDecoration(
                                    bCtx,
                                    label: l10n.passengerNameLabel,
                                    prefixIcon: Icons.person_outline_rounded,
                                    accent: adaptiveAccent,
                                  ),
                                  validator: (v) => (v == null || v.trim().isEmpty)
                                      ? l10n.enterPassengerNameError
                                      : null,
                                );
                                final phoneField = TextFormField(
                                  controller: _customerPhoneCtrl,
                                  keyboardType: TextInputType.phone,
                                  decoration: premiumInputDecoration(
                                    bCtx,
                                    label: l10n.phoneNumberLabel,
                                    prefixIcon: Icons.phone_outlined,
                                    accent: adaptiveAccent,
                                  ),
                                  validator: (v) =>
                                      (v == null || v.trim().length < 8)
                                          ? l10n.enterValidPhoneError
                                          : null,
                                );
                                if (wide) {
                                  return Row(
                                    children: [
                                      Expanded(child: nameField),
                                      const SizedBox(width: 12),
                                      Expanded(child: phoneField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    nameField,
                                    const SizedBox(height: 12),
                                    phoneField,
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _notesCtrl,
                              decoration: premiumInputDecoration(
                                context,
                                label: l10n.tourNotesOptLabel,
                                prefixIcon: Icons.notes_rounded,
                                accent: adaptiveAccent,
                              ),
                            ),
                            const SizedBox(height: 14),
                            LayoutBuilder(
                              builder: (bCtx, bc) {
                                final wide = bc.maxWidth >= 460;
                                final totalField = TextFormField(
                                  controller: _totalAmountCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  onChanged: (_) => setState(() {}),
                                  decoration: premiumInputDecoration(
                                    bCtx,
                                    label: l10n.tourTotalFareLabel,
                                    prefixIcon: Icons.currency_rupee_rounded,
                                    accent: adaptiveAccent,
                                  ),
                                  validator: (v) {
                                    final amt =
                                        double.tryParse(v?.trim() ?? '') ?? 0;
                                    if (amt <= 0) return l10n.tourInvalidFareErr;
                                    return null;
                                  },
                                );
                                final advField = TextFormField(
                                  controller: _advancePaidCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  onChanged: (_) => setState(() {}),
                                  decoration: premiumInputDecoration(
                                    bCtx,
                                    label: l10n.tourAdvancePaidLabel,
                                    prefixIcon:
                                        Icons.account_balance_wallet_outlined,
                                    accent: AppDesign.emerald,
                                  ),
                                  validator: (v) {
                                    final adv =
                                        double.tryParse(v?.trim() ?? '') ?? 0;
                                    if (adv < 0) return l10n.depositNegativeErr;
                                    final tot = double.tryParse(
                                            _totalAmountCtrl.text.trim()) ??
                                        0;
                                    if (tot > 0 && adv > tot + 0.001) {
                                      return l10n.depositExceedsFareErr(tot);
                                    }
                                    return null;
                                  },
                                );
                                if (wide) {
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: totalField),
                                      const SizedBox(width: 12),
                                      Expanded(child: advField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    totalField,
                                    const SizedBox(height: 12),
                                    advField,
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 14),
                            if (widget.isBranchMode)
                              InputDecorator(
                                decoration: premiumInputDecoration(
                                  context,
                                  label: l10n.tourCommissionRateLabel,
                                  prefixIcon: Icons.lock_outline_rounded,
                                  accent: AppDesign.emerald,
                                ),
                                child: Text(
                                  '${commPct.toStringAsFixed(commPct == commPct.roundToDouble() ? 0 : 1)}%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppDesign.emerald,
                                    fontSize: 14,
                                  ),
                                ),
                              )
                            else
                              TextFormField(
                                controller: _customCommPctCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                onChanged: (_) => setState(() {}),
                                decoration: premiumInputDecoration(
                                  context,
                                  label: l10n.tourCommissionRateLabel,
                                  hint: '0 - 50%',
                                  prefixIcon: Icons.percent_rounded,
                                  accent: AppDesign.emerald,
                                ),
                              ),
                            if (parsedTotal > 0) ...[
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  AppDesign.statusBadge(
                                    label:
                                        'Advance: ₹${parsedAdvance.toStringAsFixed(0)}',
                                    color: AppDesign.emerald,
                                    backgroundColor:
                                        AppDesign.emerald.withValues(alpha: 0.14),
                                  ),
                                  AppDesign.statusBadge(
                                    label:
                                        'Balance Due: ₹${balanceDue.toStringAsFixed(0)}',
                                    color: balanceDue > 0
                                        ? AppDesign.coral
                                        : AppDesign.emerald,
                                    backgroundColor: (balanceDue > 0
                                            ? AppDesign.coral
                                            : AppDesign.emerald)
                                        .withValues(alpha: 0.14),
                                  ),
                                  AppDesign.statusBadge(
                                    label:
                                        '${l10n.tourCommShort} (${commPct.toStringAsFixed(commPct == commPct.roundToDouble() ? 0 : 1)}%): ₹${commAmt.toStringAsFixed(0)}',
                                    color: Colors.amber.shade700,
                                    backgroundColor:
                                        Colors.amber.withValues(alpha: 0.16),
                                  ),
                                  AppDesign.statusBadge(
                                    label:
                                        l10n.mainOfficePayablePill(agencyShare),
                                    color: adaptiveAccent,
                                    backgroundColor:
                                        adaptiveAccent.withValues(alpha: 0.14),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: AppDesign.primaryButton(
                                label: l10n.tourConfirmBookingBtn,
                                color: overlappingCharter != null
                                    ? AppDesign.coral
                                    : widget.primaryColor,
                                icon: Icons.lock_clock_rounded,
                                loading: _submitting,
                                onPressed:
                                    (overlappingCharter != null || _submitting)
                                        ? null
                                        : _submitCharter,
                              ),
                            ),
                          ],
                        );

                        if (twoColumn) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: Column(
                                  children: [
                                    scheduleSection,
                                    const SizedBox(height: 16),
                                    routeSection,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 5,
                                child: billingSection,
                              ),
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            scheduleSection,
                            const SizedBox(height: 16),
                            routeSection,
                            const SizedBox(height: 16),
                            billingSection,
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Booked Full-Bus Tours List
          Container(
            width: double.infinity,
            decoration: AppDesign.cardDecorationOf(
              context,
              radius: 24,
              shadowColor: widget.primaryColor,
            ),
            padding: EdgeInsets.all(isMobile ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.event_available_rounded,
                        color: adaptiveAccent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${l10n.tourListTitle} (${filteredEntries.length})',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          color: AppDesign.inkOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final opt in [
                      ('all', l10n.tourFilterAll),
                      ('confirmed', l10n.tourFilterActive),
                      ('cancelled', l10n.tourFilterCancelled),
                    ])
                      ChoiceChip(
                        selected: _statusFilter == opt.$1,
                        label: Text(opt.$2, style: const TextStyle(fontSize: 12)),
                        onSelected: (_) =>
                            setState(() => _statusFilter = opt.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: premiumInputDecoration(
                    context,
                    label: l10n.tourSearchHint,
                    prefixIcon: Icons.search_rounded,
                    accent: adaptiveAccent,
                  ).copyWith(
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 14),
                if (filteredEntries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        l10n.tourNoToursEmpty,
                        style: TextStyle(
                          color: AppDesign.inkMutedOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredEntries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final entry = filteredEntries[i];
                      final c = entry.charter;
                      final b = entry.bus;
                      final days = c.endDate.difference(c.startDate).inDays + 1;
                      final statusColor =
                          c.isActive ? AppDesign.emerald : AppDesign.coral;
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceSubtleOf(ctx),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: c.isActive
                                ? adaptiveAccent.withValues(alpha: 0.28)
                                : AppDesign.coral.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${b.busNumber} • ${c.routeDisplayLabel}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                          color: AppDesign.inkOf(ctx),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${_fmtDate(c.startDate)} → ${_fmtDate(c.endDate)} (${l10n.tourDaysCount(days)}) • ${c.customerName} (${c.customerPhone})',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppDesign.inkMutedOf(ctx),
                                        ),
                                      ),
                                      if (c.selectedRoadSummary.isNotEmpty ||
                                          c.distanceKm > 0 ||
                                          c.departureTime.isNotEmpty ||
                                          c.isRoundTrip) ...[
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            if (c.departureTime.isNotEmpty)
                                              AppDesign.statusBadge(
                                                label: l10n.tourPickupTimeBadge(
                                                    c.departureTime),
                                                color: AppDesign.amber,
                                                backgroundColor: AppDesign.amber
                                                    .withValues(alpha: 0.14),
                                              ),
                                            if (c.isRoundTrip)
                                              AppDesign.statusBadge(
                                                label: l10n.tourRoundTripBadge,
                                                color: AppDesign.emerald,
                                                backgroundColor: AppDesign
                                                    .emerald
                                                    .withValues(alpha: 0.16),
                                              ),
                                            if (c.distanceKm > 0)
                                              AppDesign.statusBadge(
                                                label: c.durationMinutes > 0
                                                    ? '${c.distanceKm.toStringAsFixed(0)} km • ${RouteDiscoveryService.formatDuration(c.durationMinutes)}'
                                                    : '${c.distanceKm.toStringAsFixed(0)} km',
                                                color: adaptiveAccent,
                                                backgroundColor: adaptiveAccent
                                                    .withValues(alpha: 0.12),
                                              ),
                                            if (c.selectedRoadSummary.isNotEmpty)
                                              AppDesign.statusBadge(
                                                label: c.selectedRoadSummary,
                                                color: AppDesign.inkMutedOf(ctx),
                                                backgroundColor:
                                                    AppDesign.surfaceOf(ctx),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                AppDesign.statusBadge(
                                  label: c.isActive
                                      ? l10n.tourFilterActive
                                      : l10n.tourFilterCancelled,
                                  color: statusColor,
                                  backgroundColor:
                                      statusColor.withValues(alpha: 0.14),
                                ),
                              ],
                            ),
                            if (c.notes.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                c.notes,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppDesign.inkMutedOf(ctx),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                AppDesign.statusBadge(
                                  label:
                                      'Total: ₹${c.totalAmount.toStringAsFixed(0)}',
                                  color: adaptiveAccent,
                                  backgroundColor:
                                      adaptiveAccent.withValues(alpha: 0.12),
                                ),
                                AppDesign.statusBadge(
                                  label:
                                      'Paid: ₹${c.advancePaid.toStringAsFixed(0)}',
                                  color: AppDesign.emerald,
                                  backgroundColor:
                                      AppDesign.emerald.withValues(alpha: 0.14),
                                ),
                                AppDesign.statusBadge(
                                  label:
                                      'Due: ₹${c.balanceDue.toStringAsFixed(0)}',
                                  color: c.balanceDue > 0
                                      ? AppDesign.coral
                                      : AppDesign.emerald,
                                  backgroundColor: (c.balanceDue > 0
                                          ? AppDesign.coral
                                          : AppDesign.emerald)
                                      .withValues(alpha: 0.14),
                                ),
                                if (c.commissionAmount > 0 ||
                                    c.commissionPercent > 0)
                                  AppDesign.statusBadge(
                                    label:
                                        '${l10n.tourCommShort} (${c.commissionPercent.toStringAsFixed(c.commissionPercent == c.commissionPercent.roundToDouble() ? 0 : 1)}%): ₹${c.commissionAmount.toStringAsFixed(0)}',
                                    color: Colors.amber.shade700,
                                    backgroundColor:
                                        Colors.amber.withValues(alpha: 0.16),
                                  ),
                                AppDesign.statusBadge(
                                  label: c.branchName.isNotEmpty
                                      ? c.branchName
                                      : l10n.mainOfficeLabel,
                                  color: AppDesign.inkMutedOf(ctx),
                                  backgroundColor: AppDesign.surfaceOf(ctx),
                                ),
                              ],
                            ),
                            if (c.isActive &&
                                (c.balanceDue > 0 || !widget.isBranchMode)) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (c.balanceDue > 0)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppDesign.emerald,
                                        side: const BorderSide(
                                            color: AppDesign.emerald),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () =>
                                          _showCollectBalanceDialog(b, c),
                                      icon: const Icon(
                                        Icons.payments_outlined,
                                        size: 16,
                                      ),
                                      label: Text(l10n.tourBalanceCollectBtn),
                                    ),
                                  if (!widget.isBranchMode) ...[
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: adaptiveAccent,
                                        side: BorderSide(color: adaptiveAccent),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () =>
                                          _showEditCharterDialog(b, c),
                                      icon: const Icon(
                                        Icons.edit_road_rounded,
                                        size: 16,
                                      ),
                                      label: Text(l10n.tourEditCharterBtn),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppDesign.coral,
                                        side: const BorderSide(
                                            color: AppDesign.coral),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () =>
                                          _confirmCancelCharter(b, c),
                                      icon: const Icon(
                                        Icons.cancel_outlined,
                                        size: 16,
                                      ),
                                      label: Text(l10n.tourCancelCharterBtn),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive Start City -> Optional Via -> Destination route & road selector
/// using [RouteDiscoveryService] (0 Firebase quota, NO intermediate village stops).
class _TourRouteSelectorSection extends StatefulWidget {
  final RouteDiscoveryService discovery;
  final TextEditingController originController;
  final TextEditingController destinationController;
  final List<String> initialViaNames;
  final String initialRoadSummary;
  final double initialDistanceKm;
  final int initialDurationMinutes;
  final bool initialIsRoundTrip;
  final Color accent;
  final void Function({
    required List<String> viaNames,
    required String roadSummary,
    required double distanceKm,
    required int durationMinutes,
    required bool isRoundTrip,
  }) onRouteChanged;
  final ValueChanged<double>? onApplyEstimatedFare;

  const _TourRouteSelectorSection({
    super.key,
    required this.discovery,
    required this.originController,
    required this.destinationController,
    this.initialViaNames = const [],
    this.initialRoadSummary = '',
    this.initialDistanceKm = 0.0,
    this.initialDurationMinutes = 0,
    this.initialIsRoundTrip = false,
    required this.accent,
    required this.onRouteChanged,
    this.onApplyEstimatedFare,
  });

  @override
  State<_TourRouteSelectorSection> createState() =>
      _TourRouteSelectorSectionState();
}

class _TourRouteSelectorSectionState extends State<_TourRouteSelectorSection> {
  final _viaCtrl = TextEditingController();
  final _perKmCtrl = TextEditingController();

  RoutePlace? _originPlace;
  RoutePlace? _destPlace;
  final List<RoutePlace> _viaPlaces = [];
  late List<String> _viaNames;

  List<RoutePlace> _originSuggestions = [];
  List<RoutePlace> _destSuggestions = [];
  List<RoutePlace> _viaSuggestions = [];

  List<DiscoveredRoute> _roadOptions = [];
  int _selectedRoadIdx = 0;
  bool _loadingRoads = false;
  String? _roadError;
  Timer? _debounce;

  late String _roadSummary;
  late double _oneWayDistanceKm;
  late int _oneWayDurationMinutes;
  late bool _isRoundTrip;

  double get _effectiveDistanceKm =>
      _isRoundTrip ? _oneWayDistanceKm * 2 : _oneWayDistanceKm;

  int get _effectiveDurationMinutes =>
      _isRoundTrip ? _oneWayDurationMinutes * 2 : _oneWayDurationMinutes;

  @override
  void initState() {
    super.initState();
    _viaNames = List<String>.from(widget.initialViaNames);
    _roadSummary = widget.initialRoadSummary;
    _isRoundTrip = widget.initialIsRoundTrip;
    _oneWayDistanceKm =
        _isRoundTrip ? widget.initialDistanceKm / 2.0 : widget.initialDistanceKm;
    _oneWayDurationMinutes =
        _isRoundTrip ? (widget.initialDurationMinutes ~/ 2) : widget.initialDurationMinutes;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _viaCtrl.dispose();
    _perKmCtrl.dispose();
    super.dispose();
  }

  void _emitCurrent() {
    widget.onRouteChanged(
      viaNames: List<String>.from(_viaNames),
      roadSummary: _roadSummary,
      distanceKm: _effectiveDistanceKm,
      durationMinutes: _effectiveDurationMinutes,
      isRoundTrip: _isRoundTrip,
    );
  }

  void _onSearchChanged(String raw, String field) {
    _debounce?.cancel();
    final q = raw.trim();
    if (field == 'origin') _originPlace = null;
    if (field == 'dest') _destPlace = null;
    if (q.length < 2) {
      setState(() {
        if (field == 'origin') _originSuggestions = [];
        if (field == 'dest') _destSuggestions = [];
        if (field == 'via') _viaSuggestions = [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final hits = await widget.discovery.searchPlaces(q);
        if (!mounted) return;
        setState(() {
          if (field == 'origin') _originSuggestions = hits.take(5).toList();
          if (field == 'dest') _destSuggestions = hits.take(5).toList();
          if (field == 'via') _viaSuggestions = hits.take(5).toList();
        });
      } catch (_) {}
    });
  }

  Future<void> _findPossibleRoads() async {
    final l10n = context.l10n;
    final oText = widget.originController.text.trim();
    final dText = widget.destinationController.text.trim();
    if (oText.isEmpty || dText.isEmpty) return;

    setState(() {
      _loadingRoads = true;
      _roadError = null;
      _originSuggestions = [];
      _destSuggestions = [];
      _viaSuggestions = [];
    });

    try {
      final originPlace = _originPlace ??
          (await widget.discovery.searchPlaces(oText)).firstOrNull;
      final destPlace = _destPlace ??
          (await widget.discovery.searchPlaces(dText)).firstOrNull;
      if (originPlace == null || destPlace == null) {
        if (!mounted) return;
        setState(() {
          _loadingRoads = false;
          _roadError = l10n.tourRoadFindFailed;
        });
        return;
      }
      _originPlace = originPlace;
      _destPlace = destPlace;

      // Resolve coordinates for any manually-typed Via names too
      final resolvedVias = <RoutePlace>[];
      for (final name in _viaNames) {
        final cached = _viaPlaces
            .where((p) => p.name.toLowerCase() == name.toLowerCase())
            .firstOrNull;
        if (cached != null) {
          resolvedVias.add(cached);
        } else {
          final hit = (await widget.discovery.searchPlaces(name)).firstOrNull;
          if (hit != null) {
            _viaPlaces.add(hit);
            resolvedVias.add(hit);
          }
        }
      }

      final options = await widget.discovery.discoverRouteOptions(
        origin: originPlace,
        destination: destPlace,
        viaStops: resolvedVias,
      );
      if (!mounted) return;
      if (options.isEmpty) {
        setState(() {
          _loadingRoads = false;
          _roadOptions = [];
          _roadError = l10n.tourRoadFindFailed;
        });
        return;
      }

      setState(() {
        _roadOptions = options;
        _selectedRoadIdx = 0;
        _roadSummary = options.first.corridorSummary;
        _oneWayDistanceKm = options.first.totalDistanceKm;
        _oneWayDurationMinutes = options.first.estimatedDurationMinutes;
        _loadingRoads = false;
      });
      _emitCurrent();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingRoads = false;
        _roadError = l10n.tourRoadFindFailed;
      });
    }
  }

  void _addViaPlace(RoutePlace? place, String rawName) {
    final name = (place?.name ?? rawName).trim();
    if (name.isEmpty) return;
    if (_viaNames.any((v) => v.toLowerCase() == name.toLowerCase())) return;
    setState(() {
      _viaNames.add(name);
      if (place != null) _viaPlaces.add(place);
      _viaCtrl.clear();
      _viaSuggestions = [];
    });
    _emitCurrent();
    if (widget.originController.text.trim().isNotEmpty &&
        widget.destinationController.text.trim().isNotEmpty) {
      _findPossibleRoads();
    }
  }

  Widget _buildSuggestionList(
    List<RoutePlace> items,
    void Function(RoutePlace) onPick,
  ) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Material(
        color: AppDesign.surfaceOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: widget.accent.withValues(alpha: 0.45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: items
              .map(
                (p) => ListTile(
                  dense: true,
                  leading: Icon(Icons.location_on_outlined,
                      size: 17, color: widget.accent),
                  title: Text(
                    p.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  subtitle: p.subtitle.isNotEmpty
                      ? Text(
                          p.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        )
                      : null,
                  onTap: () => onPick(p),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final perKmRate = double.tryParse(_perKmCtrl.text.trim()) ?? 0.0;
    final effKm = _effectiveDistanceKm;
    final effMins = _effectiveDurationMinutes;
    final estTotalFare =
        (effKm > 0 && perKmRate > 0) ? (effKm * perKmRate).roundToDouble() : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                selected: !_isRoundTrip,
                avatar: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: !_isRoundTrip ? widget.accent : AppDesign.inkMutedOf(context),
                ),
                label: Text(l10n.tourOneWayChip,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onSelected: (_) {
                  if (!_isRoundTrip) return;
                  setState(() => _isRoundTrip = false);
                  _emitCurrent();
                },
              ),
              ChoiceChip(
                selected: _isRoundTrip,
                avatar: Icon(
                  Icons.repeat_rounded,
                  size: 16,
                  color: _isRoundTrip ? AppDesign.emerald : AppDesign.inkMutedOf(context),
                ),
                label: Text(l10n.tourRoundTripChip,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onSelected: (_) {
                  if (_isRoundTrip) return;
                  setState(() => _isRoundTrip = true);
                  _emitCurrent();
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (ctx, c) {
              final wide = c.maxWidth >= 520;
              final originField = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: widget.originController,
                    onChanged: (v) => _onSearchChanged(v, 'origin'),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.tourOriginLabel,
                      hint: 'e.g. Surat or Dhari Amreli',
                      prefixIcon: Icons.trip_origin_rounded,
                      accent: widget.accent,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l10n.requiredFieldsError
                        : null,
                  ),
                  _buildSuggestionList(_originSuggestions, (place) {
                    widget.originController.text = place.name;
                    setState(() {
                      _originPlace = place;
                      _originSuggestions = [];
                    });
                    if (widget.destinationController.text.trim().isNotEmpty) {
                      _findPossibleRoads();
                    }
                  }),
                ],
              );
              final destField = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: widget.destinationController,
                    onChanged: (v) => _onSearchChanged(v, 'dest'),
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.tourEndPlaceLabel,
                      hint: 'e.g. Somnath or Mahuva Bhavnagar',
                      prefixIcon: Icons.flag_rounded,
                      accent: widget.accent,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l10n.requiredFieldsError
                        : null,
                  ),
                  _buildSuggestionList(_destSuggestions, (place) {
                    widget.destinationController.text = place.name;
                    setState(() {
                      _destPlace = place;
                      _destSuggestions = [];
                    });
                    if (widget.originController.text.trim().isNotEmpty) {
                      _findPossibleRoads();
                    }
                  }),
                ],
              );

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: originField),
                    const SizedBox(width: 10),
                    Expanded(child: destField),
                  ],
                );
              }
              return Column(
                children: [
                  originField,
                  const SizedBox(height: 10),
                  destField,
                ],
              );
            },
          ),
          const SizedBox(height: 10),

          // Optional Via City Input + Chips (NO intermediate villages)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _viaCtrl,
                      onChanged: (v) => _onSearchChanged(v, 'via'),
                      onSubmitted: (v) => _addViaPlace(null, v),
                      decoration: premiumInputDecoration(
                        context,
                        label: l10n.tourOptionalViaLabel,
                        prefixIcon: Icons.alt_route_rounded,
                        accent: AppDesign.amber,
                      ),
                    ),
                    _buildSuggestionList(
                      _viaSuggestions,
                      (place) => _addViaPlace(place, place.name),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppDesign.amber,
                    foregroundColor: Colors.black87,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _addViaPlace(null, _viaCtrl.text),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(l10n.addBtn,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_viaNames.isEmpty)
            Text(
              l10n.tourNoViaHint,
              style: TextStyle(
                fontSize: 11.5,
                color: AppDesign.inkMutedOf(context),
                fontStyle: FontStyle.italic,
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _viaNames
                  .map(
                    (via) => InputChip(
                      label: Text('Via: $via',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 12)),
                      onDeleted: () {
                        setState(() {
                          _viaNames.remove(via);
                          _viaPlaces.removeWhere(
                              (p) => p.name.toLowerCase() == via.toLowerCase());
                        });
                        _emitCurrent();
                        if (widget.originController.text.trim().isNotEmpty &&
                            widget.destinationController.text
                                .trim()
                                .isNotEmpty) {
                          _findPossibleRoads();
                        }
                      },
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.accent,
                    side: BorderSide(color: widget.accent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _loadingRoads ? null : _findPossibleRoads,
                  icon: _loadingRoads
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: widget.accent),
                        )
                      : const Icon(Icons.directions_rounded, size: 18),
                  label: Text(
                    _loadingRoads ? l10n.tourFindingRoads : l10n.tourFindRoadsBtn,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),

          if (_roadError != null) ...[
            const SizedBox(height: 8),
            Text(
              _roadError!,
              style: TextStyle(
                fontSize: 12,
                color: AppDesign.amber,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          // Possible Roads List with Kilometers (NO village list)
          if (_roadOptions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              l10n.tourPossibleRoadsTitle,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppDesign.inkOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (var idx = 0; idx < _roadOptions.length; idx++) ...[
              Builder(builder: (_) {
                final opt = _roadOptions[idx];
                final selected = _selectedRoadIdx == idx;
                final displayKm = _isRoundTrip
                    ? opt.totalDistanceKm * 2
                    : opt.totalDistanceKm;
                final displayMins = _isRoundTrip
                    ? opt.estimatedDurationMinutes * 2
                    : opt.estimatedDurationMinutes;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() {
                      _selectedRoadIdx = idx;
                      _roadSummary = opt.corridorSummary;
                      _oneWayDistanceKm = opt.totalDistanceKm;
                      _oneWayDurationMinutes = opt.estimatedDurationMinutes;
                    });
                    _emitCurrent();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: selected
                          ? widget.accent.withValues(alpha: 0.14)
                          : AppDesign.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? widget.accent
                            : AppDesign.borderOf(context),
                        width: selected ? 1.6 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: selected
                              ? widget.accent
                              : AppDesign.inkMutedOf(context),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Route ${idx + 1}: ${opt.corridorSummary}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: AppDesign.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  AppDesign.statusBadge(
                                    label: _isRoundTrip
                                        ? '${displayKm.toStringAsFixed(0)} km (${opt.totalDistanceKm.toStringAsFixed(0)}×2)'
                                        : '${displayKm.toStringAsFixed(0)} km',
                                    color: AppDesign.emerald,
                                    backgroundColor:
                                        AppDesign.emerald.withValues(alpha: 0.16),
                                  ),
                                  AppDesign.statusBadge(
                                    label: RouteDiscoveryService.formatDuration(
                                        displayMins),
                                    color: widget.accent,
                                    backgroundColor:
                                        widget.accent.withValues(alpha: 0.14),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
            if (effKm > 0 && widget.onApplyEstimatedFare != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _perKmCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: premiumInputDecoration(
                        context,
                        label: l10n.tourPerKmCalcHint,
                        hint: 'e.g. 55',
                        prefixIcon: Icons.calculate_outlined,
                        accent: AppDesign.emerald,
                      ),
                    ),
                  ),
                  if (estTotalFare > 0) ...[
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppDesign.emerald,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () =>
                          widget.onApplyEstimatedFare!(estTotalFare),
                      child: Text(
                        'Apply ₹${estTotalFare.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ] else if (effKm > 0 || _roadSummary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (effKm > 0)
                  AppDesign.statusBadge(
                    label: effMins > 0
                        ? '${effKm.toStringAsFixed(0)} km • ${RouteDiscoveryService.formatDuration(effMins)}'
                        : '${effKm.toStringAsFixed(0)} km',
                    color: AppDesign.emerald,
                    backgroundColor: AppDesign.emerald.withValues(alpha: 0.14),
                  ),
                if (_roadSummary.isNotEmpty)
                  AppDesign.statusBadge(
                    label: _roadSummary,
                    color: widget.accent,
                    backgroundColor: widget.accent.withValues(alpha: 0.14),
                  ),
              ],
            ),
          ],
        ],
      );
  }
}

class _DatePickerTile extends StatelessWidget {
  final String label;
  final String dateText;
  final Color accent;
  final String? badge;
  final IconData icon;
  final VoidCallback onTap;

  const _DatePickerTile({
    required this.label,
    required this.dateText,
    required this.accent,
    required this.onTap,
    this.badge,
    this.icon = Icons.event_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppDesign.surfaceOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppDesign.borderOf(context)),
        ),
        child: Row(
          children: [
            AppDesign.iconBadge(
              icon: icon,
              color: accent,
              size: 36,
              iconSize: 18,
              radius: 10,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppDesign.inkMutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateText,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppDesign.inkOf(context),
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null) ...[
              AppDesign.statusBadge(
                label: badge!,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 6),
            ],
            Icon(Icons.edit_calendar_outlined, size: 17, color: accent),
          ],
        ),
      ),
    );
  }
}
