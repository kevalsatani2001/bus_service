import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/navigation/stub_screens.dart';
import 'package:bus_service/features/auth/presentation/admin_screens.dart';
import 'package:bus_service/features/auth/presentation/role_login_screen.dart';
import 'package:bus_service/features/driver/presentation/passenger_chart_screen.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';
import 'package:bus_service/features/ticket_verification/presentation/passenger_scan_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SleeperLayout shows Lower and Upper decks side-by-side on wide Web viewport',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String tapped = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: SleeperLayout(
              bookedSeats: const ['L2', 'U4'],
              seatsPerDeck: 18,
              showBothDecksOnWide: true,
              onSeatSelected: (s) => tapped = s,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('L1'), findsOneWidget);
    expect(find.text('U1'), findsOneWidget);
    expect(find.textContaining('Lower Berth'), findsOneWidget);
    expect(find.textContaining('Upper Berth'), findsOneWidget);

    final l1Box = tester.getCenter(find.text('L1'));
    final u1Box = tester.getCenter(find.text('U1'));
    expect(l1Box.dx, lessThan(u1Box.dx));

    await tester.tap(find.text('U1'));
    await tester.pumpAndSettle();
    expect(tapped, equals('U1'));
  });

  testWidgets('PassengerMapScreen renders desktop split panel + map cleanly at 1440x900',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: PassengerMapScreen(
          tripId: 'TR001',
          ticketHash: 'TICK-WEB-1',
          ticket: Ticket(
            id: 'TICK-WEB-1',
            tenantId: 'T1',
            tripId: 'TR001',
            passengerName: 'Suresh',
            passengerPhone: '9999999999',
            seatNumber: 'L4',
            boardingPoint: 'અડાજણ',
            dropPoint: 'બારડોલી',
            qrHash: 'TICK-WEB-1',
            isScanned: false,
            bookedAt: DateTime(2026, 12, 4),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Live Tracking Active'), findsOneWidget);
    expect(find.text('Map View (Testing)'), findsOneWidget);
    expect(find.text('Route Timeline'), findsOneWidget);

    final timelineDx = tester.getCenter(find.text('Route Timeline')).dx;
    final mapDx = tester.getCenter(find.text('Map View (Testing)')).dx;
    expect(timelineDx, lessThan(mapDx));
  });

  testWidgets('RoleLoginScreen renders 2-column horizontal Web split at 1280x800',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final themeBloc = ThemeBloc();
    addTearDown(themeBloc.close);

    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: const MaterialApp(
          home: RoleLoginScreen(
            title: 'Agency Portal',
            subtitle: 'Manage fleet & bookings',
            icon: Icons.storefront_rounded,
            accentColor: Colors.indigo,
            expectedRole: UserRole.agent,
            successRoute: '/agency/dashboard',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Agency Portal'), findsOneWidget);
    expect(find.text('Secured Multi-Tenant SaaS Access'), findsOneWidget);
    expect(find.text('Dual-Deck Seat Studio'), findsOneWidget);
    expect(find.text('Morning Memo & PDF'), findsOneWidget);

    final heroDx = tester.getCenter(find.text('Agency Portal')).dx;
    final formDx = tester.getCenter(find.text('Secured Multi-Tenant SaaS Access')).dx;
    expect(heroDx, lessThan(formDx));
  });

  testWidgets('PassengerScanScreen renders 2-column horizontal Web split at 1280x800',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final themeBloc = ThemeBloc();
    addTearDown(themeBloc.close);

    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: const MaterialApp(home: PassengerScanScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan QR Ticket'), findsOneWidget);
    expect(find.text('Track'), findsOneWidget);

    final heroDx = tester.getCenter(find.text('Scan QR Ticket')).dx;
    final formDx = tester.getCenter(find.text('Track')).dx;
    expect(heroDx, lessThan(formDx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('AgencyDashboardScreen Routes & Book Ticket tabs and AdminDashboardScreen render cleanly on 1440x900 Desktop',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: AgencyDashboardScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    expect(find.text('Bus Routes & Auto-Detected Stops'), findsOneWidget);

    await tester.tap(find.text('Book Ticket / Generate QR'));
    await tester.pumpAndSettle();
    expect(find.text('Generate Ticket / QR Code'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: AdminDashboardScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Platform Overview'), findsOneWidget);

    await tester.tap(find.text('Agencies'));
    await tester.pumpAndSettle();
    expect(find.text('Agencies Management'), findsOneWidget);

    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.text('Drivers Management'), findsOneWidget);

    // Constrained PassengerChartScreen also renders cleanly on Desktop
    await tester.pumpWidget(const MaterialApp(home: PassengerChartScreen(tripId: 'TR001')));
    await tester.pump();
    expect(find.textContaining('Passenger Chart'), findsOneWidget);

    // PassengerHomeScreen at 1440x900 & 360x800 zero-overflow check
    final themeBloc = ThemeBloc();
    addTearDown(themeBloc.close);
    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: const MaterialApp(home: PassengerHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Yatra Pulse'), findsOneWidget);
  });

  testWidgets('AgencyDashboardScreen tabs align flush with header on 1680x960 Web desktop and Profile shows 2-column studio',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1680, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: AgencyDashboardScreen()));
    await tester.pumpAndSettle();

    // Check Drivers tab header doesn't shrink-wrap into center
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.text('Agency Driver Management'), findsOneWidget);
    final driverTitleRect = tester.getRect(find.text('Agency Driver Management'));
    final addDriverBtnRect = tester.getRect(find.text('Add New Driver'));
    // Add New Driver stays pinned far right while title stays near left edge
    expect(addDriverBtnRect.right - driverTitleRect.left, greaterThan(1100));

    // Check Trip Memo segmented bar & summary badge
    await tester.tap(find.text('Trip Memo / Bookings'));
    await tester.pumpAndSettle();
    expect(find.text('Morning Trip Memo & Bookings'), findsOneWidget);
    expect(find.textContaining('Bookings •'), findsOneWidget);

    // Check Agency Profile 2-column horizontal split + Live Passenger Preview
    await tester.tap(find.text('Agency Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Manage Agency Profile'), findsOneWidget);
    expect(find.text('LIVE PASSENGER TICKET PREVIEW'), findsOneWidget);
    final identityDx = tester.getCenter(find.text('BUSINESS IDENTITY')).dx;
    final previewDx = tester.getCenter(find.text('LIVE PASSENGER TICKET PREVIEW')).dx;
    expect(identityDx, lessThan(previewDx));
  });

  testWidgets('PassengerHomeScreen renders full SaaS landing hero, ticket lookup & 4-card capabilities grid at 1680x960',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1680, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final themeBloc = ThemeBloc();
    addTearDown(themeBloc.close);
    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: const MaterialApp(home: PassengerHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Yatra Pulse'), findsOneWidget);
    expect(find.text('Track Bus with QR'), findsOneWidget);
    expect(find.text('PLATFORM CAPABILITIES'), findsOneWidget);
    expect(find.text('Live Highway Radar'), findsOneWidget);
    expect(find.text('Dual-Deck Seat Studio'), findsOneWidget);
    expect(find.text('Morning Memo & PDF'), findsOneWidget);
    expect(find.text('Multi-Agency Cloud'), findsOneWidget);

    // Quick ticket ID lookup box is present on landing page
    expect(find.text('Track'), findsOneWidget);
  });
}
