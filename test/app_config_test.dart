import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';

void main() {
  group('AppConfig tracking URL & Retention TTL helpers', () {
    test('trackingUrl generates track.html query URL', () {
      expect(
        AppConfig.trackingUrl('TICK-1042'),
        equals('https://yatra-pulse.web.app/track.html?ticket=TICK-1042'),
      );
    });

    test('ticketIdFromUrl extracts ticket from track.html query param', () {
      expect(
        AppConfig.ticketIdFromUrl(
          'https://yatra-pulse.web.app/track.html?ticket=TICK-1042',
        ),
        equals('TICK-1042'),
      );
    });

    test('ticketIdFromUrl still supports legacy /track/ and /passenger/trip-details/ URLs', () {
      expect(
        AppConfig.ticketIdFromUrl('https://yatra-pulse.web.app/track/TICK-1042'),
        equals('TICK-1042'),
      );
      expect(
        AppConfig.ticketIdFromUrl('https://yatra-pulse.web.app/passenger/trip-details/TICK-999'),
        equals('TICK-999'),
      );
    });

    test('ticketIdFromUrl returns null for empty or non-URL input', () {
      expect(AppConfig.ticketIdFromUrl(''), isNull);
      expect(AppConfig.ticketIdFromUrl('{"ticketId":"123"}'), isNull);
    });

    test('Native Firestore TTL retention helpers compute default & per-agency expiry', () {
      final bookingTime = DateTime.utc(2026, 12, 1, 10, 0);
      final tripStart = DateTime.utc(2027, 1, 30, 8, 0);

      final ticketExp = AppConfig.resolveTicketExpireAt(
        bookedAt: bookingTime,
        tripStartTime: tripStart,
      );
      expect(
        ticketExp,
        equals(tripStart.add(const Duration(days: AppConfig.tripAndTicketRetentionDays))),
      );

      final customExp = AppConfig.resolveTicketExpireAt(
        bookedAt: bookingTime,
        tripStartTime: tripStart,
        retentionDays: 15,
      );
      expect(customExp, equals(tripStart.add(const Duration(days: 15))));

      final noticeExp = AppConfig.resolveNoticeExpireAt(
        bookingTime,
        retentionDays: 7,
      );
      expect(noticeExp, equals(bookingTime.add(const Duration(days: 7))));
    });

    test('Admin updateAgencyRetention & purgeAgencyOldOperationalData preserve future trips', () async {
      final now = DateTime(2026, 12, 29, 12, 0);
      final tenant = Tenant(
        id: 'T_RET_1',
        name: 'Khodiyar Travels',
        isActive: true,
        status: 'approved',
        createdAt: DateTime(2026, 1, 1),
      );
      await FirestoreService.instance.saveTenant(tenant);
      await FirestoreService.instance.updateAgencyRetention(
        'T_RET_1',
        dataRetentionDays: 20,
        noticeRetentionDays: 10,
      );

      expect(FirestoreService.instance.retentionForTenant('T_RET_1'), (20, 10));

      final oldTrip = Trip(
        id: 'TR_OLD_RET',
        tenantId: 'T_RET_1',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.completed,
        startDateTime: now.subtract(const Duration(days: 35)),
        completedAt: now.subtract(const Duration(days: 34)),
      );
      final futureTrip = Trip(
        id: 'TR_FUT_RET',
        tenantId: 'T_RET_1',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.scheduled,
        startDateTime: now.add(const Duration(days: 10)),
      );
      await FirestoreService.instance.addTrip(oldTrip);
      await FirestoreService.instance.addTrip(futureTrip);

      final oldTicket = Ticket(
        id: 'TK_OLD_RET',
        tenantId: 'T_RET_1',
        tripId: 'TR_OLD_RET',
        passengerName: 'Old Pax',
        passengerPhone: '9000011111',
        seatNumber: 'L1',
        qrHash: 'H_OLD',
        isScanned: true,
        bookedAt: now.subtract(const Duration(days: 40)),
      );
      // Booked 25 days ago for a future trip -> MUST BE KEPT!
      final advanceFutureTicket = Ticket(
        id: 'TK_FUT_RET',
        tenantId: 'T_RET_1',
        tripId: 'TR_FUT_RET',
        passengerName: 'Future Pax',
        passengerPhone: '9000022222',
        seatNumber: 'L2',
        qrHash: 'H_FUT',
        isScanned: false,
        bookedAt: now.subtract(const Duration(days: 25)),
      );
      await FirestoreService.instance.saveTicket(oldTicket);
      await FirestoreService.instance.saveTicket(advanceFutureTicket);

      final purged =
          await FirestoreService.instance.purgeAgencyOldOperationalData(
        'T_RET_1',
        dataRetentionDays: 20,
        noticeRetentionDays: 10,
        nowOverride: now,
      );

      expect(purged.trips, 1);
      expect(purged.tickets, 1);

      final remainingTrips = await FirestoreService.instance.getTrips('T_RET_1');
      expect(remainingTrips.map((t) => t.id), equals(['TR_FUT_RET']));

      final remainingTickets =
          await FirestoreService.instance.getTenantTickets('T_RET_1');
      expect(remainingTickets.map((t) => t.id), equals(['TK_FUT_RET']));

      for (final lang in AppLanguage.values) {
        final l10n = AppL10n(lang);
        expect(l10n.dataRetentionBtn, isNotEmpty);
        expect(l10n.saveAndCleanNowBtn, isNotEmpty);
      }
    });
  });
}
