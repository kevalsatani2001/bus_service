import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/core/theme/app_design.dart';

enum _OverviewRange { today, week, all }

enum _TrendChartMode { area, bar }

/// Executive Analytics & Revenue Overview for Travel Agency Owners.
/// Presents real-time Income estimates, Seat Occupancy, Route-share PieChart,
/// Boarding Check-in Donut, Daily Income/Seats Line/Bar trend, and Pickup
/// Hotspots across Light & Dark mode and narrow (360px+) phones.
class AgencyOverviewTab extends StatefulWidget {
  final String tenantId;
  final String agencyName;
  final Color primaryColor;
  final List<Bus> buses;
  final List<Trip> trips;
  final List<BusRoute> routes;
  final List<UserStaff> staff;
  final List<Ticket> recentTickets;
  final ValueChanged<int> onNavigateTab;
  final VoidCallback? onTicketPaidUpdated;

  const AgencyOverviewTab({
    super.key,
    this.tenantId = '',
    required this.agencyName,
    required this.primaryColor,
    required this.buses,
    required this.trips,
    required this.routes,
    required this.staff,
    required this.recentTickets,
    required this.onNavigateTab,
    this.onTicketPaidUpdated,
  });

  @override
  State<AgencyOverviewTab> createState() => _AgencyOverviewTabState();
}

class _AgencyOverviewTabState extends State<AgencyOverviewTab> {
  static const _farePrefKey = 'agency_avg_seat_fare';
  _OverviewRange _range = _OverviewRange.week;
  _TrendChartMode _chartMode = _TrendChartMode.area;
  int _farePerSeat = 350;
  int _touchedRouteSlice = -1;
  int _touchedBoardSlice = -1;

  @override
  void initState() {
    super.initState();
    _loadSavedFare();
  }

  Future<void> _loadSavedFare() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_farePrefKey);
      if (saved != null && saved > 0 && mounted) {
        setState(() => _farePerSeat = saved);
      }
    } catch (_) {}
  }

  Future<void> _setFarePerSeat(int fare) async {
    if (fare <= 0) return;
    setState(() => _farePerSeat = fare);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_farePrefKey, fare);
    } catch (_) {}
  }

  int _seatsInTicket(Ticket t) {
    final parts = t.seatNumber
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? 1 : parts.length;
  }

  List<Ticket> get _filteredTickets {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekStart = todayStart.subtract(const Duration(days: 6));

    return widget.recentTickets.where((t) {
      if (t.isCancelled) return false;
      final dt = DateTime(t.bookedAt.year, t.bookedAt.month, t.bookedAt.day);
      switch (_range) {
        case _OverviewRange.today:
          return dt == todayStart;
        case _OverviewRange.week:
          return !dt.isBefore(weekStart);
        case _OverviewRange.all:
          return true;
      }
    }).toList();
  }

  int _incomeForTicket(Ticket t) =>
      t.fareAmount > 0 ? t.fareAmount.round() : _seatsInTicket(t) * _farePerSeat;

  String _formatInr(int amount) {
    final s = amount.toString();
    if (s.length <= 3) return '₹$s';
    final last3 = s.substring(s.length - 3);
    final rest = s.substring(0, s.length - 3);
    final buf = StringBuffer();
    for (var i = 0; i < rest.length; i++) {
      buf.write(rest[i]);
      final remaining = rest.length - 1 - i;
      if (remaining > 0 && remaining % 2 == 0) {
        buf.write(',');
      }
    }
    return '₹$buf,$last3';
  }

  String _formatCompactInr(int amount) {
    if (amount >= 100000) {
      return '₹${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return '₹${(amount / 1000).toStringAsFixed(1)}K';
    }
    return '₹$amount';
  }

  String _routeNameForTrip(String tripId, AppL10n l10n) {
    final trip = widget.trips.where((tr) => tr.id == tripId).firstOrNull;
    if (trip == null) return l10n.directExpress;
    final route = widget.routes.where((r) => r.id == trip.routeId).firstOrNull;
    if (route != null && route.name.trim().isNotEmpty) return route.name.trim();
    if (route != null) return '${route.origin} → ${route.destination}';
    return trip.routeId;
  }

  void _openFarePickerDialog() {
    final l10n = context.l10n;
    const presets = [250, 350, 500, 700, 900, 1200];
    final customCtrl = TextEditingController(text: '$_farePerSeat');

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.avgSeatFareTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.selectAvgTicketPriceDesc,
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: presets
                  .map(
                    (p) => ChoiceChip(
                      label: Text('₹$p'),
                      selected: _farePerSeat == p,
                      onSelected: (_) {
                        _setFarePerSeat(p);
                        Navigator.pop(ctx);
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: customCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.customFareLabel,
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
              ),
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
              backgroundColor: widget.primaryColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final v = int.tryParse(customCtrl.text.trim());
              if (v != null && v > 0) {
                _setFarePerSeat(v);
              }
              Navigator.pop(ctx);
            },
            child: Text(l10n.applyBtn),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTickets;
    final totalSeatsSold = filtered.fold<int>(0, (sum, t) => sum + _seatsInTicket(t));
    final totalIncome = filtered.fold<int>(0, (sum, t) => sum + _incomeForTicket(t));
    final boardedSeats = filtered
        .where((t) => t.isScanned)
        .fold<int>(0, (sum, t) => sum + _seatsInTicket(t));
    final boardingPct =
        totalSeatsSold > 0 ? ((boardedSeats / totalSeatsSold) * 100).round() : 0;

    final liveTrips =
        widget.trips.where((t) => t.status == TripStatus.live).length;
    final scheduledTrips =
        widget.trips.where((t) => t.status == TripStatus.scheduled).length;

    // Total seat capacity across active (live + scheduled) trips
    final busMap = {for (final b in widget.buses) b.id: b};
    var activeCapacity = 0;
    for (final tr in widget.trips) {
      if (tr.status == TripStatus.completed) continue;
      activeCapacity += busMap[tr.busId]?.totalSeats ?? 36;
    }
    if (activeCapacity == 0) {
      activeCapacity = widget.buses.fold<int>(0, (s, b) => s + b.totalSeats);
    }
    final occupancyPct = activeCapacity > 0
        ? ((totalSeatsSold / activeCapacity) * 100).clamp(0, 100).round()
        : 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isNarrow = w < 560;
        final isWide = w >= 860;

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Obsidian Command Hero Banner
              FadeSlideEntrance(
                offsetY: 12,
                child: _buildHeroBanner(
                  context,
                  isNarrow: isNarrow,
                  totalIncome: totalIncome,
                  totalSeatsSold: totalSeatsSold,
                  occupancyPct: occupancyPct,
                ),
              ),
              const SizedBox(height: 16),

              // 2. Period Filter + Fare Config Toolbar
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 50),
                offsetY: 10,
                child: _buildToolbar(context),
              ),
              const SizedBox(height: 14),

              // 3. 2x2 / 4-Column Compact Bento KPI Grid
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 90),
                offsetY: 14,
                child: _buildBentoKpiGrid(
                  context,
                  maxWidth: w,
                  totalIncome: totalIncome,
                  totalSeatsSold: totalSeatsSold,
                  ticketCount: filtered.length,
                  occupancyPct: occupancyPct,
                  activeCapacity: activeCapacity,
                  liveTrips: liveTrips,
                  scheduledTrips: scheduledTrips,
                  boardingPct: boardingPct,
                ),
              ),
              const SizedBox(height: 16),

              // 4. Weekly Booking Revenue (Line / Bar Interactive Chart)
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 130),
                offsetY: 14,
                child: _buildRevenueTrendCard(context, isNarrow: isNarrow),
              ),
              const SizedBox(height: 16),

              // 5. Pie / Donut Analytics Row: Route Share + Check-In & Fleet Split
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 170),
                offsetY: 14,
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildRouteShareDonutCard(context, filtered),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildOperationsSplitCard(
                              context,
                              filtered: filtered,
                              totalSeatsSold: totalSeatsSold,
                              boardedSeats: boardedSeats,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          _buildRouteShareDonutCard(context, filtered),
                          const SizedBox(height: 16),
                          _buildOperationsSplitCard(
                            context,
                            filtered: filtered,
                            totalSeatsSold: totalSeatsSold,
                            boardedSeats: boardedSeats,
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 16),

              // 6. Top Boarding Points + Latest Bookings Feed
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 210),
                offsetY: 14,
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildPickupHotspotsCard(context, filtered),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildRecentBookingsCard(context, filtered),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          _buildPickupHotspotsCard(context, filtered),
                          const SizedBox(height: 16),
                          _buildRecentBookingsCard(context, filtered),
                        ],
                      ),
              ),
              const SizedBox(height: 16),

              // 7. Financial Split (Cash vs UPI / Agent Commission / Dues / CSV Export)
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 240),
                offsetY: 14,
                child: _buildFinancialOpsCard(context, filtered),
              ),
              if (filtered.any((t) => t.effectiveBranchLabel.isNotEmpty) ||
                  widget.staff.any((s) => s.role == UserRole.branch)) ...[
                const SizedBox(height: 16),
                FadeSlideEntrance(
                  delay: const Duration(milliseconds: 270),
                  offsetY: 14,
                  child: _buildBranchBreakdownCard(context, filtered),
                ),
              ],
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFinancialOpsCard(BuildContext context, List<Ticket> filtered) {
    final l10n = context.l10n;
    double cashPaid = 0;
    double digitalPaid = 0;
    double commissionTotal = 0;
    final dueTickets = <Ticket>[];
    for (final t in filtered) {
      if (t.paymentMode == 'upi' || t.paymentMode == 'card') {
        digitalPaid += t.paidAmount;
      } else {
        cashPaid += t.paidAmount;
      }
      commissionTotal += t.agentCommission;
      if (t.balanceDue > 0) dueTickets.add(t);
    }
    final expensesTotal =
        widget.trips.fold<double>(0.0, (s, tr) => s + tr.totalExpenses);
    final parcelTotal =
        widget.trips.fold<double>(0.0, (s, tr) => s + tr.totalParcelFreight);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDesign.cardDecorationOf(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                '${l10n.modeCash} vs ${l10n.modeUpi} • ${l10n.dueCollectionTitle}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppDesign.inkOf(context),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.table_view_outlined, size: 16),
                label: Text(l10n.exportCsvBtn, style: const TextStyle(fontSize: 12)),
                onPressed: () async {
                  await ZReportAutoSaveService.instance.exportLedgerCsv(
                    tenantId: widget.tenantId,
                    tickets: filtered,
                    trips: widget.trips,
                    filenamePrefix: 'Agency_${_range.name}_Ledger',
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppDesign.emerald,
                        content: Text(l10n.csvExportedSnack),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppDesign.statusBadge(
                label: '${l10n.modeCash}: ₹${cashPaid.toStringAsFixed(0)}',
                color: AppDesign.emerald,
              ),
              AppDesign.statusBadge(
                label: '${l10n.modeUpi}: ₹${digitalPaid.toStringAsFixed(0)}',
                color: widget.primaryColor,
              ),
              if (parcelTotal > 0)
                AppDesign.statusBadge(
                  label: '${l10n.tripParcelsBtn}: ₹${parcelTotal.toStringAsFixed(0)}',
                  color: AppDesign.amber,
                ),
              if (expensesTotal > 0)
                AppDesign.statusBadge(
                  label: '${l10n.totalExpensesLabel}: ₹${expensesTotal.toStringAsFixed(0)}',
                  color: AppDesign.coral,
                ),
              if (commissionTotal > 0)
                AppDesign.statusBadge(
                  label: '${l10n.agentCommissionLabel}: ₹${commissionTotal.toStringAsFixed(0)}',
                  color: Colors.purple,
                ),
            ],
          ),
          if (dueTickets.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              '${l10n.dueCollectionTitle} (${dueTickets.length})',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: Colors.deepOrange.shade700,
              ),
            ),
            const SizedBox(height: 8),
            for (final dt in dueTickets.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${dt.passengerName} (${dt.seatNumber}) • Due ₹${dt.balanceDue.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await FirestoreService.instance.collectTicketBalance(
                          dt,
                          additionalPaid: dt.balanceDue,
                          method: 'Cash',
                        );
                        widget.onTicketPaidUpdated?.call();
                      },
                      child: Text(l10n.modeCash, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await FirestoreService.instance.collectTicketBalance(
                          dt,
                          additionalPaid: dt.balanceDue,
                          method: 'UPI',
                        );
                        widget.onTicketPaidUpdated?.call();
                      },
                      child: Text(l10n.modeUpi, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroBanner(
    BuildContext context, {
    required bool isNarrow,
    required int totalIncome,
    required int totalSeatsSold,
    required int occupancyPct,
  }) {
    final l10n = context.l10n;
    final rangeTitle = switch (_range) {
      _OverviewRange.today => l10n.todaysIncomeUpper,
      _OverviewRange.week => l10n.sevenDayIncomeUpper,
      _OverviewRange.all => l10n.totalIncomeUpper,
    };

    return Container(
      width: double.infinity,
      decoration: AppDesign.obsidianHeroDecoration(
        accent: widget.primaryColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: isNarrow ? 185 : 360,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.42,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/route_map_preview.jpg',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Color(0xFF0A0F1E),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: -30,
              top: -30,
              child: AppDesign.ambientOrb(color: widget.primaryColor, size: 185),
            ),
          Padding(
            padding: EdgeInsets.all(isNarrow ? 18 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                    AppDesign.statusBadge(
                      label: widget.agencyName.toUpperCase(),
                      color: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      showDot: true,
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _openFarePickerDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.20),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.tune_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              l10n.avgFarePerSeatBadge(_farePerSeat),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rangeTitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: Align(
                              key: ValueKey('hero_$totalIncome'),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _formatInr(totalIncome),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: isNarrow ? 28 : 34,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.8,
                                  height: 1.08,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.heroStatsLine(
                              totalSeatsSold,
                              occupancyPct,
                              widget.routes.length,
                              widget.buses.length,
                            ),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.74),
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
                    _quickHeroAction(
                      icon: Icons.qr_code_2_rounded,
                      label: l10n.bookTicketBtn,
                      accent: widget.primaryColor,
                      onTap: () => widget.onNavigateTab(5),
                    ),
                    _quickHeroAction(
                      icon: Icons.fact_check_rounded,
                      label: l10n.tripMemoQuickBtn,
                      accent: Colors.indigo,
                      onTap: () => widget.onNavigateTab(6),
                    ),
                    _quickHeroAction(
                      icon: Icons.radar_rounded,
                      label: l10n.liveGpsBtn,
                      accent: AppDesign.emerald,
                      onTap: () => widget.onNavigateTab(1),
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
  }

  Widget _quickHeroAction({
    required IconData icon,
    required String label,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return TactilePress(
      pressedScale: 0.96,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.24),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: accent.withValues(alpha: 0.58)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final l10n = context.l10n;
    final surface = AppDesign.surfaceOf(context);
    final border = AppDesign.borderOf(context);
    final muted = AppDesign.inkMutedOf(context);
    final ink = AppDesign.inkOf(context);

    Widget pill(_OverviewRange r, String label) {
      final selected = _range == r;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _range = r),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? widget.primaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? Colors.white : muted,
            ),
          ),
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 4,
              height: 15,
              decoration: BoxDecoration(
                color: widget.primaryColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.performanceOverviewUpper,
              style: TextStyle(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.9,
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              pill(_OverviewRange.today, l10n.rangeToday),
              pill(_OverviewRange.week, l10n.range7Days),
              pill(_OverviewRange.all, l10n.rangeAllTime),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBentoKpiGrid(
    BuildContext context, {
    required double maxWidth,
    required int totalIncome,
    required int totalSeatsSold,
    required int ticketCount,
    required int occupancyPct,
    required int activeCapacity,
    required int liveTrips,
    required int scheduledTrips,
    required int boardingPct,
  }) {
    final l10n = context.l10n;
    final cols = maxWidth >= 820 ? 4 : 2;
    const spacing = 12.0;
    final tileWidth = (maxWidth - (spacing * (cols - 1))) / cols;

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        SizedBox(
          width: tileWidth,
          child: _bentoCard(
            context,
            title: l10n.totalIncomeCardTitle,
            value: _formatCompactInr(totalIncome),
            subtitle: l10n.seatsBillsSub(totalSeatsSold, ticketCount),
            icon: Icons.currency_rupee_rounded,
            color: AppDesign.emerald,
            onTap: _openFarePickerDialog,
          ),
        ),
        SizedBox(
          width: tileWidth,
          child: _bentoCard(
            context,
            title: l10n.seatOccupancyCardTitle,
            value: '$occupancyPct%',
            subtitle: l10n.seatsFractionSub(
              totalSeatsSold,
              activeCapacity > 0 ? '$activeCapacity' : '-',
            ),
            icon: Icons.airline_seat_recline_extra_rounded,
            color: const Color(0xFF6366F1),
            progress: (occupancyPct / 100).clamp(0.0, 1.0),
            onTap: () => widget.onNavigateTab(6),
          ),
        ),
        SizedBox(
          width: tileWidth,
          child: _bentoCard(
            context,
            title: l10n.activeFleetCardTitle,
            value: l10n.busesCountVal(widget.buses.length),
            subtitle: l10n.liveSchedSub(liveTrips, scheduledTrips),
            icon: Icons.directions_bus_rounded,
            color: const Color(0xFF0EA5E9),
            showLiveDot: liveTrips > 0,
            onTap: () => widget.onNavigateTab(1),
          ),
        ),
        SizedBox(
          width: tileWidth,
          child: _bentoCard(
            context,
            title: l10n.routesCheckInCardTitle,
            value: l10n.routesCountVal(widget.routes.length),
            subtitle: l10n.boardedCrewSub(boardingPct, widget.staff.length),
            icon: Icons.alt_route_rounded,
            color: widget.primaryColor,
            onTap: () => widget.onNavigateTab(3),
          ),
        ),
      ],
    );
  }

  Widget _bentoCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    double? progress,
    bool showLiveDot = false,
    VoidCallback? onTap,
  }) {
    return TactilePress(
      pressedScale: 0.975,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: AppDesign.cardDecorationOf(
            context,
            radius: 20,
            shadowColor: color,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppDesign.iconBadge(
                    icon: icon,
                    color: color,
                    size: 38,
                    iconSize: 19,
                    radius: 11,
                  ),
                  if (showLiveDot) AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                ],
              ),
              const SizedBox(height: 11),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppDesign.inkMutedOf(context),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Align(
                  key: ValueKey('$title-$value'),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: AppDesign.inkOf(context),
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppDesign.inkMutedOf(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (progress != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: color.withValues(alpha: 0.14),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRevenueTrendCard(BuildContext context, {required bool isNarrow}) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final seatsByDay = List<int>.filled(7, 0);

    for (final t in widget.recentTickets) {
      final d = DateTime(t.bookedAt.year, t.bookedAt.month, t.bookedAt.day);
      final diff = today.difference(d).inDays;
      if (diff >= 0 && diff < 7) {
        seatsByDay[6 - diff] += _seatsInTicket(t);
      }
    }

    final incomeByDay = [for (final s in seatsByDay) s * _farePerSeat];
    final weekTotalIncome = incomeByDay.fold<int>(0, (a, b) => a + b);
    final weekTotalSeats = seatsByDay.fold<int>(0, (a, b) => a + b);
    final peakSeats = seatsByDay.reduce((a, b) => a > b ? a : b);
    final peakIdx = seatsByDay.indexOf(peakSeats);
    final weekdays = l10n.weekdayShorts;
    final labels = [
      for (var i = 0; i < 7; i++)
        weekdays[(today.subtract(Duration(days: 6 - i)).weekday - 1) % 7],
    ];
    final maxIncome = incomeByDay.reduce((a, b) => a > b ? a : b);
    final chartMaxY = ((maxIncome <= 0 ? _farePerSeat * 5 : maxIncome) * 1.25)
        .ceilToDouble();

    return Container(
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 24,
        shadowColor: widget.primaryColor,
      ),
      padding: EdgeInsets.all(isNarrow ? 16 : 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.weeklyBookingRevenueTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17.5,
                      color: AppDesign.inkOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.weekSummarySub(_formatInr(weekTotalIncome), weekTotalSeats),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppDesign.inkMutedOf(context),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppDesign.borderOf(context)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _chartModeButton(
                      context,
                      mode: _TrendChartMode.area,
                      icon: Icons.show_chart_rounded,
                      label: l10n.areaToggle,
                    ),
                    _chartModeButton(
                      context,
                      mode: _TrendChartMode.bar,
                      icon: Icons.bar_chart_rounded,
                      label: l10n.barsToggle,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: isNarrow ? 205 : 240,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              child: _chartMode == _TrendChartMode.area
                  ? LineChart(
                      key: const ValueKey('line_trend'),
                      LineChartData(
                        minY: 0,
                        maxY: chartMaxY,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: chartMaxY / 4,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: AppDesign.borderOf(context),
                            strokeWidth: 1,
                            dashArray: const [5, 5],
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipItems: (spots) => spots.map((spot) {
                              final idx = spot.x.toInt().clamp(0, 6);
                              return LineTooltipItem(
                                l10n.tooltipDayIncomeSeats(
                                  labels[idx],
                                  _formatInr(incomeByDay[idx]),
                                  seatsByDay[idx],
                                ),
                                const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        titlesData: FlTitlesData(
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: 1,
                              getTitlesWidget: (v, _) {
                                final idx = v.toInt();
                                if (idx < 0 || idx > 6) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    labels[idx],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppDesign.inkMutedOf(context),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 44,
                              interval: chartMaxY / 4,
                              getTitlesWidget: (v, _) => Text(
                                _formatCompactInr(v.round()),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppDesign.inkMutedOf(context),
                                ),
                              ),
                            ),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [
                              for (var i = 0; i < 7; i++)
                                FlSpot(
                                  i.toDouble(),
                                  incomeByDay[i].toDouble(),
                                ),
                            ],
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: widget.primaryColor,
                            barWidth: 3.5,
                            dotData: FlDotData(
                              show: true,
                              getDotPainter: (spot, _, __, ___) =>
                                  FlDotCirclePainter(
                                radius: 4,
                                color: widget.primaryColor,
                                strokeWidth: 2,
                                strokeColor: Colors.white,
                              ),
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  widget.primaryColor.withValues(alpha: 0.28),
                                  widget.primaryColor.withValues(alpha: 0.01),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : BarChart(
                      key: const ValueKey('bar_trend'),
                      BarChartData(
                        maxY: chartMaxY,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: chartMaxY / 4,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: AppDesign.borderOf(context),
                            strokeWidth: 1,
                            dashArray: const [5, 5],
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        barTouchData: BarTouchData(
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipItem: (group, _, rod, __) {
                              final idx = group.x.clamp(0, 6);
                              return BarTooltipItem(
                                l10n.tooltipDayIncomeSeats(
                                  labels[idx],
                                  _formatInr(incomeByDay[idx]),
                                  seatsByDay[idx],
                                ),
                                const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              );
                            },
                          ),
                        ),
                        titlesData: FlTitlesData(
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (v, _) {
                                final idx = v.toInt();
                                if (idx < 0 || idx > 6) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    labels[idx],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppDesign.inkMutedOf(context),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 44,
                              interval: chartMaxY / 4,
                              getTitlesWidget: (v, _) => Text(
                                _formatCompactInr(v.round()),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppDesign.inkMutedOf(context),
                                ),
                              ),
                            ),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < 7; i++)
                            BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: incomeByDay[i].toDouble(),
                                  width: isNarrow ? 16 : 24,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(8),
                                  ),
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      widget.primaryColor
                                          .withValues(alpha: 0.72),
                                      widget.primaryColor,
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppDesign.statusBadge(
                label: l10n.peakChip(labels[peakIdx], peakSeats),
                color: widget.primaryColor,
                icon: Icons.trending_up_rounded,
              ),
              AppDesign.statusBadge(
                label: l10n.avgPerDayChip(_formatInr((weekTotalIncome / 7).round())),
                color: AppDesign.emerald,
                icon: Icons.payments_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chartModeButton(
    BuildContext context, {
    required _TrendChartMode mode,
    required IconData icon,
    required String label,
  }) {
    final active = _chartMode == mode;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _chartMode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? widget.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? Colors.white : AppDesign.inkMutedOf(context),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppDesign.inkMutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRouteShareDonutCard(
    BuildContext context,
    List<Ticket> filtered,
  ) {
    final l10n = context.l10n;
    final palette = [
      widget.primaryColor,
      const Color(0xFF0EA5E9),
      AppDesign.emerald,
      const Color(0xFFF59E0B),
      const Color(0xFF8B5CF6),
    ];

    final Map<String, int> seatsByRoute = {};
    for (final t in filtered) {
      final label = _routeNameForTrip(t.tripId, l10n);
      seatsByRoute[label] = (seatsByRoute[label] ?? 0) + _seatsInTicket(t);
    }

    final entries = seatsByRoute.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalSeats = entries.fold<int>(0, (s, e) => s + e.value);

    // Ensure donut still renders cleanly even when zero bookings yet
    final hasData = totalSeats > 0;
    final topEntries = entries.take(5).toList();

    return Container(
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 22,
        shadowColor: widget.primaryColor,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppDesign.iconBadge(
                icon: Icons.pie_chart_rounded,
                color: widget.primaryColor,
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
                      l10n.incomeSeatsByRouteTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      hasData
                          ? l10n.tapSliceRouteSplit
                          : l10n.bookTicketsForRouteSplit,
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
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    centerSpaceRadius: 46,
                    sectionsSpace: 2.5,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) {
                        if (!event.isInterestedForInteractions ||
                            response?.touchedSection == null) {
                          return;
                        }
                        final idx =
                            response!.touchedSection!.touchedSectionIndex;
                        setState(() => _touchedRouteSlice = idx);
                      },
                    ),
                    sections: hasData
                        ? [
                            for (var i = 0; i < topEntries.length; i++)
                              PieChartSectionData(
                                color: palette[i % palette.length],
                                value: topEntries[i].value.toDouble(),
                                radius: _touchedRouteSlice == i ? 40 : 32,
                                title:
                                    '${((topEntries[i].value / totalSeats) * 100).round()}%',
                                titleStyle: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ]
                        : [
                            PieChartSectionData(
                              color: AppDesign.borderOf(context),
                              value: 1,
                              radius: 28,
                              title: '',
                            ),
                          ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _touchedRouteSlice >= 0 &&
                              _touchedRouteSlice < topEntries.length
                          ? _formatCompactInr(
                              topEntries[_touchedRouteSlice].value *
                                  _farePerSeat,
                            )
                          : _formatCompactInr(totalSeats * _farePerSeat),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      _touchedRouteSlice >= 0 &&
                              _touchedRouteSlice < topEntries.length
                          ? l10n.seatsShortCount(topEntries[_touchedRouteSlice].value)
                          : l10n.seatsShortCount(totalSeats),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.inkMutedOf(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!hasData)
            Text(
              l10n.noBookingsPeriod,
              style: TextStyle(
                fontSize: 12,
                color: AppDesign.inkMutedOf(context),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < topEntries.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _touchedRouteSlice = i),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: palette[i % palette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              topEntries[i].key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppDesign.inkOf(context),
                              ),
                            ),
                          ),
                          Text(
                            l10n.routeSliceShort(
                              topEntries[i].value,
                              _formatInr(topEntries[i].value * _farePerSeat),
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: palette[i % palette.length],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildOperationsSplitCard(
    BuildContext context, {
    required List<Ticket> filtered,
    required int totalSeatsSold,
    required int boardedSeats,
  }) {
    final l10n = context.l10n;
    final pendingSeats = (totalSeatsSold - boardedSeats).clamp(0, totalSeatsSold);
    final sleeperCount = widget.buses
        .where((b) => b.layoutType == BusLayoutType.sleeper)
        .length;
    final seaterCount = widget.buses.length - sleeperCount;
    final hasSeats = totalSeatsSold > 0;
    final boardedPct =
        hasSeats ? ((boardedSeats / totalSeatsSold) * 100).round() : 0;

    return Container(
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 22,
        shadowColor: AppDesign.emerald,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppDesign.iconBadge(
                icon: Icons.donut_large_rounded,
                color: AppDesign.emerald,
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
                      l10n.boardingCheckInFleetTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      l10n.qrVerifyCoachMixSub,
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
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    centerSpaceRadius: 46,
                    sectionsSpace: 3,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) {
                        if (!event.isInterestedForInteractions ||
                            response?.touchedSection == null) {
                          return;
                        }
                        setState(() => _touchedBoardSlice =
                            response!.touchedSection!.touchedSectionIndex);
                      },
                    ),
                    sections: hasSeats
                        ? [
                            PieChartSectionData(
                              color: AppDesign.emerald,
                              value: boardedSeats.toDouble(),
                              radius: _touchedBoardSlice == 0 ? 40 : 32,
                              title: '$boardedSeats',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            PieChartSectionData(
                              color: const Color(0xFFF59E0B),
                              value: pendingSeats.toDouble(),
                              radius: _touchedBoardSlice == 1 ? 40 : 32,
                              title: '$pendingSeats',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ]
                        : [
                            PieChartSectionData(
                              color: AppDesign.borderOf(context),
                              value: 1,
                              radius: 28,
                              title: '',
                            ),
                          ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$boardedPct%',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      l10n.boardedLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.inkMutedOf(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppDesign.statusBadge(
                label: l10n.boardedCountChip(boardedSeats),
                color: AppDesign.emerald,
                icon: Icons.verified_outlined,
              ),
              AppDesign.statusBadge(
                label: l10n.pendingCountChip(pendingSeats),
                color: const Color(0xFFD97706),
                icon: Icons.hourglass_bottom_rounded,
              ),
              AppDesign.statusBadge(
                label: l10n.sleeperSeaterMixChip(sleeperCount, seaterCount),
                color: const Color(0xFF6366F1),
                icon: Icons.airline_seat_individual_suite_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPickupHotspotsCard(
    BuildContext context,
    List<Ticket> filtered,
  ) {
    final l10n = context.l10n;
    final Map<String, int> byStop = {};
    for (final t in filtered) {
      final stop = t.boardingPoint.trim().isNotEmpty
          ? t.boardingPoint.trim()
          : l10n.mainDepot;
      byStop[stop] = (byStop[stop] ?? 0) + _seatsInTicket(t);
    }
    final ranked = byStop.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.take(4).toList();
    final total = ranked.fold<int>(0, (s, e) => s + e.value);

    return Container(
      decoration: AppDesign.cardDecorationOf(context, radius: 22),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppDesign.iconBadge(
                icon: Icons.pin_drop_rounded,
                color: const Color(0xFFF59E0B),
                size: 34,
                iconSize: 17,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.topPickupHotspotsTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppDesign.inkOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (top.isEmpty)
            Text(
              l10n.noPickupActivityYet,
              style: TextStyle(
                fontSize: 12.5,
                color: AppDesign.inkMutedOf(context),
              ),
            )
          else
            for (var i = 0; i < top.length; i++) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      top[i].key,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                  ),
                  Text(
                    l10n.seatsRevenueRow(
                      top[i].value,
                      _formatInr(top[i].value * _farePerSeat),
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppDesign.inkMutedOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: total > 0 ? top[i].value / total : 0,
                  minHeight: 7,
                  backgroundColor: AppDesign.surfaceSubtleOf(context),
                  valueColor: AlwaysStoppedAnimation(widget.primaryColor),
                ),
              ),
              if (i != top.length - 1) const SizedBox(height: 11),
            ],
        ],
      ),
    );
  }

  Widget _buildRecentBookingsCard(
    BuildContext context,
    List<Ticket> filtered,
  ) {
    final l10n = context.l10n;
    final latest = List<Ticket>.from(filtered)
      ..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
    final preview = latest.take(4).toList();

    return Container(
      decoration: AppDesign.cardDecorationOf(context, radius: 22),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppDesign.iconBadge(
                icon: Icons.receipt_long_rounded,
                color: const Color(0xFF0EA5E9),
                size: 34,
                iconSize: 17,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.recentBookingsTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppDesign.inkOf(context),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => widget.onNavigateTab(6),
                child: Text(
                  l10n.tripMemoArrow,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (preview.isEmpty)
            Text(
              l10n.noBookingsTapBookAbove,
              style: TextStyle(
                fontSize: 12.5,
                color: AppDesign.inkMutedOf(context),
              ),
            )
          else
            for (final t in preview) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppDesign.borderOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.passengerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatInr(_seatsInTicket(t) * _farePerSeat),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: AppDesign.emerald,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: widget.primaryColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              t.seatNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: widget.primaryColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${t.boardingPoint} → ${t.dropPoint}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppDesign.inkMutedOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          t.isScanned ? l10n.boardedLabel : l10n.confirmedStatus,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: t.isScanned
                                ? AppDesign.emerald
                                : AppDesign.inkMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildBranchBreakdownCard(BuildContext context, List<Ticket> tickets) {
    final l10n = AppL10n.of(context);
    final Map<String, ({int tickets, int seats, double revenue, double due, double comm})> byBranch = {};

    for (final s in widget.staff.where((u) => u.role == UserRole.branch)) {
      final key = (s.branchName ?? '').trim().isNotEmpty
          ? s.branchName!.trim()
          : s.name.trim();
      if (key.isNotEmpty) {
        byBranch.putIfAbsent(
            key, () => (tickets: 0, seats: 0, revenue: 0, due: 0, comm: 0));
      }
    }

    for (final t in tickets) {
      final label = t.effectiveBranchLabel.isNotEmpty
          ? t.effectiveBranchLabel
          : l10n.mainOfficeLabel;
      final prev = byBranch[label] ??
          (tickets: 0, seats: 0, revenue: 0, due: 0, comm: 0);
      byBranch[label] = (
        tickets: prev.tickets + 1,
        seats: prev.seats + _seatsInTicket(t),
        revenue: prev.revenue + _incomeForTicket(t),
        due: prev.due + t.balanceDue,
        comm: prev.comm + t.agentCommission,
      );
    }

    final entries = byBranch.entries.toList()
      ..sort((a, b) => b.value.revenue.compareTo(a.value.revenue));

    return Container(
      decoration: AppDesign.cardDecorationOf(context, radius: 22),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppDesign.iconBadge(
                icon: Icons.apartment_rounded,
                color: const Color(0xFF0EA5E9),
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.branchCollectionBreakdownTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppDesign.inkOf(context),
                  ),
                ),
              ),
              AppDesign.statusBadge(
                label: '${entries.length}',
                color: const Color(0xFF0EA5E9),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: entries.map((e) {
              final stats = e.value;
              final mainPayable =
                  (stats.revenue - stats.comm).clamp(0.0, double.infinity);
              return Container(
                width: 240,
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
                      e.key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatInr(stats.revenue.round()),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: AppDesign.emerald,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${stats.tickets} tickets • ${stats.seats} seats${stats.due > 0 ? " • Due ₹${stats.due.toStringAsFixed(0)}" : ""}',
                      style: TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        color: AppDesign.inkMutedOf(context),
                      ),
                    ),
                    if (stats.comm > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.earnedCommShort}: ₹${stats.comm.toStringAsFixed(0)} • ${l10n.mainOfficePayablePill(mainPayable)}',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w700,
                          color: AppDesign.adaptiveAccent(
                              context, const Color(0xFF0284C7)),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
