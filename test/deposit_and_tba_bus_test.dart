import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_booking_form.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/z_report_pdf_builder.dart';

void main() {
  group('Deposit Paid / Balance Due & Trip-Day Bus Assignment', () {
    test('Ticket computes balanceDue, omits 0 paidAmount in JSON, and roundtrips compact token', () {
      final partial = Ticket(
        id: 'TK_DEP_1',
        tenantId: 'T_DEP',
        tripId: 'TR_DEP',
        passengerName: 'Kishan',
        passengerPhone: '9876543210',
        seatNumber: 'L1,L2',
        boardingPoint: 'Surat',
        dropPoint: 'Rajkot',
        qrHash: 'TK_DEP_1',
        isScanned: false,
        bookedAt: DateTime(2026, 12, 29, 9, 0),
        fareAmount: 1400,
        adjustmentAmount: 100,
        paidAmount: 500,
      );

      expect(partial.effectiveTotalFare, 1500);
      expect(partial.balanceDue, 1000);
      expect(partial.isFullyPaid, isFalse);

      final restored = Ticket.fromJson(partial.toJson());
      expect(restored.paidAmount, 500);
      expect(restored.balanceDue, 1000);

      final token = partial.toCompactToken();
      final decoded = Ticket.decodeCompactToken(token);
      expect(decoded, isNotNull);
      expect(decoded!.seats, 'L1,L2');
      expect(decoded.totalFare, 1500);
      expect(decoded.paidAmount, 500);

      final unpaid = partial.copyWith(paidAmount: 0);
      expect(unpaid.toJson().containsKey('paidAmount'), isFalse);
      expect(unpaid.balanceDue, 1500);
    });

    test('collectTicketBalance updates paidAmount and appends audit log', () async {
      final ticket = Ticket(
        id: 'TK_COL_1',
        tenantId: 'T_COL',
        tripId: 'TR_COL',
        passengerName: 'Dev',
        passengerPhone: '9111122222',
        seatNumber: 'U4',
        boardingPoint: 'Kamrej',
        dropPoint: 'Babra',
        qrHash: 'TK_COL_1',
        isScanned: false,
        bookedAt: DateTime(2026, 12, 29, 9, 30),
        fareAmount: 900,
        paidAmount: 300,
      );

      final updated = await FirestoreService.instance.collectTicketBalance(
        ticket,
        additionalPaid: 600,
        method: 'UPI',
      );
      expect(updated.paidAmount, 900);
      expect(updated.balanceDue, 0);
      expect(updated.isFullyPaid, isTrue);
      expect(updated.modificationHistory.last.action, 'payment');
    });

    test('TBA trip resolves virtual Bus without network queries and assigns bus in 1 trip update', () async {
      expect(Trip.isTbaBusId(Trip.tbaSleeperBusId), isTrue);
      expect(Trip.isTbaBusId(Trip.tbaSeaterBusId), isTrue);
      expect(Trip.isTbaBusId('B1'), isFalse);

      final metricsBefore = FirestoreService.metrics.networkQueries;
      final virtualBus = await FirestoreService.instance.getBus(Trip.tbaSleeperBusId);
      expect(virtualBus, isNotNull);
      expect(virtualBus!.layoutType, BusLayoutType.sleeper);
      expect(virtualBus.totalSeats, 36);
      expect(FirestoreService.metrics.networkQueries, metricsBefore);

      final trip = Trip(
        id: 'TR_TBA_5D',
        tenantId: 'T_TBA',
        busId: Trip.tbaSleeperBusId,
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.scheduled,
        startDateTime: DateTime.now().add(const Duration(days: 5)),
      );
      expect(trip.isBusPendingAssign, isTrue);
      await FirestoreService.instance.addTrip(trip);

      await FirestoreService.instance.assignTripBus(
        'TR_TBA_5D',
        tenantId: 'T_TBA',
        busId: 'B_REAL_05',
        busNumber: 'GJ-05-BT-7788',
      );

      final trips = await FirestoreService.instance.getTrips('T_TBA');
      final updatedTrip = trips.where((t) => t.id == 'TR_TBA_5D').first;
      expect(updatedTrip.busId, 'B_REAL_05');
      expect(updatedTrip.isBusPendingAssign, isFalse);
    });

    test('TicketPdfBuilder & ZReportPdfBuilder emit valid PDF with deposit & TBA bus info', () async {
      final ticketBytes = await TicketPdfBuilder.buildPdf(
        const TicketPrintData(
          ticketId: 'TK_PDF_DEP',
          passengerName: 'Harsh',
          passengerPhone: '9888811111',
          seatNumber: 'L5',
          tripId: 'TR_TBA_1',
          boardingPoint: 'Surat',
          dropPoint: 'Rajkot',
          trackingUrl: 'https://yatra-pulse.web.app/track.html?ticket=TK_PDF_DEP',
          qrData: 'https://yatra-pulse.web.app/track.html?ticket=TK_PDF_DEP',
          busNumber: '',
          fareAmount: 1000,
          paidAmount: 400,
        ),
      );
      expect(ascii.decode(ticketBytes.take(5).toList()), '%PDF-');

      final zBytes = await ZReportPdfBuilder.buildZReportPdf(
        agencyName: 'Patel Travels',
        trip: Trip(
          id: 'TR_Z_DEP',
          tenantId: 'T_Z',
          busId: 'B1',
          driverId: 'D1',
          routeId: 'R1',
          status: TripStatus.completed,
          startDateTime: DateTime(2026, 12, 29, 8, 0),
        ),
        tickets: [
          Ticket(
            id: 'TK_Z_1',
            tenantId: 'T_Z',
            tripId: 'TR_Z_DEP',
            passengerName: 'Nitin',
            passengerPhone: '9000012345',
            seatNumber: 'L1',
            qrHash: 'H1',
            isScanned: true,
            bookedAt: DateTime(2026, 12, 29, 7, 0),
            fareAmount: 800,
            paidAmount: 300,
          ),
        ],
      );
      expect(ascii.decode(zBytes.take(5).toList()), '%PDF-');
    });

    test('Ticket.computeDiscount calculates Flat INR and Percentage cleanly and omits 0 in JSON', () {
      final pctRes = Ticket.computeDiscount(
        grossFare: 1400,
        value: 10,
        isPercent: true,
      );
      expect(pctRes.discountRs, 140);
      expect(pctRes.netFare, 1260);
      expect(pctRes.label, '10%');

      final flatRes = Ticket.computeDiscount(
        grossFare: 1400,
        value: 100,
        isPercent: false,
      );
      expect(flatRes.discountRs, 100);
      expect(flatRes.netFare, 1300);
      expect(flatRes.label, '₹100');

      final clamped = Ticket.computeDiscount(
        grossFare: 500,
        value: 999,
        isPercent: false,
      );
      expect(clamped.discountRs, 500);
      expect(clamped.netFare, 0);

      final t = Ticket(
        id: 'TK_DISC_1',
        tenantId: 'T1',
        tripId: 'TR1',
        passengerName: 'Raj',
        passengerPhone: '9000011111',
        seatNumber: 'L1,L2',
        qrHash: 'TK_DISC_1',
        isScanned: false,
        bookedAt: DateTime(2026, 12, 29),
        fareAmount: pctRes.netFare,
        discountAmount: pctRes.discountRs,
        discountLabel: pctRes.label,
        paidAmount: 500,
      );
      expect(t.grossFare, 1400);
      expect(t.balanceDue, 760);

      final restored = Ticket.fromJson(t.toJson());
      expect(restored.discountAmount, 140);
      expect(restored.discountLabel, '10%');
      expect(restored.grossFare, 1400);

      final noDisc = t.copyWith(discountAmount: 0, discountLabel: '');
      expect(noDisc.toJson().containsKey('discountAmount'), isFalse);
      expect(noDisc.toJson().containsKey('discountLabel'), isFalse);
    });

    test('EN/GU/HI localization exposes deposit, balance due, discount, and TBA strings', () {
      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.depositPaidFieldLabel, isNotEmpty);
        expect(l10n.balanceDueTitle, isNotEmpty);
        expect(l10n.assignBusQuickBtn, isNotEmpty);
        expect(l10n.busPendingTripDayBadge, isNotEmpty);
        expect(l10n.waConfirmBtn, isNotEmpty);
        expect(l10n.discountFieldLabel, isNotEmpty);
        expect(l10n.flatDiscountChip, isNotEmpty);
        expect(l10n.percentDiscountChip, isNotEmpty);
        expect(l10n.depositExceedsFareErr(700), isNotEmpty);
        expect(l10n.depositNegativeErr, isNotEmpty);
        expect(l10n.collectExceedsDueErr(200), isNotEmpty);
      }
    });

    testWidgets('TicketBookingForm rejects deposit exceeding total fare', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TicketBookingForm(tenantId: 'T_DEP_VAL'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final depositField = find.widgetWithText(TextFormField, 'Deposit / Paid (₹)');
      await tester.ensureVisible(depositField);
      await tester.enterText(depositField, '900');
      await tester.pumpAndSettle();

      expect(find.text('Deposit cannot exceed total fare (₹700).'), findsOneWidget);
    });
  });
}
