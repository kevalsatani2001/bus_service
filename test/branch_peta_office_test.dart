import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/morning_memo_tab.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Multi-Branch / Peta Office System', () {
    test('UserRole & UserStaff serialize branch metadata cleanly', () {
      expect(UserRole.fromString('branch'), UserRole.branch);
      expect(UserRole.fromString('peta_office'), UserRole.branch);
      expect(UserRole.fromString('sub_office'), UserRole.branch);
      expect(UserRole.fromString('counter'), UserRole.branch);

      const staff = UserStaff(
        uid: 'BR101',
        name: 'Rameshbhai',
        phone: '9876500112',
        role: UserRole.branch,
        tenantId: 'T1',
        branchName: 'Varachha Office',
        branchCity: 'Surat',
        commissionPercent: 12.5,
      );
      final roundTrip = UserStaff.fromJson(staff.toJson());
      expect(roundTrip.role, UserRole.branch);
      expect(roundTrip.branchName, 'Varachha Office');
      expect(roundTrip.branchCity, 'Surat');
      expect(roundTrip.commissionPercent, 12.5);
    });

    test('Ticket.computeBranchSettlement locks Main Office share & allows waiving own commission', () {
      // Gross = 1400, Main Office gives 10% comm -> Max Comm = 140, Main Office Share = 1260
      final keepFull = Ticket.computeBranchSettlement(
        grossFare: 1400,
        commissionPercent: 10,
        waivedAsDiscount: 0,
      );
      expect(keepFull.maxCommission, 140);
      expect(keepFull.waivedDiscount, 0);
      expect(keepFull.branchEarnedCommission, 140);
      expect(keepFull.netFare, 1400);
      expect(keepFull.mainAgencyPayable, 1260);

      // Known customer: branch gives ₹100 out of its ₹140 commission -> net=1300, comm=40, main=1260
      final partialWaive = Ticket.computeBranchSettlement(
        grossFare: 1400,
        commissionPercent: 10,
        waivedAsDiscount: 100,
      );
      expect(partialWaive.waivedDiscount, 100);
      expect(partialWaive.netFare, 1300);
      expect(partialWaive.branchEarnedCommission, 40);
      expect(partialWaive.mainAgencyPayable, 1260);

      // Attempted over-discount (₹500) is strictly clamped to maxCommission (₹140)!
      final overDiscount = Ticket.computeBranchSettlement(
        grossFare: 1400,
        commissionPercent: 10,
        waivedAsDiscount: 500,
      );
      expect(overDiscount.waivedDiscount, 140);
      expect(overDiscount.netFare, 1260);
      expect(overDiscount.branchEarnedCommission, 0);
      expect(overDiscount.mainAgencyPayable, 1260);
    });

    test('Ticket stores branchId/branchName and CSV export includes Branch / Office', () {
      final ticket = Ticket(
        id: 'TICK-BR-1',
        tenantId: 'T1',
        tripId: 'TR1',
        passengerName: 'Kiran Patel',
        passengerPhone: '9898989898',
        seatNumber: 'L1',
        boardingPoint: 'Kamrej',
        dropPoint: 'Rajkot',
        qrHash: 'TICK-BR-1',
        isScanned: false,
        bookedAt: DateTime(2026, 12, 29, 10, 0),
        fareAmount: 800,
        paidAmount: 800,
        branchId: 'BR_VARACHHA',
        branchName: 'Varachha Office',
      );

      final roundTrip = Ticket.fromJson(ticket.toJson());
      expect(roundTrip.branchId, 'BR_VARACHHA');
      expect(roundTrip.branchName, 'Varachha Office');
      expect(roundTrip.effectiveBranchLabel, 'Varachha Office');

      final csv = utf8.decode(
        ZReportAutoSaveService.buildLedgerCsvBytes([roundTrip]),
      );
      expect(csv, contains('Branch / Office'));
      expect(csv, contains('Varachha Office'));
    });

    testWidgets('Main Agency adds a Peta Office in Branches tab & sees branch card',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const agencySession = AuthUserSession(
        uid: 'agent_main_1',
        name: 'Surat Main',
        phone: '9999000011',
        role: UserRole.agent,
        tenantId: 'T1',
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>(
              create: (_) => AuthBloc(initialSession: agencySession),
            ),
            BlocProvider<ThemeBloc>(create: (_) => ThemeBloc()),
          ],
          child: const MaterialApp(home: AgencyDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Branches'));
      await tester.pumpAndSettle();

      expect(find.text('Branches & Peta Offices'), findsOneWidget);
      await tester.tap(find.text('Add Peta Office').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(
            TextField, 'Branch / Office Name (e.g. Varachha Office) *'),
        'Kamrej Counter',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'City / Area (e.g. Surat) *'),
        'Surat',
      );
      await tester.enterText(
        find.widgetWithText(
            TextField, 'Counter Manager / Contact Name (Optional)'),
        'Pareshbhai',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone Number *'),
        '9811122334',
      );
      await tester.tap(find.text('Save Peta Office'));
      await tester.pumpAndSettle();

      expect(find.text('Kamrej Counter'), findsOneWidget);
      expect(find.text('Pareshbhai'), findsOneWidget);
      expect(find.text('9811122334'), findsOneWidget);
    });

    testWidgets('Branch login enforces restricted counter tabs & shows office badge',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const branchSession = AuthUserSession(
        uid: 'BR_VARACHHA',
        name: 'Rajesh',
        phone: '9822233445',
        role: UserRole.branch,
        tenantId: 'T1',
        branchName: 'Varachha Office',
        branchCity: 'Surat',
        branchCommissionPercent: 10,
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>(
              create: (_) => AuthBloc(initialSession: branchSession),
            ),
            BlocProvider<ThemeBloc>(create: (_) => ThemeBloc()),
          ],
          child: const MaterialApp(home: AgencyDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Opens on Book Ticket / Generate QR with Auto-tagged Branch badge & Main Office rate lock
      expect(find.text('Confirm Seat & Book Ticket'), findsOneWidget);
      expect(find.text('Auto-tagged Office: Varachha Office'), findsOneWidget);
      expect(find.text('Branch Counter • Varachha Office'), findsAtLeastNWidgets(1));
      expect(find.text('Fare & Policy Locked by Main Office'), findsOneWidget);
      expect(find.text('Known Customer Discount (From My Commission)'), findsOneWidget);

      // Arbitrary agency discount chips (5%, 10%, ₹100) are hidden for Peta Office
      expect(find.text('5%'), findsNothing);
      expect(find.text('₹100'), findsNothing);
      expect(find.text('Full Comm.'), findsNothing);
      expect(find.text('Half Comm.'), findsOneWidget);
      expect(find.text('Waive Full (0 Comm.)'), findsOneWidget);

      // Restricted admin/fleet tabs are hidden for Peta Office
      expect(find.text('Buses'), findsNothing);
      expect(find.text('Routes'), findsNothing);
      expect(find.text('Trips'), findsNothing);
      expect(find.text('Drivers'), findsNothing);
      expect(find.text('Branches'), findsNothing);
      expect(find.text('Agency Profile'), findsNothing);

      // Counter tabs remain accessible
      expect(find.text('Trip Memo / Bookings'), findsOneWidget);
      expect(find.text('Live GPS Fleet'), findsOneWidget);
    });

    testWidgets('MorningMemoTab filters tickets by Branch / Peta Office with 0 extra reads',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final trip = Trip(
        id: 'TR_MEMO_BR',
        tenantId: 'T_BR_MEMO',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.scheduled,
        startDateTime: DateTime(2026, 12, 29, 21, 0),
      );
      final route = BusRoute(
        id: 'R1',
        tenantId: 'T_BR_MEMO',
        name: 'Surat - Rajkot',
        origin: 'Surat',
        destination: 'Rajkot',
        totalDistanceKm: 440,
        stops: const [
          RouteStop(
            id: 'S0',
            name: 'Varachha',
            nameGuj: 'વરાછા',
            latitude: 21.21,
            longitude: 72.85,
            orderIndex: 0,
            isBoardingPoint: true,
          ),
          RouteStop(
            id: 'S1',
            name: 'Rajkot',
            nameGuj: 'રાજકોટ',
            latitude: 22.30,
            longitude: 70.80,
            orderIndex: 1,
            isDropPoint: true,
          ),
        ],
      );
      final bus = Bus(
        id: 'B1',
        tenantId: 'T_BR_MEMO',
        busNumber: 'GJ-05-BT-8888',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      await FirestoreService.instance.saveTicket(
        Ticket(
          id: 'TK_VAR_1',
          tenantId: 'T_BR_MEMO',
          tripId: trip.id,
          passengerName: 'Varachha Pax',
          passengerPhone: '9800011122',
          seatNumber: 'L1',
          boardingPoint: 'Varachha',
          dropPoint: 'Rajkot',
          qrHash: 'TK_VAR_1',
          isScanned: false,
          bookedAt: DateTime(2026, 12, 29, 12, 0),
          branchId: 'BR_1',
          branchName: 'Varachha Office',
        ),
      );
      await FirestoreService.instance.saveTicket(
        Ticket(
          id: 'TK_MAIN_1',
          tenantId: 'T_BR_MEMO',
          tripId: trip.id,
          passengerName: 'Main Pax',
          passengerPhone: '9800033344',
          seatNumber: 'L2',
          boardingPoint: 'Varachha',
          dropPoint: 'Rajkot',
          qrHash: 'TK_MAIN_1',
          isScanned: false,
          bookedAt: DateTime(2026, 12, 29, 12, 5),
          branchId: 'AGENT_1',
          branchName: 'Main Office',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MorningMemoTab(
              tenantId: 'T_BR_MEMO',
              agencyName: 'Test Travels',
              trips: [trip],
              buses: [bus],
              routes: [route],
              staff: const [],
              primaryColor: Colors.teal,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Varachha Pax'), findsOneWidget);
      expect(find.text('Main Pax'), findsOneWidget);

      await tester.ensureVisible(find.text('Varachha Office (1)'));
      await tester.tap(find.text('Varachha Office (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Varachha Pax'), findsOneWidget);
      expect(find.text('Main Pax'), findsNothing);
    });
  });
}
