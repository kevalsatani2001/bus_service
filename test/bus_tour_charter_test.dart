import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/tour_charter_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BusCharterBooking model & UserStaff.charterCommissionPercent', () {
    test('coversDate & overlapsRange check inclusive calendar dates cleanly', () {
      final charter = BusCharterBooking(
        id: 'chr_1',
        busId: 'B1',
        tenantId: 'T1',
        startDate: DateTime(2026, 5, 10, 8, 30),
        endDate: DateTime(2026, 5, 12, 20, 0),
        customerName: 'Ramesh Bhai',
        customerPhone: '9988776655',
        destination: 'Surat - Somnath Tour',
        totalAmount: 90000,
        advancePaid: 25000,
        commissionPercent: 12,
        commissionAmount: 10800,
        confirmedWithAgency: true,
        createdAt: DateTime(2026, 5, 1),
      );

      expect(charter.coversDate(DateTime(2026, 5, 9)), isFalse);
      expect(charter.coversDate(DateTime(2026, 5, 10, 23, 59)), isTrue);
      expect(charter.coversDate(DateTime(2026, 5, 11)), isTrue);
      expect(charter.coversDate(DateTime(2026, 5, 12, 0, 0)), isTrue);
      expect(charter.coversDate(DateTime(2026, 5, 13)), isFalse);

      expect(
        charter.overlapsRange(DateTime(2026, 5, 8), DateTime(2026, 5, 10)),
        isTrue,
      );
      expect(
        charter.overlapsRange(DateTime(2026, 5, 12), DateTime(2026, 5, 15)),
        isTrue,
      );
      expect(
        charter.overlapsRange(DateTime(2026, 5, 1), DateTime(2026, 5, 9)),
        isFalse,
      );
      expect(charter.balanceDue, 65000);
      expect(charter.agencyPayable, 79200);

      final bus = Bus(
        id: 'B1',
        busNumber: 'GJ-05-TC-1001',
        tenantId: 'T1',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
        charterBookings: [charter],
      );
      final restored = Bus.fromJson(bus.toJson());
      expect(restored.charterBookings, hasLength(1));
      expect(restored.activeCharterForDate(DateTime(2026, 5, 11))?.id, 'chr_1');
    });

    test('UserStaff serializes and preserves charterCommissionPercent', () {
      const branch = UserStaff(
        uid: 'BR101',
        name: 'Kiran Counter',
        phone: '9876500099',
        role: UserRole.branch,
        tenantId: 'T1',
        branchName: 'Katargam Office',
        branchCity: 'Surat',
        commissionPercent: 10,
        charterCommissionPercent: 15,
      );
      final roundtrip = UserStaff.fromJson(branch.toJson());
      expect(roundtrip.commissionPercent, 10);
      expect(roundtrip.charterCommissionPercent, 15);
      expect(
        roundtrip.copyWith(charterCommissionPercent: 18).charterCommissionPercent,
        18,
      );
    });
  });

  group('FirestoreService Tour Charter locks & settlement', () {
    test('bookBusCharter enforces deposit limit, date overlaps, seat conflicts, and locks addTrip/saveTicket', () async {
      final fs = FirestoreService.instance;
      const tenantId = 'T_TOUR';
      const busId = 'BUS_TOUR_1';
      await fs.addBus(const Bus(
        id: busId,
        busNumber: 'GJ-05-ZZ-7777',
        tenantId: tenantId,
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      ));
      await fs.saveRoute(const BusRoute(
        id: 'R_TOUR_1',
        tenantId: tenantId,
        name: 'Surat - Rajkot',
        origin: 'Surat',
        destination: 'Rajkot',
        stops: [
          RouteStop(
            id: 'S1',
            name: 'Surat',
            nameGuj: 'સુરત',
            latitude: 21.17,
            longitude: 72.83,
            orderIndex: 0,
            estimatedMinutesFromOrigin: 0,
          ),
          RouteStop(
            id: 'S2',
            name: 'Rajkot',
            nameGuj: 'રાજકોટ',
            latitude: 22.30,
            longitude: 70.80,
            orderIndex: 1,
            estimatedMinutesFromOrigin: 420,
          ),
        ],
      ));

      // Schedule a future regular trip WITH a booked seat on May 20
      final may20Trip = Trip(
        id: 'TR_MAY20',
        tenantId: tenantId,
        busId: busId,
        driverId: 'D1',
        routeId: 'R_TOUR_1',
        status: TripStatus.scheduled,
        startDateTime: DateTime(2026, 5, 20, 22, 0),
      );
      await fs.addTrip(may20Trip, busNumber: 'GJ-05-ZZ-7777');
      await fs.saveTicket(Ticket(
        id: 'TK_MAY20_1',
        tenantId: tenantId,
        tripId: 'TR_MAY20',
        seatNumber: 'L1',
        passengerName: 'Sitaben',
        passengerPhone: '9825011111',
        boardingPoint: 'Surat',
        dropPoint: 'Rajkot',
        qrHash: 'TK_MAY20_1',
        isScanned: false,
        fareAmount: 800,
        paidAmount: 800,
        bookedAt: DateTime(2026, 5, 1),
      ));

      // 1. Over-deposit fails
      await expectLater(
        () => fs.bookBusCharter(
          tenantId: tenantId,
          busId: busId,
          startDate: DateTime(2026, 5, 25),
          endDate: DateTime(2026, 5, 27),
          customerName: 'Mahesh Patel',
          customerPhone: '9898012345',
          destination: 'Dwarka Tour',
          totalAmount: 100000,
          advancePaid: 105000,
          commissionPercent: 15,
          confirmedWithAgency: true,
        ),
        throwsA(isA<Exception>()),
      );

      // 2. Charter overlapping May 20 (which already has a booked seat) fails
      await expectLater(
        () => fs.bookBusCharter(
          tenantId: tenantId,
          busId: busId,
          startDate: DateTime(2026, 5, 19),
          endDate: DateTime(2026, 5, 21),
          customerName: 'Mahesh Patel',
          customerPhone: '9898012345',
          destination: 'Udaipur Tour',
          totalAmount: 95000,
          advancePaid: 20000,
          commissionPercent: 15,
          confirmedWithAgency: true,
        ),
        throwsA(isA<Exception>()),
      );

      // 3. Valid charter May 25-27 succeeds and computes 15% commission = ₹15,000
      final bookedBus = await fs.bookBusCharter(
        tenantId: tenantId,
        busId: busId,
        startDate: DateTime(2026, 5, 25),
        endDate: DateTime(2026, 5, 27),
        customerName: 'Mahesh Patel',
        customerPhone: '9898012345',
        destination: 'Dwarka Somnath Tour',
        totalAmount: 100000,
        advancePaid: 25000,
        commissionPercent: 15,
        branchId: 'BR_1',
        branchName: 'Varachha Branch',
        confirmedWithAgency: true,
      );
      final charter = bookedBus.activeCharters.single;
      expect(charter.commissionAmount, 15000);
      expect(charter.balanceDue, 75000);
      expect(charter.agencyPayable, 85000);

      // 4. Overlapping charter fails
      await expectLater(
        () => fs.bookBusCharter(
          tenantId: tenantId,
          busId: busId,
          startDate: DateTime(2026, 5, 26),
          endDate: DateTime(2026, 5, 28),
          customerName: 'Other Group',
          customerPhone: '9876543210',
          destination: 'Ambaji',
          totalAmount: 60000,
          confirmedWithAgency: true,
        ),
        throwsA(isA<Exception>()),
      );

      // 5. Creating a scheduled trip on chartered date fails
      await expectLater(
        () => fs.addTrip(
          Trip(
            id: 'TR_CONFLICT',
            tenantId: tenantId,
            busId: busId,
            driverId: 'D1',
            routeId: 'R_TOUR_1',
            status: TripStatus.scheduled,
            startDateTime: DateTime(2026, 5, 26, 21, 0),
          ),
        ),
        throwsA(isA<Exception>()),
      );

      // 6. If a trip existed BEFORE the charter (with 0 seats), booking a seat now MUST fail
      final unbookedTrip = Trip(
        id: 'TR_PREEXISTING',
        tenantId: tenantId,
        busId: busId,
        driverId: 'D1',
        routeId: 'R_TOUR_1',
        status: TripStatus.scheduled,
        startDateTime: DateTime(2026, 5, 29, 21, 0),
      );
      await fs.addTrip(unbookedTrip, busNumber: 'GJ-05-ZZ-7777');
      await fs.bookBusCharter(
        tenantId: tenantId,
        busId: busId,
        startDate: DateTime(2026, 5, 29),
        endDate: DateTime(2026, 5, 29),
        customerName: 'One Day Wedding',
        customerPhone: '9876511122',
        destination: 'Saputara',
        totalAmount: 40000,
        advancePaid: 10000,
        commissionPercent: 10,
      );
      await expectLater(
        () => fs.saveTicket(Ticket(
          id: 'TK_BLOCKED',
          tenantId: tenantId,
          tripId: 'TR_PREEXISTING',
          seatNumber: 'L2',
          passengerName: 'Blocked',
          passengerPhone: '9000011111',
          boardingPoint: 'Surat',
          dropPoint: 'Rajkot',
          qrHash: 'TK_BLOCKED',
          isScanned: false,
          fareAmount: 700,
          paidAmount: 700,
          bookedAt: DateTime(2026, 5, 2),
        )),
        throwsA(isA<Exception>()),
      );

      // 7. Collect balance & cancel frees the date
      final afterCollect = await fs.collectCharterBalance(
        tenantId: tenantId,
        busId: busId,
        charterId: charter.id,
        additionalPaid: 50000,
      );
      expect(
        afterCollect.charterBookings.firstWhere((c) => c.id == charter.id).balanceDue,
        25000,
      );
      final afterCancel = await fs.cancelBusCharter(
        tenantId: tenantId,
        busId: busId,
        charterId: charter.id,
      );
      expect(afterCancel.activeCharterForDate(DateTime(2026, 5, 26)), isNull);
    });
  });

  group('TourCharterTab & TicketBookingForm Charter UI widgets', () {
    testWidgets('Branch mode shows mandatory Agency Call instruction, locked 15% Tour Comm, and blocks submission until checkbox checked', (tester) async {
      final fs = FirestoreService.instance;
      const bus = Bus(
        id: 'B_UI_1',
        busNumber: 'GJ-05-TR-9900',
        tenantId: 'T_UI',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      await fs.addBus(bus);

      var refreshedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TourCharterTab(
              tenantId: 'T_UI',
              agencyName: 'Patel Travels',
              agencyPhone: '9876500001',
              buses: const [bus],
              primaryColor: Colors.indigo,
              isBranchMode: true,
              branchId: 'BR_UI',
              branchName: 'Varachha Peta',
              branchCharterCommissionPercent: 15,
              onChartersChanged: () => refreshedCount++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final l10n = AppL10n.english;
      expect(find.text(l10n.tourCallAgencyTitle), findsOneWidget);
      expect(find.textContaining('Call Main Agency (9876500001)'), findsOneWidget);
      expect(find.text('15%'), findsOneWidget);
      expect(find.text(l10n.tourConfirmAgencyCheckbox), findsOneWidget);

      // Trying to submit before checking the mandatory checkbox shows error & does NOT call onChartersChanged
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.passengerNameLabel),
        'Hiteshbhai',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.phoneNumberLabel),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.tourDestinationLabel),
        'Surat - Ambaji',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.tourTotalFareLabel),
        '80000',
      );
      await tester.pump();

      // Commission breakdown pill updates dynamically (15% of 80,000 = ₹12,000)
      expect(find.textContaining('₹12000'), findsOneWidget);

      final submitBtn = find.text(l10n.tourConfirmBookingBtn);
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text(l10n.tourConfirmAgencyRequiredErr), findsOneWidget);
      expect(refreshedCount, 0);

      // Check the mandatory checkbox & submit -> succeeds!
      final checkbox = find.byType(Checkbox);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pump();

      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(refreshedCount, 1);
    });

    testWidgets('TicketBookingForm displays Tour Charter Lock Banner when trip bus is chartered on trip date', (tester) async {
      final fs = FirestoreService.instance;
      const tenantId = 'T_LOCK_UI';
      final tripDate = DateTime(2026, 6, 15, 22, 0);
      await fs.addBus(const Bus(
        id: 'B_LOCK',
        busNumber: 'GJ-05-LK-2026',
        tenantId: tenantId,
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      ));
      await fs.saveRoute(const BusRoute(
        id: 'R_LK',
        tenantId: tenantId,
        name: 'Surat - Abu',
        origin: 'Surat',
        destination: 'Abu',
        stops: [
          RouteStop(
            id: 'SL1',
            name: 'Surat',
            nameGuj: 'સુરત',
            latitude: 21.17,
            longitude: 72.83,
            orderIndex: 0,
            estimatedMinutesFromOrigin: 0,
          ),
          RouteStop(
            id: 'SL2',
            name: 'Abu',
            nameGuj: 'આબુ',
            latitude: 24.59,
            longitude: 72.71,
            orderIndex: 1,
            estimatedMinutesFromOrigin: 360,
          ),
        ],
      ));
      await fs.addTrip(Trip(
        id: 'TR_LK',
        tenantId: tenantId,
        busId: 'B_LOCK',
        driverId: 'D1',
        routeId: 'R_LK',
        status: TripStatus.scheduled,
        startDateTime: tripDate,
        seatFare: 800,
      ));
      await fs.bookBusCharter(
        tenantId: tenantId,
        busId: 'B_LOCK',
        startDate: DateTime(2026, 6, 14),
        endDate: DateTime(2026, 6, 16),
        customerName: 'Tour Group',
        customerPhone: '9988776655',
        destination: 'Mount Abu Retreat',
        totalAmount: 110000,
        confirmedWithAgency: true,
      );

      final authBloc = AuthBloc(
        initialSession: const AuthUserSession(
          uid: 'BR_LK',
          name: 'Branch',
          phone: '9999900000',
          role: UserRole.branch,
          tenantId: tenantId,
          branchName: 'Adajan Branch',
          branchCommissionPercent: 10,
          branchCharterCommissionPercent: 12,
        ),
      );

      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: authBloc,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TicketBookingForm(tenantId: tenantId),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Trip dropdown and pick TR_LK
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Surat - Abu').last);
      await tester.pumpAndSettle();

      final l10n = AppL10n.english;
      expect(find.text(l10n.tourLockedBannerTitle), findsAtLeastNWidgets(1));
      expect(find.textContaining('Mount Abu Retreat'), findsAtLeastNWidgets(1));
    });
  });
}
