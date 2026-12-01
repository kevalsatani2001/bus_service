import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/main.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/user_staff.dart';
import 'package:bus_service/core/navigation/app_router.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'package:bus_service/core/models/ticket.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';

void main() {
  testWidgets('Mobile 360x640 screens render without RenderFlex overflow errors', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final authBloc = AuthBloc();
    AppRouter.authService.bindBloc(authBloc);

    await tester.pumpWidget(MyApp(authBloc: authBloc));
    await tester.pumpAndSettle();
    expect(find.text('Bus SaaS Hub'), findsOneWidget);

    // Navigate to Admin Dashboard on 360x640 mobile
    authBloc.add(AuthLoginRequested(const AuthUserSession(
      uid: 'admin-1',
      name: 'Super Admin Very Long Name',
      phone: '9999999999',
      role: UserRole.admin,
      tenantId: '',
    )));
    await tester.pumpAndSettle();

    AppRouter.router.go('/admin/dashboard');
    await tester.pumpAndSettle();
    expect(find.text('Platform Overview'), findsOneWidget);

    // Switch to Agencies and Drivers tabs on mobile NavigationBar
    await tester.tap(find.text('Agencies'));
    await tester.pumpAndSettle();
    expect(find.text('Agencies Management'), findsOneWidget);

    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.text('Drivers Management'), findsOneWidget);

    // Switch to Driver Home on 360x640 mobile
    authBloc.add(AuthLoginRequested(const AuthUserSession(
      uid: 'D101',
      name: 'Rajesh Kumar',
      phone: '7777777777',
      role: UserRole.driver,
      tenantId: 'T1',
    )));
    await tester.pumpAndSettle();

    AppRouter.router.go('/driver/home');
    await tester.pumpAndSettle();
    expect(find.text('Verify Boarding (Ticket Scan)'), findsOneWidget);
    expect(find.text('ટ્રેકિંગ શરૂ કરો'), findsOneWidget);
  });

  testWidgets('TicketBookingForm and SleeperLayout render cleanly on 360x640 mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(12),
          child: TicketBookingForm(tenantId: 'T1'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Live').last);
    await tester.pumpAndSettle();

    expect(find.byType(SleeperLayout), findsOneWidget);
  });

  testWidgets('AgencyDashboardScreen and PassengerMapScreen render cleanly on 360x640 mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: AgencyDashboardScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Active Fleet'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: PassengerMapScreen(
        tripId: 'TR001',
        ticketHash: 'TICK-1042',
        ticket: Ticket(
          id: 'TICK-1042',
          tenantId: 'T1',
          tripId: 'TR001',
          passengerName: 'Test Passenger',
          passengerPhone: '9999999999',
          seatNumber: 'L4',
          boardingPoint: 'અડાજણ',
          dropPoint: 'બારડોલી',
          qrHash: 'TICK-1042',
          trackingUrl: 'https://building-guard-app.web.app/track.html?ticket=TICK-1042',
          isScanned: false,
          bookedAt: DateTime(2026, 7, 3),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Live Tracking Active'), findsOneWidget);
  });
}
