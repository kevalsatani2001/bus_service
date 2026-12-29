import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/config/app_config.dart';

void main() {
  group('AppConfig tracking URL helpers', () {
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

    test('Native Firestore TTL retention helpers compute 45d post-trip & 30d notice expiry', () {
      final bookingTime = DateTime.utc(2026, 12, 1, 10, 0);
      final tripStart = DateTime.utc(2027, 1, 30, 8, 0); // 60 days advance booking

      final ticketExp = AppConfig.resolveTicketExpireAt(
        bookedAt: bookingTime,
        tripStartTime: tripStart,
      );
      expect(
        ticketExp,
        equals(tripStart.add(const Duration(days: AppConfig.tripAndTicketRetentionDays))),
      );

      final fallbackExp = AppConfig.resolveTicketExpireAt(bookedAt: bookingTime);
      expect(
        fallbackExp,
        equals(bookingTime.add(const Duration(days: AppConfig.tripAndTicketRetentionDays))),
      );

      final noticeExp = AppConfig.resolveNoticeExpireAt(bookingTime);
      expect(
        noticeExp,
        equals(bookingTime.add(const Duration(days: AppConfig.noticeAndAlertRetentionDays))),
      );
    });
  });
}
