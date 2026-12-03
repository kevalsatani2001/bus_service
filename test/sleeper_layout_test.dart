import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/models/bus.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';

void main() {
  testWidgets('SleeperLayout renders Lower Berth by default and switches to Upper Berth', (WidgetTester tester) async {
    String selectedSeat = '';

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SleeperLayout(
          bookedSeats: const ['L3', 'U12'],
          onSeatSelected: (seat) {
            selectedSeat = seat;
          },
        ),
      ),
    ));

    await tester.pumpAndSettle();

    // Verify Tab labels are displayed
    expect(find.text('Lower Berth (નીચલો માળ)'), findsOneWidget);
    expect(find.text('Upper Berth (ઉપલો માળ)'), findsOneWidget);

    // Verify lower berth seat L1 is visible, but U1 from upper berth is not yet
    expect(find.text('L1'), findsOneWidget);
    expect(find.text('U1'), findsNothing);

    // Tap on Upper Berth Tab
    await tester.tap(find.text('Upper Berth (ઉપલો માળ)'));
    await tester.pumpAndSettle();

    // Verify upper berth seats are now visible, lower are hidden
    expect(find.text('U1'), findsOneWidget);
    expect(find.text('L1'), findsNothing);
  });

  testWidgets('SleeperLayout triggers callback on tapping available seat', (WidgetTester tester) async {
    String selectedSeat = '';

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SleeperLayout(
          bookedSeats: const ['L3'],
          onSeatSelected: (seat) {
            selectedSeat = seat;
          },
        ),
      ),
    ));

    await tester.pumpAndSettle();

    // Tap on available seat L1
    await tester.tap(find.text('L1'));
    await tester.pumpAndSettle();

    expect(selectedSeat, equals('L1'));
  });

  testWidgets('SleeperLayout does not trigger callback on booked seat tap', (WidgetTester tester) async {
    String selectedSeat = '';

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SleeperLayout(
          bookedSeats: const ['L1'], // L1 is booked
          onSeatSelected: (seat) {
            selectedSeat = seat;
          },
        ),
      ),
    ));

    await tester.pumpAndSettle();

    // Tap on booked seat L1
    await tester.tap(find.text('L1'));
    await tester.pumpAndSettle();

    // Callback should not be triggered, selectedSeat remains empty
    expect(selectedSeat, isEmpty);
  });

  testWidgets('SleeperLayout uses standard Indian RedBus/AbhiBus 1+2 orientation (Single Left, Double Right, Driver Right)',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SleeperLayout(
          bookedSeats: const [],
          onSeatSelected: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final l1Center = tester.getCenter(find.text('L1'));
    final l2Center = tester.getCenter(find.text('L2'));
    final l3Center = tester.getCenter(find.text('L3'));
    final entryCenter = tester.getCenter(find.text('Entry'));
    final driverCenter = tester.getCenter(find.text('Driver'));

    // Door on Left, Driver on Right
    expect(entryCenter.dx, lessThan(driverCenter.dx));
    // Single berth L1 on Left, paired Double berths L2 & L3 on Right
    expect(l1Center.dx, lessThan(l2Center.dx));
    expect(l2Center.dx, lessThan(l3Center.dx));
  });

  testWidgets('SleeperLayout renders 2x2 Seater Coach when layoutType is seater and blocks booked S2',
      (WidgetTester tester) async {
    String selectedSeat = '';

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SleeperLayout(
            layoutType: BusLayoutType.seater,
            totalSeaterSeats: 20,
            bookedSeats: const ['S2'],
            onSeatSelected: (seat) {
              selectedSeat = seat;
            },
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('2x2 Push-Back Seater Coach'), findsOneWidget);
    expect(find.text('S1'), findsOneWidget);
    expect(find.text('S20'), findsOneWidget);
    expect(find.text('L1'), findsNothing);

    await tester.tap(find.text('S2'));
    await tester.pumpAndSettle();
    expect(selectedSeat, isEmpty);

    await tester.tap(find.text('S1'));
    await tester.pumpAndSettle();
    expect(selectedSeat, equals('S1'));
  });
}
