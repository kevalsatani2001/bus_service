import 'package:flutter/material.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Digital passenger chart — shows boarding/drop wise passenger list for conductor.
class PassengerChartScreen extends StatelessWidget {
  final String tripId;

  const PassengerChartScreen({super.key, required this.tripId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: AppDesign.obsidianHeroDecoration(
            accent: Colors.indigo,
            borderRadius: BorderRadius.zero,
          ),
        ),
        title: const Text('Digital Passenger Chart (ડિજિટલ ચાર્ટ)'),
        backgroundColor: AppDesign.obsidian,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<Ticket>>(
        stream: FirestoreService.instance.watchTripTickets(tripId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final tickets = snapshot.data ?? [];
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
                    Text('No passengers booked for this trip.', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            );
          }

          final byBoarding = <String, List<Ticket>>{};
          final byDrop = <String, List<Ticket>>{};

          int seatCount(Ticket t) => t.seatNumber
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .length
              .clamp(1, 50);

          var totalSeats = 0;
          var boardedSeats = 0;
          for (final t in tickets) {
            final count = seatCount(t);
            totalSeats += count;
            if (t.isScanned) boardedSeats += count;
            byBoarding.putIfAbsent(t.boardingPoint.isEmpty ? 'Unknown' : t.boardingPoint, () => []).add(t);
            byDrop.putIfAbsent(t.dropPoint.isEmpty ? 'Unknown' : t.dropPoint, () => []).add(t);
          }

          return DefaultTabController(
            length: 2,
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  padding: const EdgeInsets.all(14),
                  decoration: AppDesign.cardDecoration(radius: 22, shadowColor: Colors.indigo),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: _statChip('Seats Booked', '$totalSeats', Colors.indigo)),
                          const SizedBox(width: 8),
                          Expanded(child: _statChip('Boarded', '$boardedSeats', Colors.green.shade700)),
                          const SizedBox(width: 8),
                          Expanded(child: _statChip('Pending', '${totalSeats - boardedSeats}', Colors.orange.shade800)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: totalSeats > 0 ? (boardedSeats / totalSeats).clamp(0.0, 1.0) : 0.0,
                          minHeight: 6,
                          backgroundColor: AppDesign.surfaceSubtle,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppDesign.emerald),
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
                    tabs: const [
                      Tab(child: Text('Boarding (બેસવાનું)', overflow: TextOverflow.ellipsis)),
                      Tab(child: Text('Drop (ઉતરવાનું)', overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildGroupedList(context, byBoarding),
                      _buildGroupedList(context, byDrop),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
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
          Text(label, style: const TextStyle(fontSize: 11.5, color: AppDesign.inkMuted, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildGroupedList(BuildContext context, Map<String, List<Ticket>> grouped) {
    final keys = grouped.keys.toList()..sort();
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final point = keys[index];
        final passengers = grouped[point]!;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: AppDesign.cardDecorationOf(context, radius: 18),
          child: ExpansionTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            leading: AppDesign.iconBadge(
              icon: Icons.location_on_outlined,
              color: Colors.indigo,
              size: 40,
              iconSize: 20,
              radius: 12,
            ),
            title: Text(point, style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context))),
            subtitle: Text('${passengers.length} passengers', style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12)),
            children: passengers.map((t) {
              return ListTile(
                dense: true,
                leading: Icon(
                  t.isScanned ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                  color: t.isScanned ? Colors.green.shade600 : Colors.grey.shade400,
                  size: 20,
                ),
                title: Text(t.passengerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${t.passengerPhone} • Seat ${t.seatNumber}'),
                trailing: AppDesign.statusBadge(
                  label: t.isScanned ? 'Boarded' : 'Pending',
                  color: t.isScanned ? Colors.green.shade700 : Colors.orange.shade800,
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}
