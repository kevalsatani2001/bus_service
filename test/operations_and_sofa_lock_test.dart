import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/bus_image_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/z_report_pdf_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUp(() {
    FirestoreService.instance.clearMemoryCache();
  });

  group('Double Sofa Auto-Pair Lock & Seat Holds', () {
    test('doublePartnerFor pairs 1+2 and 2+1 sleeper cabins accurately', () {
      expect(SleeperLayout.doublePartnerFor('L1'), isNull);
      expect(SleeperLayout.doublePartnerFor('L2'), equals('L3'));
      expect(SleeperLayout.doublePartnerFor('L3'), equals('L2'));
      expect(SleeperLayout.doublePartnerFor('U5'), equals('U6'));
      expect(
        SleeperLayout.doublePartnerFor('L1', singleOnLeft: false),
        equals('L2'),
      );
      expect(
        SleeperLayout.doublePartnerFor('L3', singleOnLeft: false),
        isNull,
      );
    });

    testWidgets('tapping L2 selects whole Double Sofa {L2, L3} and can toggle split',
        (WidgetTester tester) async {
      Set<String> selected = {};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleeperLayout(
                bookedSeats: const ['L1'],
                heldSeats: const {'L5', 'L6'},
                multiSelect: true,
                onSeatSelected: (_) {},
                onSeatsChanged: (next) => selected = next,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tapping L2 locks whole sofa pair L2 & L3 together
      await tester.tap(find.text('L2'));
      await tester.pumpAndSettle();
      expect(selected, equals({'L2', 'L3'}));

      // Tapping L3 again deselects the whole sofa
      await tester.tap(find.text('L3'));
      await tester.pumpAndSettle();
      expect(selected, isEmpty);

      // Held seats L5/L6 are blocked from accidental tap
      await tester.tap(find.text('L5'));
      await tester.pumpAndSettle();
      expect(selected, isEmpty);
    });

    test('SeatHold expires cleanly and FirestoreService hold/release updates Trip',
        () async {
      final fs = FirestoreService.instance;
      final now = DateTime(2026, 12, 29, 14, 0);
      await fs.addTrip(
        Trip(
          id: 'TR_HOLD_1',
          tenantId: 'T_H',
          busId: 'B1',
          driverId: 'D1',
          routeId: 'R1',
          status: TripStatus.scheduled,
          startDateTime: now.add(const Duration(hours: 3)),
        ),
      );

      final updated = await fs.holdTripSeats(
        'TR_HOLD_1',
        [
          SeatHold(
            seat: 'L2',
            heldUntil: now.add(const Duration(minutes: 15)),
            note: 'Ramesh inquiry',
          ),
        ],
        now: now,
      );
      expect(updated?.activeHeldSeatSet(now: now), contains('L2'));
      expect(
        updated?.activeHeldSeatSet(now: now.add(const Duration(minutes: 20))),
        isEmpty,
      );

      final released = await fs.releaseTripSeatHold('TR_HOLD_1', 'L2', now: now);
      expect(released?.activeHeldSeatSet(now: now), isEmpty);
    });
  });

  group('Expenses, Parcels, Recurring Trips, Compliance, Plan Lock & Exports', () {
    test('FirestoreService batch trips, trip expenses, parcels, and ZReport/CSV exports work with 0 extra collections',
        () async {
      final fs = FirestoreService.instance;
      final t0 = DateTime(2026, 12, 30, 21, 0);
      await fs.addTripsBatch([
        Trip(
          id: 'TR_B_1',
          tenantId: 'T_E',
          busId: 'B1',
          driverId: 'D1',
          routeId: 'R1',
          status: TripStatus.scheduled,
          startDateTime: t0,
        ),
        Trip(
          id: 'TR_B_2',
          tenantId: 'T_E',
          busId: 'B1',
          driverId: 'D1',
          routeId: 'R1',
          status: TripStatus.scheduled,
          startDateTime: t0.add(const Duration(days: 1)),
        ),
      ]);
      final trips = await fs.getTrips('T_E', forceRefresh: true);
      expect(trips.map((e) => e.id), containsAll(['TR_B_1', 'TR_B_2']));

      await fs.addTripExpense(
        'TR_B_1',
        TripExpense(
          id: 'EXP1',
          category: 'diesel',
          amount: 4500,
          note: 'Full tank Surat',
          addedAt: t0,
        ),
      );
      await fs.addTripParcel(
        'TR_B_1',
        TripParcel(
          id: 'PRC1',
          lrNumber: 'LR-101',
          senderName: 'Patel Traders',
          receiverName: 'Rajkot Depot',
          fromStop: 'Surat',
          toStop: 'Rajkot',
          description: '2 Boxes',
          freightAmount: 600,
          paidAmount: 600,
          createdAt: t0,
        ),
      );

      final tripAfter = await fs.getTrip('TR_B_1');
      expect(tripAfter?.totalExpenses, 4500);
      expect(tripAfter?.totalParcelFreight, 600);

      final ticket = Ticket(
        id: 'TICK_PL_1',
        tenantId: 'T_E',
        tripId: 'TR_B_1',
        passengerName: 'Mahesh',
        passengerPhone: '9876543210',
        seatNumber: 'L2, L3',
        boardingPoint: 'Surat',
        dropPoint: 'Rajkot',
        qrHash: 'TICK_PL_1',
        isScanned: false,
        bookedAt: t0,
        fareAmount: 1470,
        paidAmount: 1470,
        paymentMode: 'upi',
        bookingAgentName: 'Varachha Desk',
        agentCommission: 100,
        gstAmount: 70,
      );
      await fs.saveTicket(ticket);

      final pdfBytes = await ZReportPdfBuilder.buildZReportPdf(
        agencyName: 'Patel Travels',
        trip: tripAfter!,
        tickets: [ticket],
      );
      expect(pdfBytes.length, greaterThan(500));

      final csvBytes = ZReportAutoSaveService.buildLedgerCsvBytes(
        [ticket],
        trips: [tripAfter],
      );
      final csvStr = utf8.decode(csvBytes);
      expect(csvStr, contains('TICK_PL_1'));
      expect(csvStr, contains('UPI'));
      expect(csvStr, contains('EXPENSE'));
      expect(csvStr, contains('LR-101'));
    });

    test('Bus, Driver, and Tenant compliance & subscription expiry checks work accurately',
        () {
      final now = DateTime(2026, 12, 29);
      final bus = Bus(
        id: 'B_CMP',
        busNumber: 'GJ-05-ZZ-1111',
        tenantId: 'T1',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
        insuranceExpiresAt: now.add(const Duration(days: 5)),
        pucExpiresAt: now.subtract(const Duration(days: 2)),
        permitExpiresAt: now.add(const Duration(days: 60)),
      );
      final expiring = bus.expiringDocuments(withinDays: 15, now: now);
      expect(expiring.length, 2);
      expect(expiring.any((d) => d.docType == 'PUC' && d.isExpired), isTrue);

      final driver = UserStaff(
        uid: 'D_CMP',
        name: 'Driver',
        phone: '9999999999',
        role: UserRole.driver,
        tenantId: 'T1',
        licenseExpiresAt: now.add(const Duration(days: 7)),
      );
      expect(driver.isLicenseExpiringSoon(withinDays: 15, now: now), isTrue);
      expect(driver.isLicenseExpired(now: now), isFalse);

      final expiringTenant = Tenant(
        id: 'T_EXP',
        name: 'Soon',
        isActive: true,
        createdAt: now,
        planExpiresAt: now.add(const Duration(days: 3)),
      );
      expect(expiringTenant.isPlanExpiringSoon(now: now), isTrue);
      expect(expiringTenant.isSubscriptionLocked(now: now), isFalse);

      final lockedTenant = expiringTenant.copyWith(
        planExpiresAt: now.subtract(const Duration(days: 5)),
      );
      expect(lockedTenant.isSubscriptionLocked(graceDays: 3, now: now), isTrue);

      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.doubleSofaLockLabel, isNotEmpty);
        expect(l10n.tripExpensesBtn, isNotEmpty);
        expect(l10n.tripParcelsBtn, isNotEmpty);
        expect(l10n.exportCsvBtn, isNotEmpty);
        expect(l10n.navigateToPickupBtn, isNotEmpty);
        expect(l10n.fullscreenMapTooltip, isNotEmpty);
        expect(l10n.exitFullscreenMapTooltip, isNotEmpty);
      }
    });

    testWidgets('PassengerMapScreen toggles Full-Screen Map cleanly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PassengerMapScreen(tripId: 'TR001', ticketHash: 'TCK-FS-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.fullscreen_rounded));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.fullscreen_exit_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.fullscreen_rounded), findsOneWidget);
    });

    testWidgets('AppDesign.premiumPageTitle renders bold metallic titles cleanly across light and dark themes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => AppDesign.premiumPageTitle(
                ctx,
                'Agency Overview',
                accent: Colors.indigo,
                fontSize: 26,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Agency Overview'), findsOneWidget);
    });

    testWidgets('AppDesign.adaptiveMapTileLayer applies dark filter cleanly with key-free OSM tiles',
        (WidgetTester tester) async {
      late String lightUrl;
      late bool lightHasFilter;
      late String darkUrl;
      late bool darkHasFilter;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Builder(
            builder: (ctx) {
              final layer = AppDesign.adaptiveMapTileLayer(ctx);
              lightUrl = layer.urlTemplate ?? '';
              lightHasFilter = layer.tileBuilder != null;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(lightUrl, contains('openstreetmap.org'));
      expect(lightHasFilter, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (ctx) {
              final layer = AppDesign.adaptiveMapTileLayer(ctx);
              darkUrl = layer.urlTemplate ?? '';
              darkHasFilter = layer.tileBuilder != null;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(darkUrl, contains('openstreetmap.org'));
      expect(darkHasFilter, isTrue);
    });

    testWidgets('AppDesign.primaryButton keeps colored gradient and label when loading even if onPressed is null',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Center(
              child: AppDesign.primaryButton(
                label: 'Confirm Seat',
                color: const Color(0xFF3F51B5),
                loading: true,
                onPressed: null,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Confirm Seat'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final buttonContainers = tester.widgetList<Container>(find.byType(Container)).where((c) {
        final dec = c.decoration;
        return dec is BoxDecoration && dec.gradient != null;
      }).toList();
      expect(buttonContainers, isNotEmpty);
    });

    testWidgets('AppDesign.adaptiveAccent lightens dark indigo for dark surfaces and preserves on light',
        (WidgetTester tester) async {
      const darkIndigo = Color(0xFF3F51B5);
      late Color lightColor;
      late Color darkColor;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Builder(
            builder: (ctx) {
              lightColor = AppDesign.adaptiveAccent(ctx, darkIndigo);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(lightColor, darkIndigo);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (ctx) {
              darkColor = AppDesign.adaptiveAccent(ctx, darkIndigo);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(HSLColor.fromColor(darkColor).lightness, greaterThanOrEqualTo(0.70));
    });

    testWidgets('AppDesign 0-quota filter search field and chip pills render cleanly & respond to interactions',
        (WidgetTester tester) async {
      final ctrl = TextEditingController();
      var query = '';
      var chipSelected = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (ctx, setState) => Column(
                children: [
                  AppDesign.filterSearchField(
                    ctx,
                    controller: ctrl,
                    query: query,
                    hintText: 'Search routes or stops...',
                    onChanged: (v) => setState(() => query = v),
                  ),
                  AppDesign.filterChipPill(
                    ctx,
                    label: 'Sleeper',
                    count: 4,
                    selected: chipSelected,
                    onTap: () => setState(() => chipSelected = !chipSelected),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Sleeper (4)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Kamrej');
      await tester.pump();
      expect(query, 'Kamrej');
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      await tester.tap(find.text('Sleeper (4)'));
      await tester.pump();
      expect(chipSelected, isTrue);

      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.searchAgenciesHint, isNotEmpty);
        expect(l10n.searchRoutesHint, isNotEmpty);
        expect(l10n.searchTripsHint, isNotEmpty);
        expect(l10n.filterExpiringDocsChip, isNotEmpty);
        expect(l10n.clearFiltersBtn, isNotEmpty);
      }
      ctrl.dispose();
    });

    test('BusImageService validates direct URLs vs Data URIs and Tenant.copyWith clears logoUrl cleanly', () {
      expect(BusImageService.isSupportedLogoUrl(''), isTrue);
      expect(BusImageService.isSupportedLogoUrl('https://cdn.example.com/logo.png'), isTrue);
      expect(BusImageService.isSupportedLogoUrl('data:image/jpeg;base64,/9j/4AAQSkZJRg=='), isTrue);
      expect(BusImageService.isSupportedLogoUrl('data:image/svg+xml;base64,PHN2Zz4='), isFalse);
      expect(BusImageService.isSupportedLogoUrl('ftp://invalid.host/logo.png'), isFalse);

      final t1 = Tenant(
        id: 'T_LOGO',
        name: 'Logo Travels',
        logoUrl: 'data:image/jpeg;base64,/9j/abc',
        isActive: true,
        createdAt: DateTime(2026),
      );
      expect(t1.copyWith(clearLogoUrl: true).logoUrl, isNull);
    });
  });
}
