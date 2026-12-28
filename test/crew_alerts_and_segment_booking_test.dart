import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/features/driver/presentation/passenger_chart_screen.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';
import 'package:bus_service/features/driver/widgets/crew_stop_alert_banner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FirestoreService.instance.clearMemoryCache();
    CrewStopAlertService.instance.dismissBanner();
  });

  group('Segment Booking, Per-Seat Boarding/Drop & Local Stop Alerts', () {
    test('Ticket roundtrips seatBoardings, seatDrops, and pickedSeats cleanly', () {
      final ticket = Ticket(
        id: 'TICK-SEG-1',
        tenantId: 'T1',
        tripId: 'TR_SEG',
        passengerName: 'Rameshbhai Patel',
        passengerPhone: '9876543210',
        seatNumber: 'L3, L4',
        boardingPoint: 'Varachha',
        dropPoint: 'Bardoli',
        qrHash: 'TICK-SEG-1',
        isScanned: false,
        bookedAt: DateTime(2026, 12, 28, 8, 0),
        seatBoardings: const {'L4': 'Kamrej'},
        seatDrops: const {'L4': 'Vyara'},
        pickedSeats: const ['L3'],
      );

      final decoded = Ticket.fromJson(ticket.toJson());
      expect(decoded, equals(ticket));
      expect(decoded.boardingForSeat('L3'), equals('Varachha'));
      expect(decoded.boardingForSeat('L4'), equals('Kamrej'));
      expect(decoded.dropForSeat('L3'), equals('Bardoli'));
      expect(decoded.dropForSeat('L4'), equals('Vyara'));
      expect(decoded.isSeatPicked('L3'), isTrue);
      expect(decoded.isSeatPicked('L4'), isFalse);
      expect(decoded.isFullyPicked, isFalse);
    });

    test('Segment-wise seat booking frees seat after drop stop and supports per-seat boarding overrides', () {
      final route = SeedDataService.suratBardoliRoute;
      final t1 = Ticket(
        id: 'T-S1',
        tenantId: 'T1',
        tripId: 'TR-S',
        passengerName: 'Passenger A',
        passengerPhone: '9999999999',
        seatNumber: 'L3',
        boardingPoint: 'Surat Central', // index 0
        dropPoint: 'Kamrej', // index 5
        qrHash: 'T-S1',
        isScanned: false,
        bookedAt: DateTime.now(),
      );
      final t2 = Ticket(
        id: 'T-S2',
        tenantId: 'T1',
        tripId: 'TR-S',
        passengerName: 'Passenger B',
        passengerPhone: '8888888888',
        seatNumber: 'L4',
        boardingPoint: 'Varachha', // index 2 (default), L4 overrides to Kamrej (5)
        dropPoint: 'Vyara', // index 7
        qrHash: 'T-S2',
        isScanned: false,
        bookedAt: DateTime.now(),
        seatBoardings: const {'L4': 'Kamrej'},
      );

      // Kamrej (5) -> Vyara (7): L3 dropped at Kamrej, so L3 is AVAILABLE! L4 overlaps -> BOOKED.
      final bookedAfterKamrej = FirestoreService.computeBookedSeatsForSegment(
        tickets: [t1, t2],
        route: route,
        boardingPoint: 'Kamrej',
        dropPoint: 'Vyara',
      );
      expect(bookedAfterKamrej, isNot(contains('L3')));
      expect(bookedAfterKamrej, contains('L4'));

      // Surat Central (0) -> Kamrej (5): L3 overlaps -> BOOKED; L4 starts at Kamrej -> AVAILABLE!
      final bookedBeforeKamrej = FirestoreService.computeBookedSeatsForSegment(
        tickets: [t1, t2],
        route: route,
        boardingPoint: 'Surat Central',
        dropPoint: 'Kamrej',
      );
      expect(bookedBeforeKamrej, contains('L3'));
      expect(bookedBeforeKamrej, isNot(contains('L4')));
    });

    test('markSeatPicked tracks partial picks and sets isScanned once all seats picked', () async {
      final fs = FirestoreService.instance;
      await fs.saveTicket(
        Ticket(
          id: 'TICK-PARTIAL',
          tenantId: 'T1',
          tripId: 'TR-PARTIAL',
          passengerName: 'Kiranbhai',
          passengerPhone: '9876501234',
          seatNumber: 'L3, L4',
          boardingPoint: 'Varachha',
          dropPoint: 'Bardoli',
          qrHash: 'TICK-PARTIAL',
          isScanned: false,
          bookedAt: DateTime.now(),
          seatBoardings: const {'L4': 'Kamrej'},
        ),
      );

      await fs.markSeatPicked('TICK-PARTIAL', 'L3', picked: true);
      final afterFirst = await fs.getTicket('TICK-PARTIAL');
      expect(afterFirst?.isSeatPicked('L3'), isTrue);
      expect(afterFirst?.isSeatPicked('L4'), isFalse);
      expect(afterFirst?.isScanned, isFalse);

      await fs.markSeatPicked('TICK-PARTIAL', 'L4', picked: true);
      final afterSecond = await fs.getTicket('TICK-PARTIAL');
      expect(afterSecond?.isFullyPicked, isTrue);
      expect(afterSecond?.isScanned, isTrue);
    });

    test('evaluateNearestStopAlert fires multilingual EN/GU/HI pickup & drop alerts and deduplicates', () {
      final route = SeedDataService.suratBardoliRoute;
      final kamrejStop = route.stops.firstWhere((s) => s.name == 'Kamrej');
      final bardoliStop = route.stops.firstWhere((s) => s.name == 'Bardoli');

      final ticket = Ticket(
        id: 'TICK-ALERT-1',
        tenantId: 'T1',
        tripId: 'TR-ALERT',
        passengerName: 'Rameshbhai',
        passengerPhone: '9898989898',
        seatNumber: 'L3, L4',
        boardingPoint: 'Varachha',
        dropPoint: 'Bardoli',
        qrHash: 'TICK-ALERT-1',
        isScanned: false,
        bookedAt: DateTime.now(),
        seatBoardings: const {'L4': 'Kamrej'},
        pickedSeats: const ['L3'], // L3 already boarded; L4 pending at Kamrej
      );

      // Approaching Kamrej in Gujarati: only pending seat L4 should alert
      final guAlert = CrewStopAlertService.evaluateNearestStopAlert(
        tripId: 'TR-ALERT',
        route: route,
        tickets: [ticket],
        busLat: kamrejStop.latitude + 0.004, // ~440 m away
        busLng: kamrejStop.longitude,
        droppedSeatKeys: const {},
        alreadyNotifiedKeys: const {},
        l10n: const AppL10n(AppLanguage.gu),
      );
      expect(guAlert, isNotNull);
      expect(guAlert!.kind, equals(StopAlertKind.pickup));
      expect(guAlert.title, contains('આગળ પિકઅપ'));
      expect(guAlert.title, contains('કામરેજ'));
      expect(guAlert.targets.map((e) => e.seat).toList(), equals(['L4']));

      // Payload JSON survives background/killed app roundtrip
      final restored = CrewStopAlert.fromPayloadJson(guAlert.toPayloadJson());
      expect(restored?.tripId, equals('TR-ALERT'));
      expect(restored?.kind, equals(StopAlertKind.pickup));
      expect(restored?.targets.first.seat, equals('L4'));

      // Deduplicated if stop key is already notified
      final deduped = CrewStopAlertService.evaluateNearestStopAlert(
        tripId: 'TR-ALERT',
        route: route,
        tickets: [ticket],
        busLat: kamrejStop.latitude,
        busLng: kamrejStop.longitude,
        droppedSeatKeys: const {},
        alreadyNotifiedKeys: {guAlert.key},
        l10n: const AppL10n(AppLanguage.hi),
      );
      expect(deduped, isNull);

      // Approaching Bardoli in Hindi: L3 is picked and dropping at Bardoli
      final hiDrop = CrewStopAlertService.evaluateNearestStopAlert(
        tripId: 'TR-ALERT',
        route: route,
        tickets: [ticket],
        busLat: bardoliStop.latitude + 0.003,
        busLng: bardoliStop.longitude,
        droppedSeatKeys: const {},
        alreadyNotifiedKeys: const {},
        l10n: const AppL10n(AppLanguage.hi),
      );
      expect(hiDrop, isNotNull);
      expect(hiDrop!.kind, equals(StopAlertKind.drop));
      expect(hiDrop.title, contains('अगला ड्रॉप'));
      expect(hiDrop.targets.map((e) => e.seat).toList(), equals(['L3']));

      // Once marked dropped, drop alert no longer fires
      final afterDropped = CrewStopAlertService.evaluateNearestStopAlert(
        tripId: 'TR-ALERT',
        route: route,
        tickets: [ticket],
        busLat: bardoliStop.latitude,
        busLng: bardoliStop.longitude,
        droppedSeatKeys: {'TR-ALERT|TICK-ALERT-1|L3'},
        alreadyNotifiedKeys: const {},
        l10n: const AppL10n(AppLanguage.en),
      );
      expect(afterDropped, isNull);
    });

    testWidgets('PassengerChartScreen groups per-seat boardings cleanly and CrewStopAlertBannerOverlay renders alert UI',
        (WidgetTester tester) async {
      final fs = FirestoreService.instance;
      const tripId = 'TR-CHART-UI';
      await fs.saveTicket(
        Ticket(
          id: 'TICK-CHART-1',
          tenantId: 'T1',
          tripId: tripId,
          passengerName: 'Maheshbhai Desai',
          passengerPhone: '9876543210',
          seatNumber: 'L3, L4',
          boardingPoint: 'Varachha',
          dropPoint: 'Bardoli',
          qrHash: 'TICK-CHART-1',
          isScanned: false,
          bookedAt: DateTime.now(),
          seatBoardings: const {'L4': 'Kamrej'},
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CrewStopAlertBannerOverlay(
            child: PassengerChartScreen(tripId: tripId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both boarding stops from the single L3,L4 ticket appear separately
      expect(find.text('Varachha'), findsOneWidget);
      expect(find.text('Kamrej'), findsOneWidget);
      expect(find.text('Mark Picked'), findsNWidgets(2));

      // Trigger foreground premium banner
      await CrewStopAlertService.instance.triggerStopNotification(
        CrewStopAlert(
          key: 'pickup:$tripId:S6',
          tripId: tripId,
          kind: StopAlertKind.pickup,
          stopName: 'Kamrej',
          distanceMeters: 1200,
          targets: [
            CrewStopSeatTarget(
              ticket: Ticket(
                id: 'TICK-CHART-1',
                tenantId: 'T1',
                tripId: tripId,
                passengerName: 'Maheshbhai Desai',
                passengerPhone: '9876543210',
                seatNumber: 'L4',
                qrHash: 'TICK-CHART-1',
                isScanned: false,
                bookedAt: DateTime.now(),
              ),
              seat: 'L4',
              passengerName: 'Maheshbhai Desai',
              passengerPhone: '9876543210',
            ),
          ],
          title: 'Next Pickup: Kamrej',
          body: '1 pending to board',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Next Pickup: Kamrej'), findsOneWidget);
      expect(find.text('Open Memo'), findsOneWidget);

      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('Next Pickup: Kamrej'), findsNothing);
    });
  });
}
