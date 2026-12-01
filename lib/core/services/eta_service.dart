import 'dart:math';
import 'package:bus_service/core/models/models.dart';

/// Predicted arrival details for a single [RouteStop].
class StopEtaPrediction {
  final RouteStop stop;
  final StopStatus status;
  final double distanceKm;
  final int? etaMinutes;
  final DateTime? estimatedArrivalTime;

  const StopEtaPrediction({
    required this.stop,
    required this.status,
    required this.distanceKm,
    this.etaMinutes,
    this.estimatedArrivalTime,
  });
}

/// Calculates route-projected live ETA, stop statuses, and per-stop arrival times.
class EtaService {
  EtaService._();

  static const double _baselineSpeedKmh = 45.0;
  static const double _stationaryFallbackSpeedKmh = 42.0;
  static const double _roadFactor = 1.18;
  static const int _dwellMinutesPerStop = 2;

  /// Haversine distance in kilometres between two coordinates.
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _toRad(double deg) => deg * pi / 180;

  /// Blended effective cruising speed (km/h) for realistic ETA predictions.
  static double effectiveSpeedKmh(double? liveSpeedKmh) {
    if (liveSpeedKmh != null && liveSpeedKmh > 10.0) {
      return (0.65 * liveSpeedKmh + 0.35 * _baselineSpeedKmh).clamp(18.0, 85.0);
    }
    return _stationaryFallbackSpeedKmh;
  }

  /// Returns estimated minutes to reach destination from current bus position.
  static int estimateMinutes({
    required double busLat,
    required double busLng,
    required double destLat,
    required double destLng,
    double? liveSpeedKmh,
  }) {
    final km = distanceKm(busLat, busLng, destLat, destLng) * _roadFactor;
    if (km < 0.5) return 1;
    final speed = effectiveSpeedKmh(liveSpeedKmh);
    return max(1, (km / speed * 60).round());
  }

  /// Formats ETA for display.
  static String formatEta(int minutes) {
    if (minutes <= 0) return 'Arrived';
    if (minutes < 60) return '$minutes mins';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m > 0 ? '$h hr $m mins' : '$h hr';
  }

  /// Formats a [DateTime] into a readable clock time (e.g. `05:14 PM`).
  static String formatClockTime(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
  }

  /// Formats a [DateTime] into readable date + time (e.g. `03 Dec 2026, 05:14 PM`).
  static String formatDateTime(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, ${formatClockTime(dt)}';
  }

  /// Determines stop status based on route-segment projection of the bus GPS.
  static StopStatus stopStatus({
    required RouteStop stop,
    required double busLat,
    required double busLng,
    required List<RouteStop> allStops,
  }) {
    if (allStops.isEmpty) return StopStatus.upcoming;
    final sorted = List<RouteStop>.from(allStops)
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final proj = _projectBusOntoRoute(busLat, busLng, sorted);
    final idx = sorted.indexWhere((s) => s.id == stop.id && s.orderIndex == stop.orderIndex);
    if (idx == -1) return StopStatus.upcoming;
    return _statusForSortedIndex(idx, proj);
  }

  /// Computes dynamic stop-by-stop status, route distance, ETA minutes, and predicted clock times.
  static List<StopEtaPrediction> predictStopEtas({
    required BusRoute route,
    double? busLat,
    double? busLng,
    double? liveSpeedKmh,
    DateTime? referenceStartTime,
    DateTime? now,
    bool isCompleted = false,
  }) {
    final sorted = List<RouteStop>.from(route.stops)
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    if (sorted.isEmpty) return const [];

    final refNow = now ?? DateTime.now();

    if (isCompleted) {
      return sorted
          .map((s) => StopEtaPrediction(stop: s, status: StopStatus.passed, distanceKm: 0))
          .toList();
    }

    // Before live GPS starts: predict scheduled timetable from referenceStartTime along road distance.
    if (busLat == null || busLng == null) {
      final start = referenceStartTime ?? refNow;
      return List<StopEtaPrediction>.generate(sorted.length, (i) {
        final stop = sorted[i];
        final rawKm = _distanceAlongRoute(sorted, i);
        final roadKm = stop.distanceFromOriginKm ?? (rawKm * _roadFactor);
        final mins = stop.estimatedMinutesFromOrigin ??
            (i == 0
                ? 0
                : max(
                    1,
                    (roadKm / _baselineSpeedKmh * 60).round() +
                        ((i - 1) * _dwellMinutesPerStop),
                  ));
        return StopEtaPrediction(
          stop: stop,
          status: StopStatus.upcoming,
          distanceKm: roadKm,
          etaMinutes: mins,
          estimatedArrivalTime: start.add(Duration(minutes: mins)),
        );
      });
    }

    final proj = _projectBusOntoRoute(busLat, busLng, sorted);
    final speed = effectiveSpeedKmh(liveSpeedKmh);
    final stationaryBuffer = (liveSpeedKmh != null && liveSpeedKmh <= 5.0) ? 2 : 0;

    return List<StopEtaPrediction>.generate(sorted.length, (i) {
      final status = _statusForSortedIndex(i, proj);
      if (status == StopStatus.passed) {
        return StopEtaPrediction(stop: sorted[i], status: status, distanceKm: 0);
      }
      if (status == StopStatus.current) {
        return StopEtaPrediction(
          stop: sorted[i],
          status: status,
          distanceKm: 0,
          etaMinutes: 0,
          estimatedArrivalTime: refNow,
        );
      }

      // Upcoming stop: trace from current bus GPS -> next stop -> target stop i along route.
      final nextIdx = proj.nextStopIndex;
      double rawKm;
      if (i <= nextIdx) {
        rawKm = distanceKm(busLat, busLng, sorted[i].latitude, sorted[i].longitude);
      } else {
        rawKm = distanceKm(busLat, busLng, sorted[nextIdx].latitude, sorted[nextIdx].longitude) +
            _distanceBetweenStops(sorted, nextIdx, i);
      }
      final roadKm = rawKm * _roadFactor;
      final intermediateStops = max(0, i - nextIdx);
      final etaMins = max(
        1,
        (roadKm / speed * 60).round() +
            (intermediateStops * _dwellMinutesPerStop) +
            (rawKm > 0.5 ? stationaryBuffer : 0),
      );

      return StopEtaPrediction(
        stop: sorted[i],
        status: status,
        distanceKm: roadKm,
        etaMinutes: etaMins,
        estimatedArrivalTime: refNow.add(Duration(minutes: etaMins)),
      );
    });
  }

  static StopStatus _statusForSortedIndex(int index, _RouteProjection proj) {
    if (proj.atStopIndex != null) {
      if (index < proj.atStopIndex!) return StopStatus.passed;
      if (index == proj.atStopIndex!) return StopStatus.current;
      return StopStatus.upcoming;
    }
    if (index <= proj.segmentIndex) return StopStatus.passed;
    return StopStatus.upcoming;
  }

  static _RouteProjection _projectBusOntoRoute(
    double busLat,
    double busLng,
    List<RouteStop> sorted,
  ) {
    var closestIdx = 0;
    var minStopDist = double.infinity;
    for (var i = 0; i < sorted.length; i++) {
      final d = distanceKm(busLat, busLng, sorted[i].latitude, sorted[i].longitude);
      if (d < minStopDist) {
        minStopDist = d;
        closestIdx = i;
      }
    }

    if (sorted.length == 1) {
      return _RouteProjection(
        segmentIndex: 0,
        nextStopIndex: 0,
        atStopIndex: minStopDist <= 0.8 ? 0 : null,
      );
    }

    var bestSeg = 0;
    var bestPerpDist = double.infinity;

    for (var i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      final kx = 111.32 * cos(_toRad(a.latitude));
      const ky = 110.574;

      final abx = (b.longitude - a.longitude) * kx;
      final aby = (b.latitude - a.latitude) * ky;
      final apx = (busLng - a.longitude) * kx;
      final apy = (busLat - a.latitude) * ky;

      final abLenSq = abx * abx + aby * aby;
      final t = abLenSq > 1e-9 ? ((apx * abx + apy * aby) / abLenSq).clamp(0.0, 1.0) : 0.0;
      final dx = apx - t * abx;
      final dy = apy - t * aby;
      final dist = sqrt(dx * dx + dy * dy);

      if (dist < bestPerpDist) {
        bestPerpDist = dist;
        bestSeg = i;
      }
    }

    final int? atStop = minStopDist <= 0.8 ? closestIdx : null;
    final nextIdx = atStop != null
        ? min(sorted.length - 1, atStop + 1)
        : min(sorted.length - 1, bestSeg + 1);

    return _RouteProjection(
      segmentIndex: bestSeg,
      nextStopIndex: nextIdx,
      atStopIndex: atStop,
    );
  }

  static double _distanceBetweenStops(List<RouteStop> stops, int startIdx, int endIdx) {
    var total = 0.0;
    for (var i = startIdx; i < endIdx && i < stops.length - 1; i++) {
      total += distanceKm(
        stops[i].latitude,
        stops[i].longitude,
        stops[i + 1].latitude,
        stops[i + 1].longitude,
      );
    }
    return total;
  }

  static double _distanceAlongRoute(List<RouteStop> stops, int index) =>
      _distanceBetweenStops(stops, 0, index);
}

class _RouteProjection {
  final int segmentIndex;
  final int nextStopIndex;
  final int? atStopIndex;

  const _RouteProjection({
    required this.segmentIndex,
    required this.nextStopIndex,
    this.atStopIndex,
  });
}
