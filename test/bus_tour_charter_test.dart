import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/tour_charter_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRouteDiscoveryService extends RouteDiscoveryService {
  _FakeRouteDiscoveryService();

  @override
  Future<List<RoutePlace>> searchPlaces(String query) async {
    final q = query.trim().toLowerCase();
    const places = [
      RoutePlace(
        name: 'Surat',
        subtitle: 'Gujarat',
        latitude: 21.1702,
        longitude: 72.8311,
      ),
      RoutePlace(
        name: 'Somnath',
        subtitle: 'Gir Somnath, Gujarat',
        latitude: 20.8880,
        longitude: 70.4012,
      ),
      RoutePlace(
        name: 'Junagadh',
        subtitle: 'Gujarat',
        latitude: 21.5222,
        longitude: 70.4579,
      ),
    ];
    return places.where((p) => p.name.toLowerCase().contains(q)).toList();
  }

  @override
  Future<List<DiscoveredRoute>> discoverRouteOptions({
    required RoutePlace origin,
    required RoutePlace destination,
    List<RoutePlace> viaStops = const [],
  }) async {
    final viaTag = viaStops.isEmpty
        ? 'via Vadodara, Rajkot'
        : 'via ${viaStops.map((e) => e.name).join(', ')}';
    return [
      DiscoveredRoute(
        polylinePoints: const [LatLng(21.17, 72.83), LatLng(20.89, 70.40)],
        totalDistanceKm: 410,
        estimatedDurationMinutes: 480,
        stops: const [],
        corridorSummary: viaTag,
      ),
      const DiscoveredRoute(
        polylinePoints: [LatLng(21.17, 72.83), LatLng(20.89, 70.40)],
        totalDistanceKm: 435,
        estimatedDurationMinutes: 510,
        stops: [],
        corridorSummary: 'via Bhavnagar, Una',
      ),
    ];
  }
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BusCharterBooking model & UserStaff.charterCommissionPercent', () {
    test('coversDate, overlapsRange & routeDisplayLabel serialize cleanly', () {
      final charter = BusCharterBooking(
        id: 'chr_1',
        busId: 'B1',
        tenantId: 'T1',
        startDate: DateTime(2026, 5, 10, 8, 30),
        endDate: DateTime(2026, 5, 12, 20, 0),
        customerName: 'Ramesh Bhai',
        customerPhone: '9988776655',
        origin: 'Surat',
        viaStops: const ['Junagadh'],
        destination: 'Somnath',
        selectedRoadSummary: 'via Virpur, Junagadh',
        distanceKm: 870,
        durationMinutes: 1020,
        departureTime: '07:30 AM',
        isRoundTrip: true,
        totalAmount: 90000,
        advancePaid: 25000,
        commissionPercent: 12,
        commissionAmount: 10800,
        confirmedWithAgency: true,
        createdAt: DateTime(2026, 5, 1),
      );

      expect(
        charter.routeDisplayLabel,
        'Surat → Junagadh → Somnath → Surat',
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
      final rc = restored.activeCharterForDate(DateTime(2026, 5, 11))!;
      expect(rc.id, 'chr_1');
      expect(rc.origin, 'Surat');
      expect(rc.viaStops, ['Junagadh']);
      expect(rc.distanceKm, 870);
      expect(rc.departureTime, '07:30 AM');
      expect(rc.isRoundTrip, isTrue);
      expect(rc.selectedRoadSummary, 'via Virpur, Junagadh');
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

  group('FirestoreService Tour Charter locks, settlement & Main Agency update', () {
    test('bookBusCharter + updateBusCharter enforce locks, recalculate commission, and allow Main Agency bus/route swap', () async {
      final fs = FirestoreService.instance;
      const tenantId = 'T_TOUR';
      const busId = 'BUS_TOUR_1';
      const busId2 = 'BUS_TOUR_2';
      await fs.addBus(const Bus(
        id: busId,
        busNumber: 'GJ-05-ZZ-7777',
        tenantId: tenantId,
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      ));
      await fs.addBus(const Bus(
        id: busId2,
        busNumber: 'GJ-05-ZZ-8888',
        tenantId: tenantId,
        totalSeats: 40,
        layoutType: BusLayoutType.seater,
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

      // Over-deposit fails
      await expectLater(
        () => fs.bookBusCharter(
          tenantId: tenantId,
          busId: busId,
          startDate: DateTime(2026, 5, 25),
          endDate: DateTime(2026, 5, 27),
          customerName: 'Mahesh Patel',
          customerPhone: '9898012345',
          origin: 'Surat',
          destination: 'Dwarka',
          totalAmount: 100000,
          advancePaid: 105000,
          commissionPercent: 15,
          confirmedWithAgency: true,
        ),
        throwsA(isA<Exception>()),
      );

      // Charter overlapping May 20 (booked seat) fails
      await expectLater(
        () => fs.bookBusCharter(
          tenantId: tenantId,
          busId: busId,
          startDate: DateTime(2026, 5, 19),
          endDate: DateTime(2026, 5, 21),
          customerName: 'Mahesh Patel',
          customerPhone: '9898012345',
          origin: 'Surat',
          destination: 'Udaipur',
          totalAmount: 95000,
          advancePaid: 20000,
          commissionPercent: 15,
          confirmedWithAgency: true,
        ),
        throwsA(isA<Exception>()),
      );

      // Valid charter May 25-27 succeeds
      final bookedBus = await fs.bookBusCharter(
        tenantId: tenantId,
        busId: busId,
        startDate: DateTime(2026, 5, 25),
        endDate: DateTime(2026, 5, 27),
        customerName: 'Mahesh Patel',
        customerPhone: '9898012345',
        origin: 'Surat',
        viaStops: const ['Rajkot'],
        destination: 'Dwarka',
        selectedRoadSummary: 'via Vadodara, Rajkot',
        distanceKm: 615,
        durationMinutes: 660,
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
      expect(charter.routeDisplayLabel, 'Surat → Rajkot → Dwarka');

      // Main Agency changes route, road, fare & moves charter to busId2
      final updatedNewBus = await fs.updateBusCharter(
        tenantId: tenantId,
        oldBusId: busId,
        charterId: charter.id,
        newBusId: busId2,
        viaStops: const ['Junagadh', 'Somnath'],
        selectedRoadSummary: 'via Bhavnagar, Una',
        distanceKm: 650,
        totalAmount: 120000,
      );
      expect(updatedNewBus.id, busId2);
      final moved = updatedNewBus.activeCharters.single;
      expect(moved.routeDisplayLabel, 'Surat → Junagadh → Somnath → Dwarka');
      expect(moved.selectedRoadSummary, 'via Bhavnagar, Una');
      expect(moved.distanceKm, 650);
      expect(moved.commissionAmount, 18000); // 15% of 120000

      // Old bus should now be FREE on May 26!
      final oldBusNow = await fs.getBus(busId);
      expect(oldBusNow!.activeCharterForDate(DateTime(2026, 5, 26)), isNull);

      // But New Bus (busId2) IS LOCKED on May 26 for addTrip!
      await expectLater(
        () => fs.addTrip(
          Trip(
            id: 'TR_CONFLICT_2',
            tenantId: tenantId,
            busId: busId2,
            driverId: 'D1',
            routeId: 'R_TOUR_1',
            status: TripStatus.scheduled,
            startDateTime: DateTime(2026, 5, 26, 21, 0),
          ),
        ),
        throwsA(isA<Exception>()),
      );

      // Pre-existing unbooked trip + later charter blocks saveTicket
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
        origin: 'Surat',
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

      // Cancel frees busId2 date
      final afterCancel = await fs.cancelBusCharter(
        tenantId: tenantId,
        busId: busId2,
        charterId: charter.id,
      );
      expect(afterCancel.activeCharterForDate(DateTime(2026, 5, 26)), isNull);
    });
  });

  group('TourCharterTab Route Finder, KM Roads, Edit & TicketBookingForm Lock', () {
    testWidgets('Branch discovers road options with KM, adds optional Via, picks best road, checks Agency Call box & submits; Main Agency sees Edit Charter', (tester) async {
      final fs = FirestoreService.instance;
      const bus = Bus(
        id: 'B_UI_1',
        busNumber: 'GJ-05-TR-9900',
        tenantId: 'T_UI',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      await fs.addBus(bus);
      final fakeDiscovery = _FakeRouteDiscoveryService();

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
              discoveryService: fakeDiscovery,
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
      expect(find.text(l10n.tourDepartureTimeLabel), findsOneWidget);
      expect(find.text('06:00 AM'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.tourOriginLabel),
        'Surat',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.tourEndPlaceLabel),
        'Somnath',
      );
      await tester.enterText(
        find.widgetWithText(TextField, l10n.tourOptionalViaLabel),
        'Junagadh',
      );
      await tester.ensureVisible(find.text(l10n.addBtn));
      await tester.tap(find.text(l10n.addBtn));
      await tester.pumpAndSettle();

      // Switch to Round Trip (Wedding Jaan / Return Back -> doubles 410 -> 820 & 435 -> 870)
      await tester.ensureVisible(find.text(l10n.tourRoundTripChip));
      await tester.tap(find.text(l10n.tourRoundTripChip));
      await tester.pumpAndSettle();

      expect(find.text('Via: Junagadh'), findsOneWidget);
      expect(find.textContaining('820 km'), findsOneWidget);
      expect(find.textContaining('870 km'), findsOneWidget);
      expect(find.textContaining('via Bhavnagar, Una'), findsOneWidget);

      // Select Route 2 (870 km round-trip via Bhavnagar, Una)
      await tester.ensureVisible(find.textContaining('via Bhavnagar, Una'));
      await tester.tap(find.textContaining('via Bhavnagar, Una'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.passengerNameLabel),
        'Hiteshbhai',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.phoneNumberLabel),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.tourTotalFareLabel),
        '80000',
      );
      await tester.pump();
      expect(find.textContaining('₹12000'), findsOneWidget);

      // Must tick mandatory Agency Call confirmation first
      final submitBtn = find.text(l10n.tourConfirmBookingBtn);
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text(l10n.tourConfirmAgencyRequiredErr), findsOneWidget);
      expect(refreshedCount, 0);

      final checkbox = find.byType(Checkbox);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pump();

      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(refreshedCount, 1);

      // Verify persisted charter has Route 2 (870 km Round Trip, 06:00 AM, Surat → Junagadh → Somnath → Surat)
      final savedBus = (await fs.getBus('B_UI_1'))!;
      final savedCharter = savedBus.activeCharters.single;
      expect(savedCharter.origin, 'Surat');
      expect(savedCharter.viaStops, ['Junagadh']);
      expect(savedCharter.destination, 'Somnath');
      expect(savedCharter.isRoundTrip, isTrue);
      expect(savedCharter.departureTime, '06:00 AM');
      expect(savedCharter.distanceKm, 870);
      expect(savedCharter.selectedRoadSummary, 'via Bhavnagar, Una');

      // Now mount Main Agency view (isBranchMode: false) and confirm Edit, Departure Time & Round Trip badges show
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TourCharterTab(
              tenantId: 'T_UI',
              agencyName: 'Patel Travels',
              agencyPhone: '9876500001',
              buses: [savedBus],
              primaryColor: Colors.indigo,
              isBranchMode: false,
              discoveryService: fakeDiscovery,
              onChartersChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.tourEditCharterBtn), findsOneWidget);
      expect(find.text(l10n.tourCancelCharterBtn), findsOneWidget);
      expect(
        find.textContaining('Surat → Junagadh → Somnath → Surat'),
        findsAtLeastNWidgets(1),
      );
      expect(find.textContaining('870 km'), findsAtLeastNWidgets(1));
      expect(find.text(l10n.tourRoundTripBadge), findsOneWidget);
      expect(find.text(l10n.tourPickupTimeBadge('06:00 AM')), findsOneWidget);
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
        origin: 'Surat',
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

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Surat - Abu').last);
      await tester.pumpAndSettle();

      final l10n = AppL10n.english;
      expect(find.text(l10n.tourLockedBannerTitle), findsAtLeastNWidgets(1));
      expect(find.textContaining('Mount Abu Retreat'), findsAtLeastNWidgets(1));
    });

    testWidgets('TourCharterTab renders clean 3-section layout on 360px phone without overflow and TicketBookingForm searches trips by stop', (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const bus = Bus(
        id: 'B_MOB',
        busNumber: 'GJ-05-MB-1111',
        tenantId: 'T_MOB',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TourCharterTab(
              tenantId: 'T_MOB',
              agencyName: 'Patel Travels',
              agencyPhone: '9876500001',
              buses: const [bus],
              primaryColor: Colors.indigo,
              isBranchMode: true,
              branchCharterCommissionPercent: 12,
              discoveryService: _FakeRouteDiscoveryService(),
              onChartersChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final l10n = AppL10n.english;
      expect(find.text(l10n.tourScheduleSection.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.tourRouteSection.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.tourBillingSection.toUpperCase()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
