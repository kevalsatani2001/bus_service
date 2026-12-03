import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/agency_overview_tab.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_pdf.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_tab.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AgencyDashboardScreen renders sidebar on desktop screen width', (WidgetTester tester) async {
    // Set screen size to desktop width (e.g. 1024x768)
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(const MaterialApp(
      home: AgencyDashboardScreen(),
    ));

    await tester.pumpAndSettle();

    // Verify desktop layout sidebar items are present
    expect(find.text('Overview/Stats'), findsAtLeastNWidgets(1));
    expect(find.text('Live GPS Fleet'), findsAtLeastNWidgets(1));
    expect(find.text('Buses'), findsAtLeastNWidgets(1));
    expect(find.text('Trips'), findsAtLeastNWidgets(1));
    expect(find.text('Book Ticket / Generate QR'), findsAtLeastNWidgets(1));
    expect(find.text('Active Fleet'), findsOneWidget); // KPI Card

    // Sidebar collapse trigger should be visible
    expect(find.text('Collapse Sidebar'), findsOneWidget);

    // Reset physical size
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('AgencyDashboardScreen renders drawer icon on mobile screen width', (WidgetTester tester) async {
    // Set screen size to mobile width (e.g. 400x800)
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(const MaterialApp(
      home: AgencyDashboardScreen(),
    ));

    await tester.pumpAndSettle();

    // In mobile view, the desktop sidebar should be hidden
    expect(find.text('Collapse Sidebar'), findsNothing);

    // Verify Hamburger drawer icon exists (scaffold appBar icon button)
    expect(find.byType(IconButton), findsAtLeastNWidgets(1));

    // Reset physical size
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('AgencyDashboardScreen switches tabs on user click', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(const MaterialApp(
      home: AgencyDashboardScreen(),
    ));

    await tester.pumpAndSettle();

    // Initial state: Overview tab active
    expect(find.text('Weekly Booking Revenue'), findsOneWidget);
    expect(find.text('Bus Fleet Management'), findsNothing);

    // Click on "Buses" tab
    await tester.tap(find.text('Buses'));
    await tester.pumpAndSettle();

    // Buses view should now render sleek fleet vehicle cards
    expect(find.text('Bus Fleet Management'), findsOneWidget);
    expect(find.text('IND'), findsAtLeastNWidgets(1));
    expect(find.text('Weekly Booking Revenue'), findsNothing);

    // Click on "Trips" tab
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    expect(find.text('Trip Schedules & Crew Assignment'), findsOneWidget);
    expect(find.text('Track Live GPS'), findsAtLeastNWidgets(1));

    // Click on "Drivers" tab
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();

    expect(find.text('Agency Driver Management'), findsOneWidget);
    expect(find.text('DRIVER'), findsAtLeastNWidgets(1));

    // Click on "Book Ticket / Generate QR" tab
    await tester.tap(find.text('Book Ticket / Generate QR'));
    await tester.pumpAndSettle();

    // Booking view should now render
    expect(find.text('Generate Ticket / QR Code'), findsOneWidget);
    expect(find.text('Passenger Name (પેસેન્જર નામ)'), findsOneWidget);

    // Click on "Live GPS Fleet" tab
    await tester.tap(find.text('Live GPS Fleet'));
    await tester.pumpAndSettle();

    expect(
      find.text('Live GPS Fleet Monitor (100% Free Realtime Tracking)'),
      findsOneWidget,
    );
    expect(find.text('Live Fleet Map (Testing)'), findsOneWidget);
    expect(find.text('Stop Timeline'), findsAtLeastNWidgets(1));

    // Reset physical size
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('AgencyDashboardScreen shows Trip Memo, Bus/Trip Edit+Delete, and Crew Conductor options',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: AgencyDashboardScreen(),
    ));
    await tester.pumpAndSettle();

    // Buses tab shows Edit & Delete tooltips, and Add/Edit Bus dialogs render cleanly without width.isFinite assertion
    await tester.tap(find.text('Buses'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit Bus'), findsAtLeastNWidgets(1));
    expect(find.byTooltip('Delete Bus'), findsAtLeastNWidgets(1));

    await tester.tap(find.byTooltip('Edit Bus').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit Bus & HD Photos'), findsOneWidget);
    expect(find.text('Bus HD Photos (Auto-Compressed)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add New Bus'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Bus & HD Photos'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Trips tab shows Edit, Delete, and Trip Memo CTA
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit Trip'), findsAtLeastNWidgets(1));
    expect(find.byTooltip('Delete Trip'), findsAtLeastNWidgets(1));
    expect(find.text('Trip Memo'), findsAtLeastNWidgets(1));

    // Clicking Trip Memo opens Morning Trip Memo & Bookings view
    await tester.tap(find.text('Trip Memo').first);
    await tester.pumpAndSettle();
    expect(find.text('Morning Trip Memo & Bookings'), findsOneWidget);
    expect(find.text('Morning Memo PDF'), findsOneWidget);

    // Drivers tab shows Conductors filter chip and Edit button
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Conductors ('), findsOneWidget);
  });

  test('AuthBloc supports initialSession restore and MorningMemoPdfBuilder emits valid PDF', () async {
    final session = AuthUserSession(
      uid: 'u1',
      name: 'Patel Agency',
      phone: '9876543210',
      role: UserRole.agent,
      tenantId: 'T1',
    );
    final bloc = AuthBloc(initialSession: session);
    expect(bloc.state.isAuthenticated, isTrue);
    expect(bloc.state.tenantId, 'T1');
    await bloc.close();

    final pdfBytes = await MorningMemoPdfBuilder.buildMemoPdf(
      agencyName: 'Patel Travels',
      trip: Trip(
        id: 'TR-PDF-1',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D1',
        conductorId: 'C1',
        routeId: 'R1',
        status: TripStatus.scheduled,
        startDateTime: DateTime(2026, 12, 3, 6, 30),
      ),
      tickets: [
        Ticket(
          id: 'TICK-900',
          tenantId: 'T1',
          tripId: 'TR-PDF-1',
          passengerName: 'વરાછા Passenger',
          passengerPhone: '9988776655',
          seatNumber: 'L1',
          boardingPoint: 'વરાછા',
          dropPoint: 'ધારી',
          qrHash: 'https://building-guard-app.web.app/track.html?ticket=TICK-900',
          isScanned: false,
          bookedAt: DateTime(2026, 12, 2, 20, 0),
        ),
      ],
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
  });

  testWidgets('MorningMemoTab renders zero-overflow multi-seat cards at 360px mobile width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fs = FirestoreService.instance;
    const tripId = 'TR-MEMO-MOBILE';
    await tester.runAsync(() async {
      await fs.saveTicket(
        Ticket(
          id: 'TICK-1048',
          tenantId: 'T1',
          tripId: tripId,
          passengerName: 'Rameshbhai Patel',
          passengerPhone: '8758113819',
          seatNumber: 'L13, L14, L16, L17, L18',
          boardingPoint: 'Valak',
          dropPoint: 'Anghad',
          qrHash: 'https://building-guard-app.web.app/track.html?ticket=TICK-1048',
          isScanned: false,
          bookedAt: DateTime(2026, 12, 3, 12, 20),
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(14),
            child: MorningMemoTab(
              tenantId: 'T1',
              agencyName: 'Patel Travels',
              trips: [
                Trip(
                  id: tripId,
                  tenantId: 'T1',
                  busId: 'B1',
                  driverId: 'D1',
                  conductorId: '',
                  routeId: 'R1',
                  status: TripStatus.scheduled,
                  startDateTime: DateTime(2026, 12, 3, 12, 20),
                ),
              ],
              buses: const [
                Bus(
                  id: 'B1',
                  busNumber: 'GJ-05-DN-9837',
                  tenantId: 'T1',
                  totalSeats: 36,
                  layoutType: BusLayoutType.sleeper,
                ),
              ],
              routes: const [
                BusRoute(
                  id: 'R1',
                  tenantId: 'T1',
                  name: 'Lalita Chowkdi -> Anghad',
                  origin: 'Lalita Chowkdi',
                  destination: 'Anghad',
                  stops: [],
                ),
              ],
              staff: const [],
              primaryColor: const Color(0xFFE91E63),
              initialTripId: tripId,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Morning Trip Memo & Bookings'), findsOneWidget);
    expect(find.text('Rameshbhai Patel'), findsOneWidget);
    expect(find.text('L13'), findsOneWidget);
    expect(find.text('L18'), findsOneWidget);
    expect(find.text('WA PDF'), findsOneWidget);
  });

  testWidgets('Agency premium form dialogs open and render cleanly on 360px phone width in dark mode',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData.dark(useMaterial3: true),
        home: const AgencyDashboardScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Open Buses tab and push Add New Bus PremiumFormScreen
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buses'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add New Bus'));
    await tester.pumpAndSettle();

    expect(find.byType(PremiumFormScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Add New Bus & HD Photos')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Sleeper (2x1)')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Seater (2x2)')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Bus HD Photos (Auto-Compressed)')),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Bus & HD Photos'), findsNothing);

    // Open Drivers tab and push Add Staff PremiumFormScreen
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add New Driver'));
    await tester.pumpAndSettle();

    expect(find.byType(PremiumFormScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Add New Driver')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Conductor')),
      findsOneWidget,
    );

    // Verify top header back button pops the full-screen form smoothly
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumFormScreen), findsNothing);

    // Open Trips tab and push Schedule Trip PremiumFormScreen
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Schedule Trip'));
    await tester.pumpAndSettle();

    expect(find.byType(PremiumFormScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('Schedule Trip & Assign Crew')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('ROUTE & COACH')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(PremiumFormScreen), matching: find.text('CREW ASSIGNMENT')),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumFormScreen), findsNothing);
  });

  testWidgets('AgencyOverviewTab renders Income, PieCharts, Bar/Area toggle & zero-overflow on 360px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(14),
            child: AgencyOverviewTab(
              agencyName: 'Patel Travels',
              primaryColor: const Color(0xFFE91E63),
              buses: const [
                Bus(
                  id: 'B1',
                  busNumber: 'GJ-05-DN-9837',
                  tenantId: 'T1',
                  totalSeats: 36,
                  layoutType: BusLayoutType.sleeper,
                ),
                Bus(
                  id: 'B2',
                  busNumber: 'GJ-05-AB-1122',
                  tenantId: 'T1',
                  totalSeats: 40,
                  layoutType: BusLayoutType.seater,
                ),
              ],
              trips: [
                Trip(
                  id: 'TR1',
                  tenantId: 'T1',
                  busId: 'B1',
                  driverId: 'D1',
                  conductorId: '',
                  routeId: 'R1',
                  status: TripStatus.live,
                  startDateTime: now,
                ),
              ],
              routes: const [
                BusRoute(
                  id: 'R1',
                  tenantId: 'T1',
                  name: 'Surat - Dhari',
                  origin: 'Surat',
                  destination: 'Dhari',
                  stops: [],
                ),
              ],
              staff: const [
                UserStaff(
                  uid: 'D1',
                  name: 'Ramesh',
                  phone: '9999999999',
                  role: UserRole.driver,
                  tenantId: 'T1',
                ),
              ],
              recentTickets: [
                Ticket(
                  id: 'TICK-1',
                  tenantId: 'T1',
                  tripId: 'TR1',
                  passengerName: 'Kiranbhai',
                  passengerPhone: '9876543210',
                  seatNumber: 'L13, L14, L16, L17, L18',
                  boardingPoint: 'Valak',
                  dropPoint: 'Dhari',
                  qrHash: 'TICK-1',
                  isScanned: true,
                  bookedAt: now,
                ),
                Ticket(
                  id: 'TICK-2',
                  tenantId: 'T1',
                  tripId: 'TR1',
                  passengerName: 'Mahesh',
                  passengerPhone: '9898989898',
                  seatNumber: 'L4',
                  boardingPoint: 'Varachha',
                  dropPoint: 'Dhari',
                  qrHash: 'TICK-2',
                  isScanned: false,
                  bookedAt: now.subtract(const Duration(days: 1)),
                ),
              ],
              onNavigateTab: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total Income'), findsOneWidget);
    expect(find.text('Seat Occupancy'), findsOneWidget);
    expect(find.text('Active Fleet'), findsOneWidget);
    expect(find.text('Weekly Booking Revenue'), findsOneWidget);
    expect(find.text('Income & Seats by Route'), findsOneWidget);
    expect(find.text('Boarding Check-In & Fleet'), findsOneWidget);
    expect(find.text('Top Pickup Hotspots'), findsOneWidget);
    expect(find.text('Recent Bookings'), findsOneWidget);

    // Toggle Trend Chart to Bars & switch time window to Today
    await tester.ensureVisible(find.text('Bars'));
    await tester.tap(find.text('Bars'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Today'));
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'AgencyDashboardScreen renders bounded desktop layout across Overview, Trip Memo grid & 2-col Book Ticket at 1440x900',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData.dark(useMaterial3: true),
        home: const AgencyDashboardScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total Income'), findsOneWidget);
    expect(find.text('Weekly Booking Revenue'), findsOneWidget);

    await tester.tap(find.text('Trip Memo / Bookings'));
    await tester.pumpAndSettle();
    expect(find.text('Morning Trip Memo & Bookings'), findsOneWidget);

    await tester.tap(find.text('Book Ticket / Generate QR'));
    await tester.pumpAndSettle();
    expect(find.text('Generate Ticket / QR Code'), findsOneWidget);
    expect(find.text('Confirm Seat & Book Ticket'), findsOneWidget);
  });
}
