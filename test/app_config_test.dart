import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/config/app_config.dart';

void main() {
  group('AppConfig tracking URL helpers', () {
    test('trackingUrl generates track.html query URL', () {
      expect(
        AppConfig.trackingUrl('TICK-1042'),
        equals('https://building-guard-app.web.app/track.html?ticket=TICK-1042'),
      );
    });

    test('ticketIdFromUrl extracts ticket from track.html query param', () {
      expect(
        AppConfig.ticketIdFromUrl(
          'https://building-guard-app.web.app/track.html?ticket=TICK-1042',
        ),
        equals('TICK-1042'),
      );
    });

    test('ticketIdFromUrl still supports legacy /track/ and /passenger/trip-details/ URLs', () {
      expect(
        AppConfig.ticketIdFromUrl('https://building-guard-app.web.app/track/TICK-1042'),
        equals('TICK-1042'),
      );
      expect(
        AppConfig.ticketIdFromUrl('https://building-guard-app.web.app/passenger/trip-details/TICK-999'),
        equals('TICK-999'),
      );
    });

    test('ticketIdFromUrl returns null for empty or non-URL input', () {
      expect(AppConfig.ticketIdFromUrl(''), isNull);
      expect(AppConfig.ticketIdFromUrl('{"ticketId":"123"}'), isNull);
    });
  });
}
