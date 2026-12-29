import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/z_report_auto_save_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/z_report_pdf_builder.dart';

void main() {
  group('Trip Closing Z-Report PDF & Auto-Save Service', () {
    setUp(() {
      ZReportAutoSaveService.instance.resetForTest();
    });

    test('ZReportPdfBuilder generates valid non-empty PDF with trip ledger', () async {
      final trip = Trip(
        id: 'TR_Z_101',
        tenantId: 'T_Z',
        busId: 'B_Z',
        driverId: 'D_Z',
        conductorId: 'C_Z',
        routeId: 'R_Z',
        status: TripStatus.completed,
        startDateTime: DateTime(2026, 12, 29, 7, 30),
        departedAt: DateTime(2026, 12, 29, 7, 35),
        completedAt: DateTime(2026, 12, 29, 13, 15),
      );
      const bus = Bus(
        id: 'B_Z',
        tenantId: 'T_Z',
        busNumber: 'GJ-05-YP-8899',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      const route = BusRoute(
        id: 'R_Z',
        tenantId: 'T_Z',
        name: 'Surat -> Rajkot',
        origin: 'Surat',
        destination: 'Rajkot',
        stops: [
          RouteStop(
            id: 'S1',
            name: 'Surat',
            nameGuj: 'સુરત',
            latitude: 21.1702,
            longitude: 72.8311,
            orderIndex: 0,
            isBoardingPoint: true,
          ),
          RouteStop(
            id: 'S2',
            name: 'Rajkot',
            nameGuj: 'રાજકોટ',
            latitude: 22.3039,
            longitude: 70.8022,
            orderIndex: 1,
            isDropPoint: true,
          ),
        ],
        totalDistanceKm: 420,
      );
      const driver = UserStaff(
        uid: 'D_Z',
        tenantId: 'T_Z',
        role: UserRole.driver,
        name: 'Rameshbhai',
        phone: '9876543210',
      );
      const conductor = UserStaff(
        uid: 'C_Z',
        tenantId: 'T_Z',
        role: UserRole.conductor,
        name: 'Maheshbhai',
        phone: '9876500000',
      );
      final tickets = [
        Ticket(
          id: 'TK_1',
          tripId: 'TR_Z_101',
          tenantId: 'T_Z',
          passengerName: 'Kiran Patel',
          passengerPhone: '9000011111',
          seatNumber: 'L1,L2',
          boardingPoint: 'Surat',
          dropPoint: 'Rajkot',
          fareAmount: 1600,
          adjustmentAmount: 100,
          pickedSeats: const ['L1', 'L2'],
          qrHash: 'HASH1',
          isScanned: true,
          bookedAt: DateTime(2026, 12, 29, 6, 0),
        ),
        Ticket(
          id: 'TK_2',
          tripId: 'TR_Z_101',
          tenantId: 'T_Z',
          passengerName: 'Meet Shah',
          passengerPhone: '9000022222',
          seatNumber: 'U3',
          boardingPoint: 'Vadodara',
          dropPoint: 'Rajkot',
          fareAmount: 500,
          status: TicketStatus.cancelled,
          cancellationFee: 125,
          refundAmount: 375,
          refundStatus: RefundStatus.refunded,
          refundMethod: 'UPI',
          qrHash: 'HASH2',
          isScanned: false,
          bookedAt: DateTime(2026, 12, 29, 6, 30),
        ),
      ];

      final bytes = await ZReportPdfBuilder.buildZReportPdf(
        agencyName: 'Patel Travels',
        trip: trip,
        bus: bus,
        route: route,
        driver: driver,
        conductor: conductor,
        tickets: tickets,
      );

      expect(bytes.length, greaterThan(500));
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    });

    test('checkAndExportCompletedTrips saves completed trips once to selected directory', () async {
      final tempDir = await Directory.systemTemp.createTemp('yp_zreport_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await ZReportAutoSaveService.instance.saveSettings(
        'T_AUTO',
        enabled: true,
        directoryPath: tempDir.path,
      );

      final completedTrip = Trip(
        id: 'TR_DONE_1',
        tenantId: 'T_AUTO',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.completed,
        startDateTime: DateTime(2026, 12, 29, 8, 0),
        completedAt: DateTime(2026, 12, 29, 14, 0),
      );
      final liveTrip = Trip(
        id: 'TR_LIVE_1',
        tenantId: 'T_AUTO',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.live,
        startDateTime: DateTime(2026, 12, 29, 18, 0),
      );

      final savedFirst =
          await ZReportAutoSaveService.instance.checkAndExportCompletedTrips(
        tenantId: 'T_AUTO',
        agencyName: 'Royal Travels',
        trips: [completedTrip, liveTrip],
        buses: const [
          Bus(
            id: 'B1',
            tenantId: 'T_AUTO',
            busNumber: 'GJ-01-Z-4455',
            totalSeats: 36,
            layoutType: BusLayoutType.sleeper,
          ),
        ],
        routes: const [
          BusRoute(
            id: 'R1',
            tenantId: 'T_AUTO',
            name: 'Ahmedabad -> Surat',
            origin: 'Ahmedabad',
            destination: 'Surat',
            stops: [],
          ),
        ],
        staff: const [],
        preloadedTicketsByTrip: {
          'TR_DONE_1': [
            Ticket(
              id: 'TK_DONE_1',
              tripId: 'TR_DONE_1',
              tenantId: 'T_AUTO',
              passengerName: 'Jigar',
              passengerPhone: '9888877777',
              seatNumber: 'L1',
              boardingPoint: 'Ahmedabad',
              dropPoint: 'Surat',
              fareAmount: 750,
              qrHash: 'H1',
              isScanned: false,
              bookedAt: DateTime(2026, 12, 29, 7, 0),
            ),
          ],
        },
      );

      expect(savedFirst.length, 1);
      final file = File(savedFirst.first);
      expect(await file.exists(), isTrue);
      expect(await file.length(), greaterThan(500));

      // Running check a second time must NOT duplicate or re-export same trip
      final savedSecond =
          await ZReportAutoSaveService.instance.checkAndExportCompletedTrips(
        tenantId: 'T_AUTO',
        agencyName: 'Royal Travels',
        trips: [completedTrip, liveTrip],
        buses: const [],
        routes: const [],
        staff: const [],
        preloadedTicketsByTrip: const {'TR_DONE_1': []},
      );
      expect(savedSecond, isEmpty);
    });

    test('EN/GU/HI localization exposes notice cleanup & Z-Report strings', () {
      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.deleteNoticeTooltip, isNotEmpty);
        expect(l10n.clearReadNoticesBtn, isNotEmpty);
        expect(l10n.clearAllNoticesBtn, isNotEmpty);
        expect(l10n.zReportSectionTitle, isNotEmpty);
        expect(l10n.zReportAutoSaveToggle, isNotEmpty);
        expect(l10n.browseFolderBtn, isNotEmpty);
        expect(l10n.zReportSavedSnack('/tmp/z.pdf'), contains('/tmp/z.pdf'));
      }
    });
  });
}
