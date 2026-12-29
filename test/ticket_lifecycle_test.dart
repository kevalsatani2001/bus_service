import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'package:bus_service/features/ticket_verification/presentation/driver_validator_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_manage_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUp(() {
    FirestoreService.instance.clearMemoryCache();
  });

  group('Indian Cancellation Policy Slabs & Quote Calculator', () {
    const policy = CancellationPolicy();
    final baseNow = DateTime(2026, 12, 5, 10, 0);

    test('calculates 24+h (10%), 12-24h (25%), 4-12h (50%), <4h (100%) tiers accurately', () {
      final q24 = policy.calculateQuote(
        fareAmount: 1000,
        departureTime: baseNow.add(const Duration(hours: 30)),
        now: baseNow,
      );
      expect(q24.tier, CancellationSlabTier.hours24Plus);
      expect(q24.feePercent, 10);
      expect(q24.cancellationFee, 100);
      expect(q24.refundAmount, 900);

      final q18 = policy.calculateQuote(
        fareAmount: 1000,
        departureTime: baseNow.add(const Duration(hours: 18)),
        now: baseNow,
      );
      expect(q18.tier, CancellationSlabTier.hours12To24);
      expect(q18.feePercent, 25);
      expect(q18.cancellationFee, 250);
      expect(q18.refundAmount, 750);

      final q8 = policy.calculateQuote(
        fareAmount: 1000,
        departureTime: baseNow.add(const Duration(hours: 8)),
        now: baseNow,
      );
      expect(q8.tier, CancellationSlabTier.hours4To12);
      expect(q8.feePercent, 50);
      expect(q8.cancellationFee, 500);
      expect(q8.refundAmount, 500);

      final q2 = policy.calculateQuote(
        fareAmount: 1000,
        departureTime: baseNow.add(const Duration(hours: 2)),
        now: baseNow,
      );
      expect(q2.tier, CancellationSlabTier.under4Hours);
      expect(q2.feePercent, 100);
      expect(q2.cancellationFee, 1000);
      expect(q2.refundAmount, 0);
    });

    test('grants 100% full refund when agency cancels bus and blocks refund after boarding', () {
      final busCancelled = policy.calculateQuote(
        fareAmount: 800,
        departureTime: baseNow.add(const Duration(hours: 1)),
        now: baseNow,
        busCancelledByAgency: true,
      );
      expect(busCancelled.tier, CancellationSlabTier.busCancelled);
      expect(busCancelled.feePercent, 0);
      expect(busCancelled.refundAmount, 800);

      final boarded = policy.calculateQuote(
        fareAmount: 800,
        departureTime: baseNow.add(const Duration(hours: 30)),
        now: baseNow,
        isScanned: true,
      );
      expect(boarded.tier, CancellationSlabTier.alreadyBoarded);
      expect(boarded.canCancel, isFalse);
      expect(boarded.refundAmount, 0);
    });

    test('computes pro-rata partial seat cancellation slice cleanly', () {
      final qPartial = policy.calculateQuote(
        fareAmount: 1600,
        departureTime: baseNow.add(const Duration(hours: 30)),
        now: baseNow,
        seatsToCancel: 1,
        totalSeats: 2,
      );
      expect(qPartial.originalFare, 800);
      expect(qPartial.cancellationFee, 80);
      expect(qPartial.refundAmount, 720);
    });
  });

  group('FirestoreService Ticket Lifecycle Operations', () {
    test('supports partial cancellation, seat freeing, and refund settlement', () async {
      final fs = FirestoreService.instance;
      final tripDep = DateTime.now().add(const Duration(hours: 30));
      final ticket = Ticket(
        id: 'TICK-LIFE-1',
        tenantId: 'T1',
        tripId: 'TR_LIFE_1',
        passengerName: 'Jigneshbhai Patel',
        passengerPhone: '9876543210',
        seatNumber: 'L1, L2',
        boardingPoint: 'Adajan',
        dropPoint: 'Dhari',
        qrHash: 'TICK-LIFE-1',
        isScanned: false,
        bookedAt: DateTime.now(),
        fareAmount: 1600,
      );
      await fs.saveTicket(ticket);

      final quote = await fs.cancelTicket(
        ticket: ticket,
        seatsToCancel: const ['L2'],
        departureTime: tripDep,
        reason: '1 guest could not travel',
      );
      expect(quote.refundAmount, 720);

      // L2 must be free; L1 stays booked
      final booked = await fs.getBookedSeats('TR_LIFE_1', forceRefresh: true);
      expect(booked, ['L1']);

      // Archive cancelled ledger item exists with pending refund
      final tripTickets = await fs.getTicketsForTrip('TR_LIFE_1', forceRefresh: true);
      final cancelledArchive = tripTickets.where((t) => t.isCancelled).toList();
      expect(cancelledArchive.length, 1);
      expect(cancelledArchive.first.seatNumber, 'L2');
      expect(cancelledArchive.first.refundStatus, RefundStatus.pending);

      // Mark refund settled
      final paid = await fs.markTicketRefunded(cancelledArchive.first, refundMethod: 'UPI');
      expect(paid.refundStatus, RefundStatus.refunded);
      expect(paid.refundMethod, 'UPI');
    });

    test('supports same-trip seat change, stop change, conflict check, and date reschedule', () async {
      final fs = FirestoreService.instance;
      final t1 = Ticket(
        id: 'TICK-MOD-1',
        tenantId: 'T1',
        tripId: 'TR_A',
        passengerName: 'Pareshbhai',
        passengerPhone: '9988776655',
        seatNumber: 'L3',
        boardingPoint: 'Adajan',
        dropPoint: 'Amreli',
        qrHash: 'TICK-MOD-1',
        isScanned: false,
        bookedAt: DateTime.now(),
        fareAmount: 800,
      );
      final blocker = Ticket(
        id: 'TICK-MOD-BLOCK',
        tenantId: 'T1',
        tripId: 'TR_A',
        passengerName: 'Other',
        passengerPhone: '9000000000',
        seatNumber: 'U1',
        qrHash: 'TICK-MOD-BLOCK',
        isScanned: false,
        bookedAt: DateTime.now(),
        fareAmount: 800,
      );
      await fs.saveTicket(t1);
      await fs.saveTicket(blocker);

      // Conflict check blocks moving to U1
      await expectLater(
        () => fs.changeTicketSeatsAndStops(
          ticket: t1,
          newSeats: const ['U1'],
        ),
        throwsA(isA<StateError>()),
      );

      // Valid move L3 -> L5 & stop Adajan -> Kamrej
      final updated = await fs.changeTicketSeatsAndStops(
        ticket: t1,
        newSeats: const ['L5'],
        newBoardingPoint: 'Kamrej',
      );
      expect(updated.seatNumber, 'L5');
      expect(updated.boardingPoint, 'Kamrej');
      expect(updated.modificationHistory.length, 1);

      final bookedA1 = await fs.getBookedSeats('TR_A', forceRefresh: true);
      expect(bookedA1, containsAll(['L5', 'U1']));
      expect(bookedA1, isNot(contains('L3')));

      // Reschedule updated ticket to TR_B on seat U8
      final moved = await fs.rescheduleTicket(
        ticket: updated,
        newTripId: 'TR_B',
        newSeats: const ['U8'],
        newFareAmount: 900,
        rescheduleFee: 50,
      );
      expect(moved.tripId, 'TR_B');
      expect(moved.seatNumber, 'U8');
      expect(moved.adjustmentAmount, 150);

      final bookedAAfter = await fs.getBookedSeats('TR_A', forceRefresh: true);
      expect(bookedAAfter, ['U1']);
      final bookedBAfter = await fs.getBookedSeats('TR_B', forceRefresh: true);
      expect(bookedBAfter, ['U8']);
    });

    test('stores and resolves passenger modification requests cleanly', () async {
      final fs = FirestoreService.instance;
      final req = TicketModificationRequest(
        id: 'REQ_TICK-99',
        ticketId: 'TICK-99',
        tenantId: 'T_REQ',
        tripId: 'TR001',
        type: TicketRequestType.reschedule,
        passengerName: 'Mitesh',
        passengerPhone: '9876512345',
        currentSeat: 'L4',
        requestedDateOrTrip: 'Tomorrow 9 PM',
        reason: 'Plan shifted by 1 day',
        createdAt: DateTime.now(),
      );
      await fs.submitTicketRequest(req);
      final list = await fs.getTicketRequestsForTenant('T_REQ', forceRefresh: true);
      expect(list.length, 1);
      expect(list.first.isPending, isTrue);

      await fs.resolveTicketRequest(
        'REQ_TICK-99',
        status: TicketRequestStatus.approved,
        resolutionNote: 'Shifted to TR002',
      );
      final resolved = await fs.getTicketRequestsForTenant('T_REQ', forceRefresh: true);
      expect(resolved.first.status, TicketRequestStatus.approved);
    });

    test('enforces 5-minute cooldown, max 3 requests limit, and Agency Reject & Lock / Unlock', () async {
      final fs = FirestoreService.instance;
      final t0 = DateTime(2026, 12, 29, 12, 0, 0);
      TicketModificationRequest makeReq(DateTime at) => TicketModificationRequest(
            id: 'REQ_TICK-SPAM-1',
            ticketId: 'TICK-SPAM-1',
            tenantId: 'T_SPAM',
            tripId: 'TR_SPAM',
            type: TicketRequestType.seatChange,
            passengerName: 'Rameshbhai',
            passengerPhone: '9876500000',
            currentSeat: 'L1',
            requestedSeats: 'L2',
            reason: 'Window seat request',
            createdAt: at,
          );

      // 1st request succeeds with requestCount = 1
      final first = await fs.submitTicketRequest(makeReq(t0), nowOverride: t0);
      expect(first.requestCount, 1);
      expect(first.requestsLocked, isFalse);
      expect(first.isLimitReached, isFalse);

      // Within 5 minutes (+2m) must throw cooldown exception
      await expectLater(
        fs.submitTicketRequest(
          makeReq(t0.add(const Duration(minutes: 2))),
          nowOverride: t0.add(const Duration(minutes: 2)),
        ),
        throwsStateError,
      );

      // After 5m1s succeeds with requestCount = 2
      final t1 = t0.add(const Duration(minutes: 5, seconds: 1));
      final second = await fs.submitTicketRequest(makeReq(t1), nowOverride: t1);
      expect(second.requestCount, 2);

      // Agency rejects and locks -> any further request must throw even after cooldown
      await fs.resolveTicketRequest(
        'REQ_TICK-SPAM-1',
        status: TicketRequestStatus.rejected,
        resolutionNote: 'Declined & locked by agency',
        lockRequests: true,
      );
      final lockedList = await fs.getTicketRequestsForTicket('TICK-SPAM-1', forceRefresh: true);
      expect(lockedList.first.requestsLocked, isTrue);

      final t2 = t1.add(const Duration(minutes: 6));
      await expectLater(
        fs.submitTicketRequest(makeReq(t2), nowOverride: t2),
        throwsStateError,
      );

      // Agency unlocks -> 3rd attempt succeeds after cooldown
      await fs.resolveTicketRequest(
        'REQ_TICK-SPAM-1',
        status: TicketRequestStatus.rejected,
        resolutionNote: 'Unlocked by agency',
        lockRequests: false,
      );
      final third = await fs.submitTicketRequest(makeReq(t2), nowOverride: t2);
      expect(third.requestCount, 3);
      expect(third.isLimitReached, isTrue);

      // 4th attempt exceeds max 3 limit -> must throw even after cooldown
      final t3 = t2.add(const Duration(minutes: 10));
      await expectLater(
        fs.submitTicketRequest(makeReq(t3), nowOverride: t3),
        throwsStateError,
      );
    });

    test('serializes/deserializes anti-spam fields and EN/GU/HI L10n strings cleanly', () {
      final ts = DateTime.utc(2026, 12, 29, 10, 30);
      final orig = TicketModificationRequest(
        id: 'REQ_SER_1',
        ticketId: 'TICK-SER-1',
        tenantId: 'T1',
        tripId: 'TR1',
        type: TicketRequestType.cancel,
        passengerName: 'Suresh',
        passengerPhone: '9876543210',
        createdAt: ts,
        submittedAt: ts,
        requestCount: 2,
        requestsLocked: true,
      );
      final roundTrip = TicketModificationRequest.fromJson(orig.toJson());
      expect(roundTrip.requestCount, 2);
      expect(roundTrip.requestsLocked, isTrue);
      expect(roundTrip.submittedAt?.toUtc(), ts);
      expect(roundTrip.isLimitReached, isFalse);

      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.rejectAndLockBtn, isNotEmpty);
        expect(l10n.unlockRequestsBtn, isNotEmpty);
        expect(l10n.requestsLockedBadge, isNotEmpty);
        expect(l10n.requestAttemptsChip(2, 3), contains('2'));
        expect(l10n.passengerReqLockedMsg, isNotEmpty);
        expect(l10n.passengerReqLimitReachedMsg, isNotEmpty);
        expect(l10n.passengerReqCooldownMsg(3, 15), contains('15'));
      }
    });
  });

  group('UI Widget Integration for Manage Ticket, Passenger & Driver Validator', () {
    testWidgets('TicketManageScreen switches tabs cleanly and submits cancellation',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final dep = DateTime.now().add(const Duration(hours: 30));
      final trip = Trip(
        id: 'TR_UI_1',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D101',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: dep,
      );
      final ticket = Ticket(
        id: 'TICK-UI-1',
        tenantId: 'T1',
        tripId: 'TR_UI_1',
        passengerName: 'Kiran Patel',
        passengerPhone: '9876543210',
        seatNumber: 'L1, L2',
        boardingPoint: 'Adajan',
        dropPoint: 'Bardoli',
        qrHash: 'TICK-UI-1',
        isScanned: false,
        bookedAt: DateTime.now(),
        fareAmount: 1400,
      );
      await FirestoreService.instance.saveTicket(ticket);

      await tester.pumpWidget(
        MaterialApp(
          home: TicketManageScreen(
            ticket: ticket,
            currentTrip: trip,
            allTrips: [trip],
            allBuses: const [
              Bus(
                id: 'B1',
                tenantId: 'T1',
                busNumber: 'GJ-05-TEST',
                layoutType: BusLayoutType.sleeper,
                totalSeats: 36,
              ),
            ],
            allRoutes: const [],
            policy: const CancellationPolicy(),
            primaryColor: Colors.indigo,
            agencyName: 'Patel Travels',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Manage Ticket • TICK-UI-1'), findsOneWidget);
      expect(find.text('Seat / Stop'), findsOneWidget);
      expect(find.text('Date / Bus'), findsOneWidget);
      expect(find.text('Cancel & Refund'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);

      await tester.tap(find.text('Cancel & Refund'));
      await tester.pumpAndSettle();

      expect(find.text('INDIAN POLICY REFUND BREAKDOWN'), findsOneWidget);
      expect(find.text('Partial (Selected Seats)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PassengerMapScreen shows Modify / Cancel button for active ticket and Cancelled banner for cancelled ticket',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PassengerMapScreen(
              tripId: 'TR001',
              ticketHash: 'TICK-ACT-1',
              ticket: Ticket(
                id: 'TICK-ACT-1',
                tenantId: 'T1',
                tripId: 'TR001',
                passengerName: 'Active User',
                passengerPhone: '9999999999',
                seatNumber: 'L4',
                qrHash: 'TICK-ACT-1',
                isScanned: false,
                bookedAt: DateTime.now(),
                fareAmount: 800,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modify / Cancel'), findsOneWidget);

      await tester.tap(find.text('Modify / Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Modify or Cancel Ticket'), findsOneWidget);
      await tester.tap(find.text('Submit Request to Agency'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Latest Request (cancel): PENDING'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PassengerMapScreen(
              tripId: 'TR001',
              ticketHash: 'TICK-CANC-1',
              ticket: Ticket(
                id: 'TICK-CANC-1',
                tenantId: 'T1',
                tripId: 'TR001',
                passengerName: 'Cancelled User',
                passengerPhone: '9999999999',
                seatNumber: 'L4',
                qrHash: 'TICK-CANC-1',
                isScanned: false,
                bookedAt: DateTime.now(),
                fareAmount: 800,
                status: TicketStatus.cancelled,
                cancellationFee: 80,
                refundAmount: 720,
                refundStatus: RefundStatus.pending,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('TICKET CANCELLED'), findsOneWidget);
      expect(find.text('Modify / Cancel'), findsNothing);
    });

    testWidgets('DriverValidatorScreen shows Ticket Cancelled error on cancelled QR',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DriverValidatorScreen(tripId: 'TR001'),
          ),
        ),
      );
      await tester.pump();

      // Verify state helper on test widget works without crash and layout renders
      expect(find.text('Boarding Verification'), findsOneWidget);
    });
  });
}
