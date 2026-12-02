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
      backgroundColor: AppDesign.canvas,
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: AppDesign.heroGradient(Colors.indigo),
          ),
        ),
        title: const Text('Digital Passenger Chart (ડિજિટલ ચાર્ટ)'),
        backgroundColor: Colors.indigo,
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
                decoration: AppDesign.cardDecoration(),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.people_outline, size: 42, color: AppDesign.inkMuted),
                    SizedBox(height: 10),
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
                  margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                  decoration: AppDesign.cardDecoration(radius: 18, shadowColor: Colors.indigo),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _statChip('Seats Booked', '$totalSeats', Colors.blue),
                      _statChip('Boarded', '$boardedSeats', Colors.green.shade700),
                      _statChip('Pending', '${totalSeats - boardedSeats}', Colors.orange.shade800),
                    ],
                  ),
                ),
                const TabBar(
                  labelColor: Colors.indigo,
                  indicatorColor: Colors.indigo,
                  tabs: [
                    Tab(child: Text('Boarding (બેસવાનું)', overflow: TextOverflow.ellipsis)),
                    Tab(child: Text('Drop (ઉતરવાનું)', overflow: TextOverflow.ellipsis)),
                  ],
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
          decoration: AppDesign.cardDecoration(radius: 18),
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
            title: Text(point, style: const TextStyle(fontWeight: FontWeight.w800, color: AppDesign.ink)),
            subtitle: Text('${passengers.length} passengers', style: const TextStyle(color: AppDesign.inkMuted, fontSize: 12)),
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
