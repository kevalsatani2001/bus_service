import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';

/// Full Bus Tour / Charter booking studio + fleet charter ledger.
/// Stores bookings inside `Bus.charterBookings` so date-locks cost 0 extra Firestore reads.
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
  });

  @override
  State<TourCharterTab> createState() => _TourCharterTabState();
}

class _TourCharterTabState extends State<TourCharterTab> {
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _destinationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _totalAmountCtrl = TextEditingController();
  final _advancePaidCtrl = TextEditingController(text: '0');
  final _customCommPctCtrl = TextEditingController(text: '0');
  final _searchCtrl = TextEditingController();

  String? _selectedBusId;
  DateTime _startDate = BusCharterBooking.dateOnly(DateTime.now().add(const Duration(days: 1)));
  DateTime _endDate = BusCharterBooking.dateOnly(DateTime.now().add(const Duration(days: 1)));
  bool _confirmedWithAgency = false;
  bool _submitting = false;
  String _statusFilter = 'all'; // 'all' | 'confirmed' | 'cancelled'
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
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
        destination: _destinationCtrl.text.trim(),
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
      _destinationCtrl.clear();
      _notesCtrl.clear();
      _totalAmountCtrl.clear();
      _advancePaidCtrl.text = '0';
      setState(() {
        _submitting = false;
        _confirmedWithAgency = false;
      });
      _showSnack(l10n.tourBookingSuccessSnack);
      widget.onChartersChanged();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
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
                '${bus.busNumber} • ${charter.destination}',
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
        content: Text(l10n.tourCancelConfirmBody(bus.busNumber, charter.destination)),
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
          entry.charter.destination.toLowerCase().contains(q) ||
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

                // Mandatory Pre-Booking Agency Call Notice (Highlighted for Branch Office)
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
                    child: PremiumFormSection(
                      title: l10n.tourFormSectionTitle,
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
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: selectedBus.activeCharters
                                .take(4)
                                .map(
                                  (c) => AppDesign.statusBadge(
                                    label:
                                        '${_fmtDate(c.startDate)}→${_fmtDate(c.endDate)}: ${c.destination}',
                                    color: AppDesign.amber,
                                    backgroundColor:
                                        AppDesign.amber.withValues(alpha: 0.14),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final wide = c.maxWidth >= 520;
                            final startTile = _DatePickerTile(
                              label: l10n.tourStartDateLabel,
                              dateText: _fmtDate(_startDate),
                              accent: adaptiveAccent,
                              onTap: () => _pickDate(isStart: true),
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
                                  const SizedBox(width: 12),
                                  Expanded(child: endTile),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                startTile,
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
                                      overlappingCharter.destination,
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
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final wide = c.maxWidth >= 540;
                            final nameField = TextFormField(
                              controller: _customerNameCtrl,
                              decoration: premiumInputDecoration(
                                ctx,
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
                                ctx,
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
                                const SizedBox(height: 10),
                                phoneField,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final wide = c.maxWidth >= 540;
                            final destField = TextFormField(
                              controller: _destinationCtrl,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourDestinationLabel,
                                hint: 'e.g. Surat → Dwarka → Somnath',
                                prefixIcon: Icons.map_outlined,
                                accent: adaptiveAccent,
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? l10n.requiredFieldsError
                                  : null,
                            );
                            final notesField = TextFormField(
                              controller: _notesCtrl,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourNotesOptLabel,
                                prefixIcon: Icons.notes_rounded,
                                accent: adaptiveAccent,
                              ),
                            );
                            if (wide) {
                              return Row(
                                children: [
                                  Expanded(child: destField),
                                  const SizedBox(width: 12),
                                  Expanded(child: notesField),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                destField,
                                const SizedBox(height: 10),
                                notesField,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final wide = c.maxWidth >= 600;
                            final totalField = TextFormField(
                              controller: _totalAmountCtrl,
                              keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true),
                              onChanged: (_) => setState(() {}),
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourTotalFareLabel,
                                prefixIcon: Icons.currency_rupee_rounded,
                                accent: adaptiveAccent,
                              ),
                              validator: (v) {
                                final amt = double.tryParse(v?.trim() ?? '') ?? 0;
                                if (amt <= 0) return l10n.tourInvalidFareErr;
                                return null;
                              },
                            );
                            final advField = TextFormField(
                              controller: _advancePaidCtrl,
                              keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true),
                              onChanged: (_) => setState(() {}),
                              decoration: premiumInputDecoration(
                                ctx,
                                label: l10n.tourAdvancePaidLabel,
                                prefixIcon: Icons.account_balance_wallet_outlined,
                                accent: AppDesign.emerald,
                              ),
                              validator: (v) {
                                final adv = double.tryParse(v?.trim() ?? '') ?? 0;
                                if (adv < 0) return l10n.depositNegativeErr;
                                final tot =
                                    double.tryParse(_totalAmountCtrl.text.trim()) ??
                                        0;
                                if (tot > 0 && adv > tot + 0.001) {
                                  return l10n.depositExceedsFareErr(tot);
                                }
                                return null;
                              },
                            );
                            final commField = widget.isBranchMode
                                ? InputDecorator(
                                    decoration: premiumInputDecoration(
                                      ctx,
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
                                : TextFormField(
                                    controller: _customCommPctCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    onChanged: (_) => setState(() {}),
                                    decoration: premiumInputDecoration(
                                      ctx,
                                      label: l10n.tourCommissionRateLabel,
                                      hint: '0 - 50%',
                                      prefixIcon: Icons.percent_rounded,
                                      accent: AppDesign.emerald,
                                    ),
                                  );

                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: totalField),
                                  const SizedBox(width: 10),
                                  Expanded(child: advField),
                                  const SizedBox(width: 10),
                                  Expanded(child: commField),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                totalField,
                                const SizedBox(height: 10),
                                advField,
                                const SizedBox(height: 10),
                                commField,
                              ],
                            );
                          },
                        ),
                        if (parsedTotal > 0) ...[
                          const SizedBox(height: 12),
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
                                label: l10n.mainOfficePayablePill(agencyShare),
                                color: adaptiveAccent,
                                backgroundColor:
                                    adaptiveAccent.withValues(alpha: 0.14),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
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
                                        '${b.busNumber} • ${c.destination}',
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
                                  if (!widget.isBranchMode)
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

class _DatePickerTile extends StatelessWidget {
  final String label;
  final String dateText;
  final Color accent;
  final String? badge;
  final VoidCallback onTap;

  const _DatePickerTile({
    required this.label,
    required this.dateText,
    required this.accent,
    required this.onTap,
    this.badge,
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
              icon: Icons.event_rounded,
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
