import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/eta_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';

void main() {
  group('TripTrackingPhase lifecycle tests', () {
    final now = DateTime(2026, 12, 1, 14, 0);

    test('returns futureScheduled when trip is 2 days later and scheduled', () {
      final trip = Trip(
        id: 'TR-FUT',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D101',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: now.add(const Duration(days: 2)),
      );
      expect(trip.trackingPhase(now: now), equals(TripTrackingPhase.futureScheduled));
    });

    test('returns atParking when trip is scheduled for today', () {
      final trip = Trip(
        id: 'TR-PARK',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D101',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: now.add(const Duration(hours: 2)),
      );
      expect(trip.trackingPhase(now: now), equals(TripTrackingPhase.atParking));
    });

    test('returns live when driver departs and marks trip live', () {
      final trip = Trip(
        id: 'TR-LIVE',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D101',
        routeId: 'RT001',
        status: TripStatus.live,
        startDateTime: now,
        departedAt: now,
      );
      expect(trip.trackingPhase(now: now), equals(TripTrackingPhase.live));
    });

    test('returns completed when trip is completed', () {
      final trip = Trip(
        id: 'TR-DONE',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D101',
        routeId: 'RT001',
        status: TripStatus.completed,
        startDateTime: now.subtract(const Duration(hours: 4)),
        completedAt: now,
      );
      expect(trip.trackingPhase(now: now), equals(TripTrackingPhase.completed));
    });
  });

  group('EtaService segment projection & dynamic stop ETA tests', () {
    test('stopStatus marks earlier stops passed, near stop current, and ahead stops upcoming', () {
      final route = SeedDataService.suratBardoliRoute;
      // Place bus right near Kamrej (index 5: 21.2700, 72.9600)
      final kamrej = route.stops[5];
      final suratCentral = route.stops[0];
      final bardoli = route.stops[6];

      expect(
        EtaService.stopStatus(
          stop: suratCentral,
          busLat: kamrej.latitude,
          busLng: kamrej.longitude,
          allStops: route.stops,
        ),
        equals(StopStatus.passed),
      );
      expect(
        EtaService.stopStatus(
          stop: kamrej,
          busLat: kamrej.latitude,
          busLng: kamrej.longitude,
          allStops: route.stops,
        ),
        equals(StopStatus.current),
      );
      expect(
        EtaService.stopStatus(
          stop: bardoli,
          busLat: kamrej.latitude,
          busLng: kamrej.longitude,
          allStops: route.stops,
        ),
        equals(StopStatus.upcoming),
      );
    });

    test('predictStopEtas produces monotonically increasing arrival times along route', () {
      final route = SeedDataService.suratBardoliRoute;
      final now = DateTime(2026, 12, 1, 16, 0);
      // Bus at Surat Central moving at 60 km/h
      final origin = route.stops.first;

      final predictions = EtaService.predictStopEtas(
        route: route,
        busLat: origin.latitude,
        busLng: origin.longitude,
        liveSpeedKmh: 60.0,
        now: now,
      );

      expect(predictions.length, equals(route.stops.length));
      expect(predictions.first.status, equals(StopStatus.current));

      final bardoli = predictions[6];
      final vyara = predictions[7];
      expect(bardoli.status, equals(StopStatus.upcoming));
      expect(vyara.status, equals(StopStatus.upcoming));
      expect(bardoli.etaMinutes, isNotNull);
      expect(vyara.etaMinutes, isNotNull);
      expect(vyara.etaMinutes!, greaterThan(bardoli.etaMinutes!));
      expect(
        vyara.estimatedArrivalTime!.isAfter(bardoli.estimatedArrivalTime!),
        isTrue,
      );
    });

    test('predictStopEtas respects higher live speed vs slower live speed', () {
      final route = SeedDataService.suratBardoliRoute;
      final now = DateTime(2026, 12, 1, 16, 0);
      final origin = route.stops.first;

      final fast = EtaService.predictStopEtas(
        route: route,
        busLat: origin.latitude,
        busLng: origin.longitude,
        liveSpeedKmh: 75.0,
        now: now,
      );
      final slow = EtaService.predictStopEtas(
        route: route,
        busLat: origin.latitude,
        busLng: origin.longitude,
        liveSpeedKmh: 20.0,
        now: now,
      );

      expect(fast[7].etaMinutes!, lessThan(slow[7].etaMinutes!));
    });

    test('delayed departure at 4:35 PM instead of 4:00 PM shifts all downstream stop ETAs by +35m', () {
      final route = SeedDataService.suratBardoliRoute;
      final scheduled4pm = DateTime(2026, 12, 2, 16, 0);
      final actual435pm = DateTime(2026, 12, 2, 16, 35);

      final onTimeTrip = Trip(
        id: 'TR-ONTIME',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: scheduled4pm,
      );
      final delayedTrip = onTimeTrip.copyWith(
        status: TripStatus.live,
        departedAt: actual435pm,
        delayMinutes: 35,
      );

      expect(delayedTrip.effectiveDelayMinutes(now: actual435pm), 35);
      expect(delayedTrip.effectiveDepartureTime(now: actual435pm), actual435pm);

      final basePreds = EtaService.predictStopEtas(
        route: route,
        referenceStartTime: onTimeTrip.effectiveDepartureTime(now: scheduled4pm),
        now: scheduled4pm,
      );
      final shiftedPreds = EtaService.predictStopEtas(
        route: route,
        referenceStartTime: delayedTrip.effectiveDepartureTime(now: actual435pm),
        now: actual435pm,
      );

      expect(
        shiftedPreds[6].estimatedArrivalTime!.difference(basePreds[6].estimatedArrivalTime!).inMinutes,
        equals(35),
      );
    });

    test('parked scheduled bus past departure time auto-slides effectiveDepartureTime to now', () {
      final scheduled4pm = DateTime(2026, 12, 2, 16, 0);
      final parkedAt420pm = DateTime(2026, 12, 2, 16, 20);
      final parkedTrip = Trip(
        id: 'TR-PARK-LATE',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: scheduled4pm,
      );
      expect(parkedTrip.effectiveDelayMinutes(now: parkedAt420pm), 20);
      expect(parkedTrip.effectiveDepartureTime(now: parkedAt420pm), parkedAt420pm);
    });
  });
}
