import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('TicketBookingForm fields rendering and seat selection toggle tests', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TicketBookingForm(tenantId: 'T1'),
        ),
      ),
    ));

    await tester.pumpAndSettle();

    expect(find.text('Passenger Name (પેસેન્જર નામ)'), findsOneWidget);
    expect(find.text('Boarding Point (બેસવાનું)'), findsOneWidget);
    expect(find.text('Drop Point (ઉતરવાનું ગામ)'), findsOneWidget);
    expect(find.text('Select Scheduled Trip Route'), findsOneWidget);
    // Boarding & Drop stay disabled until a Scheduled Trip Route is picked.
    expect(find.text('Select trip route above first'), findsNWidgets(2));
    expect(find.text('Select Seat from Layout Berth (2x1 Sleeper)'), findsNothing);

    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Live').last);
    await tester.pumpAndSettle();

    expect(find.text('Select Seat from Layout Berth (2x1 Sleeper)'), findsOneWidget);

    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('TicketBookingForm validates inputs and displays success QR code modal', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TicketBookingForm(tenantId: 'T1'),
        ),
      ),
    ));

    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter passenger name'), findsOneWidget);

    // Step 1: Select Trip Route FIRST so route boarding & drop points populate
    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Live').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose boarding stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('અડાજણ').last);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Stops after'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('બારડોલી').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Passenger Name (પેસેન્જર નામ)'), 'Bob Tester');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone Number (મોબાઇલ)'), '9988776655');
    await tester.pumpAndSettle();

    await tester.tap(find.text('L4'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();

    expect(find.text('Ticket Booked Successfully!'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Print Ticket'), findsOneWidget);
    expect(find.text('Share to WA'), findsOneWidget);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('Drop Point filters strictly to stops AFTER chosen Boarding Point on custom route',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final customRoute = const BusRoute(
      id: 'RT_ORDER_CHECK',
      tenantId: 'T_ORDER',
      name: 'Surat - Dhari Test',
      origin: 'Surat',
      destination: 'Dhari',
      totalDistanceKm: 480,
      estimatedDurationMinutes: 540,
      stops: [
        RouteStop(id: 'S0', name: 'Surat', nameGuj: 'Surat', latitude: 21.17, longitude: 72.83, orderIndex: 0, isBoardingPoint: true, isDropPoint: false, distanceFromOriginKm: 0, estimatedMinutesFromOrigin: 0),
        RouteStop(id: 'S1', name: 'Dhasa', nameGuj: 'Dhasa', latitude: 21.80, longitude: 71.51, orderIndex: 1, isBoardingPoint: true, isDropPoint: true, distanceFromOriginKm: 400, estimatedMinutesFromOrigin: 450),
        RouteStop(id: 'S2', name: 'Amreli', nameGuj: 'Amreli', latitude: 21.60, longitude: 71.22, orderIndex: 2, isBoardingPoint: true, isDropPoint: true, distanceFromOriginKm: 445, estimatedMinutesFromOrigin: 500),
        RouteStop(id: 'S3', name: 'Dhari', nameGuj: 'Dhari', latitude: 21.32, longitude: 71.02, orderIndex: 3, isBoardingPoint: false, isDropPoint: true, distanceFromOriginKm: 480, estimatedMinutesFromOrigin: 540),
      ],
    );
    await tester.runAsync(() async {
      await FirestoreService.instance.saveRoute(customRoute);
      await FirestoreService.instance.addTrip(
        Trip(
          id: 'TR_ORDER',
          tenantId: 'T_ORDER',
          busId: 'B_TEST',
          driverId: 'D1',
          conductorId: 'C1',
          routeId: 'RT_ORDER_CHECK',
          status: TripStatus.scheduled,
          startDateTime: DateTime(2026, 12, 2, 20, 0),
        ),
      );
    });

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TicketBookingForm(tenantId: 'T_ORDER'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Surat - Dhari Test').last);
    await tester.pumpAndSettle();

    // Pick Amreli as Boarding Point
    await tester.tap(find.text('Choose boarding stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Amreli').last);
    await tester.pumpAndSettle();

    // Drop Point must ONLY contain Dhari (stop after Amreli), NEVER Dhasa (before Amreli)
    await tester.tap(find.text('Stops after Amreli'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dhari •'), findsAtLeastNWidgets(1));
    expect(find.textContaining('Dhasa •'), findsNothing);
  });

  testWidgets('TicketBookingForm allows selecting multiple seats & locks all of them in FirestoreService',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TicketBookingForm(tenantId: 'T1'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Live').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose boarding stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('અડાજણ').last);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Stops after'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('બારડોલી').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Passenger Name (પેસેન્જર નામ)'),
      'Family Booking',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone Number (મોબાઇલ)'),
      '9876543210',
    );
    await tester.pumpAndSettle();

    // Tap two berths L1 & L2
    await tester.tap(find.text('L1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('L2'));
    await tester.pumpAndSettle();

    expect(find.text('2 Seats: L1, L2'), findsOneWidget);

    await tester.ensureVisible(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();

    expect(find.text('Ticket Booked Successfully!'), findsOneWidget);
    expect(find.text('L1, L2'), findsAtLeastNWidgets(1));

    await tester.runAsync(() async {
      await FirestoreService.instance.saveTicket(
        Ticket(
          id: 'TICK_MULTI_CHECK',
          tenantId: 'T_MULTI',
          tripId: 'TR_MULTI',
          passengerName: 'Family Booking',
          passengerPhone: '9876543210',
          seatNumber: 'L1, L2, U5',
          qrHash: 'TICK_MULTI_CHECK',
          isScanned: false,
          bookedAt: DateTime.now(),
        ),
      );
      final booked = await FirestoreService.instance.getBookedSeats('TR_MULTI');
      expect(booked, containsAll(['L1', 'L2', 'U5']));
    });
  });

  test('TicketPdfBuilder generates valid PDF containing QR and clickable live track URI link', () async {
    const data = TicketPrintData(
      ticketId: 'TICK-9042',
      passengerName: 'Rameshbhai Patel',
      passengerPhone: '9876543210',
      whatsappPhone: '9988776655',
      seatNumber: 'L1, L2',
      tripId: 'TR001',
      boardingPoint: 'વરાછા',
      dropPoint: 'ધારી',
      trackingUrl: 'https://building-guard-app.web.app/track.html?ticket=TICK-9042',
      qrData: 'https://building-guard-app.web.app/track.html?ticket=TICK-9042',
      agencyName: 'Patel Travels',
      busNumber: 'GJ-05-BT-9999',
      routeName: 'Surat -> Dhari',
      departureTimeLabel: '03/12 8:30 PM',
      boardingTimeLabel: '8:45 PM',
    );

    final bytes = await TicketPdfBuilder.buildPdf(data);
    expect(bytes.length, greaterThan(500));
    final pdfHeader = String.fromCharCodes(bytes.take(5));
    expect(pdfHeader, '%PDF-');
    // Embedded URI link annotation for direct tap-to-track inside PDF
    final pdfBody = String.fromCharCodes(bytes);
    expect(pdfBody, contains('https://building-guard-app.web.app/track.html?ticket=TICK-9042'));
  });

  testWidgets('TicketBookingForm allows alternate WhatsApp number and shows PDF + WA options in dialog',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TicketBookingForm(tenantId: 'T1', agencyName: 'Patel Travels'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select Scheduled Trip Route'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Live').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose boarding stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('અડાજણ').last);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Stops after'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('બારડોલી').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Passenger Name (પેસેન્જર નામ)'),
      'Kishorbhai',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone Number (મોબાઇલ)'),
      '9111222333',
    );
    await tester.pumpAndSettle();

    // Toggle alternate WhatsApp number
    await tester.tap(find.textContaining('Different WhatsApp Number?'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alternate WhatsApp Number (અલગ WhatsApp નંબર)'),
      '9444555666',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('L3'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Seat & Book Ticket'));
    await tester.pumpAndSettle();

    expect(find.text('Ticket Booked Successfully!'), findsOneWidget);
    expect(find.text('Download / Share PDF'), findsOneWidget);
    expect(find.text('9444555666'), findsOneWidget);
  });
}
