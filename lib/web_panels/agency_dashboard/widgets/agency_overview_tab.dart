import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/theme/app_design.dart';

enum _OverviewRange { today, week, all }

enum _TrendChartMode { area, bar }

/// Executive Analytics & Revenue Overview for Travel Agency Owners.
/// Presents real-time Income estimates, Seat Occupancy, Route-share PieChart,
/// Boarding Check-in Donut, Daily Income/Seats Line/Bar trend, and Pickup
/// Hotspots across Light & Dark mode and narrow (360px+) phones.
class AgencyOverviewTab extends StatefulWidget {
  final String agencyName;
  final Color primaryColor;
  final List<Bus> buses;
  final List<Trip> trips;
  final List<BusRoute> routes;
  final List<UserStaff> staff;
  final List<Ticket> recentTickets;
  final ValueChanged<int> onNavigateTab;

  const AgencyOverviewTab({
    super.key,
    required this.agencyName,
    required this.primaryColor,
    required this.buses,
    required this.trips,
    required this.routes,
    required this.staff,
    required this.recentTickets,
    required this.onNavigateTab,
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

  String _routeNameForTrip(String tripId) {
    final trip = widget.trips.where((tr) => tr.id == tripId).firstOrNull;
    if (trip == null) return 'Direct Express';
    final route = widget.routes.where((r) => r.id == trip.routeId).firstOrNull;
    if (route != null && route.name.trim().isNotEmpty) return route.name.trim();
    if (route != null) return '${route.origin} → ${route.destination}';
    return trip.routeId;
  }

  void _openFarePickerDialog() {
    const presets = [250, 350, 500, 700, 900, 1200];
    final customCtrl = TextEditingController(text: '$_farePerSeat');

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Avg Seat Fare (₹)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select or enter avg ticket price per seat to compute live Income analytics:',
              style: TextStyle(fontSize: 12.5),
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
              decoration: const InputDecoration(
                labelText: 'Custom Fare (₹/seat)',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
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
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTickets;
    final totalSeatsSold = filtered.fold<int>(0, (sum, t) => sum + _seatsInTicket(t));
    final totalIncome = totalSeatsSold * _farePerSeat;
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
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroBanner(
    BuildContext context, {
    required bool isNarrow,
    required int totalIncome,
    required int totalSeatsSold,
    required int occupancyPct,
  }) {
    final rangeTitle = switch (_range) {
      _OverviewRange.today => "TODAY'S INCOME",
      _OverviewRange.week => '7-DAY INCOME',
      _OverviewRange.all => 'TOTAL INCOME',
    };

    return Container(
      width: double.infinity,
      decoration: AppDesign.obsidianHeroDecoration(
        accent: widget.primaryColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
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
                              'Avg ₹$_farePerSeat/seat',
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
                            '$totalSeatsSold seats • $occupancyPct% fleet fill • ${widget.routes.length} routes • ${widget.buses.length} buses',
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
                      label: 'Book Ticket',
                      accent: widget.primaryColor,
                      onTap: () => widget.onNavigateTab(5),
                    ),
                    _quickHeroAction(
                      icon: Icons.fact_check_rounded,
                      label: 'Trip Memo',
                      accent: Colors.indigo,
                      onTap: () => widget.onNavigateTab(6),
                    ),
                    _quickHeroAction(
                      icon: Icons.radar_rounded,
                      label: 'Live GPS',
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
              'PERFORMANCE OVERVIEW',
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
              pill(_OverviewRange.today, 'Today'),
              pill(_OverviewRange.week, '7 Days'),
              pill(_OverviewRange.all, 'All Time'),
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
            title: 'Total Income',
            value: _formatCompactInr(totalIncome),
            subtitle: '$totalSeatsSold seats • $ticketCount bills',
            icon: Icons.currency_rupee_rounded,
            color: AppDesign.emerald,
            onTap: _openFarePickerDialog,
          ),
        ),
        SizedBox(
          width: tileWidth,
          child: _bentoCard(
            context,
            title: 'Seat Occupancy',
            value: '$occupancyPct%',
            subtitle: '$totalSeatsSold / ${activeCapacity > 0 ? activeCapacity : "-"} seats',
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
            title: 'Active Fleet',
            value: '${widget.buses.length} Buses',
            subtitle: '$liveTrips live • $scheduledTrips sched',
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
            title: 'Routes & Check-In',
            value: '${widget.routes.length} Routes',
            subtitle: '$boardingPct% boarded • ${widget.staff.length} crew',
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
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
                    'Weekly Booking Revenue',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17.5,
                      color: AppDesign.inkOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatInr(weekTotalIncome)} • $weekTotalSeats seats in last 7 days',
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
                      label: 'Area',
                    ),
                    _chartModeButton(
                      context,
                      mode: _TrendChartMode.bar,
                      icon: Icons.bar_chart_rounded,
                      label: 'Bars',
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
                                '${labels[idx]}\n${_formatInr(incomeByDay[idx])} (${seatsByDay[idx]} seats)',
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
                                '${labels[idx]}\n${_formatInr(incomeByDay[idx])} (${seatsByDay[idx]} seats)',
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
                label: 'Peak: ${labels[peakIdx]} ($peakSeats seats)',
                color: widget.primaryColor,
                icon: Icons.trending_up_rounded,
              ),
              AppDesign.statusBadge(
                label: 'Avg: ${_formatInr((weekTotalIncome / 7).round())}/day',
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
    final palette = [
      widget.primaryColor,
      const Color(0xFF0EA5E9),
      AppDesign.emerald,
      const Color(0xFFF59E0B),
      const Color(0xFF8B5CF6),
    ];

    final Map<String, int> seatsByRoute = {};
    for (final t in filtered) {
      final label = _routeNameForTrip(t.tripId);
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
                      'Income & Seats by Route',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      hasData
                          ? 'Tap any slice for route revenue split'
                          : 'Book tickets to see route revenue breakdown',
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
                          ? '${topEntries[_touchedRouteSlice].value} seats'
                          : '$totalSeats seats',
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
              'No bookings in selected period yet.',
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
                            '${topEntries[i].value}s • ${_formatInr(topEntries[i].value * _farePerSeat)}',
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
                      'Boarding Check-In & Fleet',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      'QR boarding verify rate & coach mix',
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
                      'Boarded',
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
                label: 'Boarded: $boardedSeats',
                color: AppDesign.emerald,
                icon: Icons.verified_outlined,
              ),
              AppDesign.statusBadge(
                label: 'Pending: $pendingSeats',
                color: const Color(0xFFD97706),
                icon: Icons.hourglass_bottom_rounded,
              ),
              AppDesign.statusBadge(
                label: '$sleeperCount Sleeper • $seaterCount Seater',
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
    final Map<String, int> byStop = {};
    for (final t in filtered) {
      final stop = t.boardingPoint.trim().isNotEmpty
          ? t.boardingPoint.trim()
          : 'Main Depot';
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
                  'Top Pickup Hotspots',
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
              'No pickup activity in selected window yet.',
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
                    '${top[i].value} seats • ${_formatInr(top[i].value * _farePerSeat)}',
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
                  'Recent Bookings',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppDesign.inkOf(context),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => widget.onNavigateTab(6),
                child: const Text(
                  'Trip Memo →',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (preview.isEmpty)
            Text(
              'No bookings yet. Tap "Book Ticket" above to issue QR PDFs.',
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
                          t.isScanned ? 'Boarded' : 'Confirmed',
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
}
