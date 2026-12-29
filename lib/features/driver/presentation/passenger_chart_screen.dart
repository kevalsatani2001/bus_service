import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';

/// Digital passenger chart — shows boarding/drop-wise passenger list per seat
/// for Driver & Conductor, with one-tap `Picked ✓` / `Dropped ✓` status tracking
/// synced directly with local stop proximity notifications.
class PassengerChartScreen extends StatefulWidget {
  final String tripId;
  final int initialTab;
  final String highlightStop;

  const PassengerChartScreen({
    super.key,
    required this.tripId,
    this.initialTab = 0,
    this.highlightStop = '',
  });

  @override
  State<PassengerChartScreen> createState() => _PassengerChartScreenState();
}

class _ChartSeatEntry {
  final Ticket ticket;
  final String seat;

  const _ChartSeatEntry({required this.ticket, required this.seat});
}

class _PassengerChartScreenState extends State<PassengerChartScreen> {
  Trip? _trip;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all' | 'pending_pickup' | 'picked' | 'dropped' | 'due'

  @override
  void initState() {
    super.initState();
    _loadTripDetails();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTripDetails() async {
    final trip = await FirestoreService.instance.getTrip(widget.tripId);
    if (mounted && trip != null) {
      setState(() => _trip = trip);
    }
  }

  Future<void> _toggleParcelDelivered(TripParcel p) async {
    final updated = await FirestoreService.instance.toggleTripParcelDelivered(
      widget.tripId,
      p.id,
      delivered: !p.isDelivered,
    );
    if (mounted && updated != null) {
      setState(() => _trip = updated);
    }
  }

  Future<void> _callPassenger(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    try {
      await launchUrl(Uri.parse('tel:$cleaned'));
    } catch (_) {}
  }

  Future<void> _toggleSeatPicked(_ChartSeatEntry entry) async {
    final nextPicked = !entry.ticket.isSeatPicked(entry.seat);
    await FirestoreService.instance.markSeatPicked(
      entry.ticket.id,
      entry.seat,
      picked: nextPicked,
    );
    if (mounted) setState(() {});
  }

  Future<void> _toggleSeatDropped(_ChartSeatEntry entry) async {
    final currentlyDropped = CrewStopAlertService.instance
        .isSeatDropped(widget.tripId, entry.ticket.id, entry.seat);
    await CrewStopAlertService.instance.setSeatDropped(
      widget.tripId,
      entry.ticket.id,
      entry.seat,
      dropped: !currentlyDropped,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: AppDesign.obsidianHeroDecoration(
            accent: Colors.indigo,
            borderRadius: BorderRadius.zero,
          ),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AppDesign.premiumPageTitle(
            context,
            l10n.digitalPassengerChartTitle,
            accent: Colors.indigoAccent,
            fontSize: 18.5,
            onDarkSurface: true,
            showAccentBar: false,
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: LanguageSwitchButton(onDarkSurface: true, compact: true),
          ),
        ],
        backgroundColor: AppDesign.obsidian,
        foregroundColor: Colors.white,
      ),
      body: AppDesign.ambientBackdrop(
        context,
        accent: Colors.indigo,
        child: StreamBuilder<List<Ticket>>(
          stream: FirestoreService.instance.watchTripTickets(widget.tripId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final tickets = (snapshot.data ?? []).where((t) => !t.isCancelled).toList();
            if (tickets.isEmpty) {
              return Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(24),
                  decoration: AppDesign.cardDecorationOf(context),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_outline, size: 42, color: AppDesign.inkMutedOf(context)),
                      const SizedBox(height: 10),
                      Text(l10n.noPassengersBookedTrip, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              );
            }

            final byBoarding = <String, List<_ChartSeatEntry>>{};
            final byDrop = <String, List<_ChartSeatEntry>>{};

            var totalSeats = 0;
            var boardedSeats = 0;
            var pendingPickupCount = 0;
            var droppedCount = 0;
            var dueCount = 0;
            final q = _searchQuery.trim().toLowerCase();

            for (final t in tickets) {
              final seats = t.seatList.isEmpty ? [t.seatNumber] : t.seatList;
              for (final seat in seats) {
                totalSeats++;
                final isPicked = t.isSeatPicked(seat);
                final isDropped = CrewStopAlertService.instance
                    .isSeatDropped(widget.tripId, t.id, seat);
                final hasDue = t.balanceDue > 0;
                if (isPicked) {
                  boardedSeats++;
                } else {
                  pendingPickupCount++;
                }
                if (isDropped) droppedCount++;
                if (hasDue) dueCount++;

                if (_statusFilter == 'pending_pickup' && isPicked) continue;
                if (_statusFilter == 'picked' && !isPicked) continue;
                if (_statusFilter == 'dropped' && !isDropped) continue;
                if (_statusFilter == 'due' && !hasDue) continue;

                final bPoint = t.boardingForSeat(seat).trim();
                final dPoint = t.dropForSeat(seat).trim();
                if (q.isNotEmpty) {
                  final hay =
                      '${t.passengerName} ${t.passengerPhone} $seat $bPoint $dPoint ${t.id}'
                          .toLowerCase();
                  if (!hay.contains(q)) continue;
                }

                final entry = _ChartSeatEntry(ticket: t, seat: seat);
                byBoarding.putIfAbsent(bPoint.isEmpty ? l10n.unknownStop : bPoint, () => []).add(entry);
                byDrop.putIfAbsent(dPoint.isEmpty ? l10n.unknownStop : dPoint, () => []).add(entry);
              }
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: DefaultTabController(
                  length: 2,
                  initialIndex: widget.initialTab.clamp(0, 1),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                        padding: const EdgeInsets.all(14),
                        decoration: AppDesign.cardDecorationOf(context, radius: 22, shadowColor: Colors.indigo),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: _statChip(context, l10n.seatsBookedLabel, '$totalSeats', Colors.indigo)),
                                const SizedBox(width: 8),
                                Expanded(child: _statChip(context, l10n.boardedLabel, '$boardedSeats', Colors.green.shade700)),
                                const SizedBox(width: 8),
                                Expanded(child: _statChip(context, l10n.pendingLabel, '${totalSeats - boardedSeats}', Colors.orange.shade800)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: totalSeats > 0 ? (boardedSeats / totalSeats).clamp(0.0, 1.0) : 0.0,
                                minHeight: 6,
                                backgroundColor: AppDesign.surfaceSubtleOf(context),
                                valueColor: const AlwaysStoppedAnimation<Color>(AppDesign.emerald),
                              ),
                            ),
                            const SizedBox(height: 12),
                            AppDesign.filterSearchField(
                              context,
                              controller: _searchCtrl,
                              query: _searchQuery,
                              hintText: l10n.searchPassengersChartHint,
                              accent: Colors.indigo,
                              onChanged: (v) => setState(() => _searchQuery = v),
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  AppDesign.filterChipPill(
                                    context,
                                    label: l10n.filterAll,
                                    count: totalSeats,
                                    selected: _statusFilter == 'all',
                                    accent: Colors.indigo,
                                    onTap: () => setState(() => _statusFilter = 'all'),
                                  ),
                                  const SizedBox(width: 6),
                                  AppDesign.filterChipPill(
                                    context,
                                    label: l10n.filterPendingPickupChip,
                                    count: pendingPickupCount,
                                    selected: _statusFilter == 'pending_pickup',
                                    accent: Colors.orange.shade800,
                                    onTap: () => setState(() => _statusFilter =
                                        _statusFilter == 'pending_pickup'
                                            ? 'all'
                                            : 'pending_pickup'),
                                  ),
                                  const SizedBox(width: 6),
                                  AppDesign.filterChipPill(
                                    context,
                                    label: l10n.filterPickedUpChip,
                                    count: boardedSeats,
                                    selected: _statusFilter == 'picked',
                                    accent: AppDesign.emerald,
                                    onTap: () => setState(() => _statusFilter =
                                        _statusFilter == 'picked' ? 'all' : 'picked'),
                                  ),
                                  const SizedBox(width: 6),
                                  AppDesign.filterChipPill(
                                    context,
                                    label: l10n.filterDroppedChip,
                                    count: droppedCount,
                                    selected: _statusFilter == 'dropped',
                                    accent: Colors.teal,
                                    onTap: () => setState(() => _statusFilter =
                                        _statusFilter == 'dropped' ? 'all' : 'dropped'),
                                  ),
                                  if (dueCount > 0) ...[
                                    const SizedBox(width: 6),
                                    AppDesign.filterChipPill(
                                      context,
                                      label: l10n.filterBalanceDueChip,
                                      count: dueCount,
                                      selected: _statusFilter == 'due',
                                      accent: AppDesign.coral,
                                      onTap: () => setState(() => _statusFilter =
                                          _statusFilter == 'due' ? 'all' : 'due'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: TabBar(
                          dividerColor: Colors.transparent,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: BoxDecoration(
                            color: AppDesign.surfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          labelColor: AppDesign.inkOf(context),
                          unselectedLabelColor: AppDesign.inkMutedOf(context),
                          tabs: [
                            Tab(child: Text(l10n.boardingTabLabel, overflow: TextOverflow.ellipsis)),
                            Tab(child: Text(l10n.dropTabLabel, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildGroupedList(context, byBoarding, isDropView: false),
                            _buildGroupedList(context, byDrop, isDropView: true),
                          ],
                        ),
                      ),
                      if (_trip != null && _trip!.parcels.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                          padding: const EdgeInsets.all(12),
                          decoration: AppDesign.cardDecorationOf(context, radius: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${l10n.parcelsToUnloadTitle} (${_trip!.parcels.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxHeight: 150),
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: _trip!.parcels.length,
                                  itemBuilder: (_, idx) {
                                    final p = _trip!.parcels[idx];
                                    return ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        p.isDelivered
                                            ? Icons.inventory_2_rounded
                                            : Icons.local_shipping_outlined,
                                        color: p.isDelivered
                                            ? AppDesign.emerald
                                            : Colors.indigo,
                                        size: 18,
                                      ),
                                      title: Text(
                                        '${p.lrNumber} • ${p.toStop} (${p.receiverName})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${p.description.isEmpty ? "Parcel" : p.description}${p.balanceDue > 0 ? " • To-Pay ₹${p.balanceDue.toStringAsFixed(0)}" : ""}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      trailing: TextButton(
                                        onPressed: () => _toggleParcelDelivered(p),
                                        child: Text(
                                          p.isDelivered
                                              ? l10n.parcelDeliveredBadge
                                              : l10n.parcelMarkDelivered,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: p.isDelivered
                                                ? AppDesign.emerald
                                                : Colors.indigo,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _statChip(BuildContext context, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11.5, color: AppDesign.inkMutedOf(context), fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildGroupedList(
    BuildContext context,
    Map<String, List<_ChartSeatEntry>> grouped, {
    required bool isDropView,
  }) {
    final l10n = AppL10n.of(context);
    final keys = grouped.keys.toList()..sort();
    final highlightLower = widget.highlightStop.trim().toLowerCase();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 740 ? 2 : 1;
        const spacing = 12.0;
        final cardWidth = (constraints.maxWidth - 28 - (spacing * (cols - 1))) / cols;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: keys.map((point) {
              final entries = grouped[point]!;
              final isHighlighted = highlightLower.isNotEmpty &&
                  point.toLowerCase().contains(highlightLower);
              final accentColor = isDropView ? const Color(0xFFEA580C) : Colors.indigo;

              return SizedBox(
                width: cardWidth,
                child: Container(
                  decoration: AppDesign.cardDecorationOf(
                    context,
                    radius: 18,
                    shadowColor: isHighlighted ? accentColor : null,
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: isHighlighted || keys.length <= 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    leading: AppDesign.iconBadge(
                      icon: isDropView ? Icons.flag_outlined : Icons.location_on_outlined,
                      color: accentColor,
                      size: 40,
                      iconSize: 20,
                      radius: 12,
                    ),
                    title: Text(point, style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context))),
                    subtitle: Text(
                      l10n.passengersCountLabel(entries.length),
                      style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12),
                    ),
                    children: entries.map((entry) {
                      final t = entry.ticket;
                      final picked = t.isSeatPicked(entry.seat);
                      final dropped = CrewStopAlertService.instance
                          .isSeatDropped(widget.tripId, t.id, entry.seat);
                      final doneForTab = isDropView ? dropped : picked;

                      return Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            doneForTab ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                            color: doneForTab ? Colors.green.shade600 : Colors.grey.shade400,
                            size: 20,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.passengerName,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!t.isCancelled && t.balanceDue > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.deepOrange.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Due ₹${t.balanceDue.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.deepOrange.shade700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            '${l10n.phoneAndSeatRow(t.passengerPhone, entry.seat)} • ${isDropView ? "From: ${t.boardingForSeat(entry.seat)}" : "To: ${t.dropForSeat(entry.seat)}"}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (t.passengerPhone.isNotEmpty)
                                IconButton(
                                  tooltip: l10n.callPassengerTooltip,
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.call_outlined, size: 18, color: Colors.green.shade700),
                                  onPressed: () => _callPassenger(t.passengerPhone),
                                ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: doneForTab
                                      ? Colors.green.withValues(alpha: 0.14)
                                      : accentColor.withValues(alpha: 0.12),
                                  foregroundColor: doneForTab ? Colors.green.shade800 : accentColor,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                ),
                                onPressed: () => isDropView
                                    ? _toggleSeatDropped(entry)
                                    : _toggleSeatPicked(entry),
                                child: Text(
                                  isDropView
                                      ? (dropped ? l10n.droppedLabel : l10n.markDroppedBtn)
                                      : (picked ? l10n.pickedLabel : l10n.markPickedBtn),
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}
