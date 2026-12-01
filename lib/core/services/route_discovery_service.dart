import 'dart:convert';
import 'dart:math' as math;
import 'package:bus_service/core/models/route_stop.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A geographic place candidate returned by search or map tap.
class RoutePlace {
  final String name;
  final String subtitle;
  final double latitude;
  final double longitude;
  final String? nameGuj;

  const RoutePlace({
    required this.name,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    this.nameGuj,
  });
}

/// Auto-discovered highway route between origin and destination.
class DiscoveredRoute {
  final List<LatLng> polylinePoints;
  final double totalDistanceKm;
  final int estimatedDurationMinutes;
  final List<RouteStop> stops;

  const DiscoveredRoute({
    required this.polylinePoints,
    required this.totalDistanceKm,
    required this.estimatedDurationMinutes,
    required this.stops,
  });
}

/// Free OpenStreetMap + OSRM + BigDataCloud highway route & stop auto-discovery.
class RouteDiscoveryService {
  RouteDiscoveryService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const _headers = {
    'User-Agent': 'BusServiceApp/1.0 (https://building-guard-app.web.app)',
    'Accept': 'application/json',
  };

  /// Realistic intercity bus duration accounting for tolls, city traffic & halts.
  static int busDurationFromOsrm(double distanceKm, double osrmDurationMinutes) {
    final osrmAdjusted = osrmDurationMinutes * 1.38;
    final avgBusFloor = (distanceKm / 54.0) * 60.0;
    return math.max(10, math.max(osrmAdjusted, avgBusFloor).round());
  }

  /// Haversine distance in kilometers.
  static double haversineKm(
      double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;

  /// Cumulative km array for [polyline], same length as [polyline].
  static List<double> cumulativeKmAlong(List<LatLng> polyline) {
    if (polyline.isEmpty) return const [];
    final cum = <double>[0.0];
    for (var i = 1; i < polyline.length; i++) {
      cum.add(cum.last +
          haversineKm(
            polyline[i - 1].latitude,
            polyline[i - 1].longitude,
            polyline[i].latitude,
            polyline[i].longitude,
          ));
    }
    return cum;
  }

  /// Projects a point onto [polyline] returning `(distanceToLineKm, distanceAlongKm)`.
  static ({double offRouteKm, double alongKm}) projectOntoPolyline(
    List<LatLng> polyline,
    List<double> cumKm,
    double lat,
    double lng,
  ) {
    if (polyline.isEmpty) return (offRouteKm: 0, alongKm: 0);
    if (polyline.length == 1) {
      return (
        offRouteKm: haversineKm(
            lat, lng, polyline.first.latitude, polyline.first.longitude),
        alongKm: 0,
      );
    }
    var bestOff = double.infinity;
    var bestAlong = 0.0;
    for (var i = 0; i < polyline.length - 1; i++) {
      final a = polyline[i];
      final b = polyline[i + 1];
      final segLen = cumKm[i + 1] - cumKm[i];
      final kx = math.cos(_toRad((a.latitude + b.latitude) / 2)) * 111.32;
      const ky = 111.32;
      final ax = a.longitude * kx;
      final ay = a.latitude * ky;
      final bx = b.longitude * kx;
      final by = b.latitude * ky;
      final px = lng * kx;
      final py = lat * ky;
      final dx = bx - ax;
      final dy = by - ay;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0
          ? 0.0
          : (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0);
      final projX = ax + t * dx;
      final projY = ay + t * dy;
      final d = math.sqrt((px - projX) * (px - projX) + (py - projY) * (py - projY));
      if (d < bestOff) {
        bestOff = d;
        bestAlong = cumKm[i] + t * segLen;
      }
    }
    return (offRouteKm: bestOff, alongKm: bestAlong);
  }

  /// Autocomplete search for cities, towns, and bus pickup spots via Photon + Nominatim fallback.
  Future<List<RoutePlace>> searchPlaces(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    // 1. Primary: Photon (fast OSM search biased around Gujarat / Western India)
    try {
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': trimmed,
        'limit': '7',
        'lat': '22.2587',
        'lon': '71.1924',
      });
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final features = data['features'] as List<dynamic>? ?? const [];
        final out = <RoutePlace>[];
        for (final raw in features) {
          final f = raw as Map<String, dynamic>;
          final props = f['properties'] as Map<String, dynamic>? ?? const {};
          final coords =
              (f['geometry'] as Map<String, dynamic>?)?['coordinates']
                  as List<dynamic>?;
          if (coords == null || coords.length < 2) continue;
          final name = (props['name'] ??
                  props['city'] ??
                  props['town'] ??
                  props['village'] ??
                  '')
              .toString()
              .trim();
          if (name.isEmpty) continue;
          final parts = <String>[
            if ((props['city'] ?? '').toString().isNotEmpty &&
                props['city'].toString() != name)
              props['city'].toString(),
            if ((props['state'] ?? '').toString().isNotEmpty)
              props['state'].toString(),
            if ((props['country'] ?? '').toString().isNotEmpty)
              props['country'].toString(),
          ];
          out.add(RoutePlace(
            name: name,
            subtitle: parts.join(', '),
            longitude: (coords[0] as num).toDouble(),
            latitude: (coords[1] as num).toDouble(),
          ));
        }
        if (out.isNotEmpty) return out;
      }
    } catch (_) {}

    // 2. Fallback: Nominatim India search
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': trimmed,
        'format': 'json',
        'limit': '6',
        'countrycodes': 'in',
      });
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        return list.map((item) {
          final m = item as Map<String, dynamic>;
          final display = (m['display_name'] ?? '').toString();
          final segments = display.split(',');
          final name = segments.isNotEmpty ? segments.first.trim() : trimmed;
          final sub = segments.length > 1
              ? segments.skip(1).take(3).map((s) => s.trim()).join(', ')
              : '';
          return RoutePlace(
            name: name,
            subtitle: sub,
            latitude: double.tryParse('${m['lat']}') ?? 0,
            longitude: double.tryParse('${m['lon']}') ?? 0,
          );
        }).toList();
      }
    } catch (_) {}

    return const [];
  }

  /// Reverse-geocodes coordinates using BigDataCloud's fast free client endpoint.
  Future<RoutePlace?> reversePlace(double lat, double lng) async {
    try {
      final uri = Uri.https(
        'api.bigdatacloud.net',
        '/data/reverse-geocode-client',
        {
          'latitude': lat.toStringAsFixed(5),
          'longitude': lng.toStringAsFixed(5),
          'localityLanguage': 'en',
        },
      );
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final locality = (data['locality'] ?? '').toString().trim();
      final city = (data['city'] ?? '').toString().trim();
      final primary = city.isNotEmpty
          ? city
          : (locality.isNotEmpty ? locality : '');
      if (primary.isEmpty) return null;
      final state = (data['principalSubdivision'] ?? '').toString().trim();
      return RoutePlace(
        name: primary,
        subtitle: state,
        latitude: lat,
        longitude: lng,
      );
    } catch (_) {
      return null;
    }
  }

  /// Calls OSRM driving route + samples highway points in parallel to auto-detect stops & times.
  Future<DiscoveredRoute> discoverRoute({
    required RoutePlace origin,
    required RoutePlace destination,
    List<RoutePlace> viaStops = const [],
  }) async {
    final waypoints = [origin, ...viaStops, destination];
    final coordParam = waypoints
        .map((w) => '${w.longitude.toStringAsFixed(5)},${w.latitude.toStringAsFixed(5)}')
        .join(';');

    final osrmUri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/$coordParam',
      {
        'overview': 'simplified',
        'geometries': 'geojson',
      },
    );

    final resp = await _client
        .get(osrmUri, headers: _headers)
        .timeout(const Duration(seconds: 12));

    if (resp.statusCode != 200) {
      throw Exception('Routing service returned HTTP ${resp.statusCode}');
    }

    final payload = jsonDecode(resp.body) as Map<String, dynamic>;
    final routes = payload['routes'] as List<dynamic>? ?? const [];
    if (routes.isEmpty) {
      throw Exception('No drivable road route found between these places');
    }

    final primary = routes.first as Map<String, dynamic>;
    final rawDistanceKm = ((primary['distance'] as num? ?? 0) / 1000.0);
    final rawOsrmMin = ((primary['duration'] as num? ?? 0) / 60.0);
    final coords =
        ((primary['geometry'] as Map<String, dynamic>)['coordinates']
            as List<dynamic>);

    final polyline = coords
        .map((c) {
          final pair = c as List<dynamic>;
          return LatLng(
            (pair[1] as num).toDouble(),
            (pair[0] as num).toDouble(),
          );
        })
        .toList();

    final cumKm = cumulativeKmAlong(polyline);
    final polyTotalKm = cumKm.isNotEmpty ? cumKm.last : rawDistanceKm;
    final totalKm = rawDistanceKm > 0 ? rawDistanceKm : polyTotalKm;
    final totalBusMinutes = busDurationFromOsrm(totalKm, rawOsrmMin);

    // Sample intermediate points roughly every 35 km (capped between 4 and 14 calls).
    final sampleCount = (totalKm / 35.0).round().clamp(4, 14);
    final sampledPlaces = <({RoutePlace place, double alongKm})>[];

    if (polyline.length > 2) {
      final sampleIndices = <int>{};
      for (var k = 1; k < sampleCount; k++) {
        final idx = ((k / sampleCount) * (polyline.length - 1)).round();
        if (idx > 0 && idx < polyline.length - 1) {
          sampleIndices.add(idx);
        }
      }
      final reverseResults = await Future.wait(
        sampleIndices.map((idx) async {
          final pt = polyline[idx];
          final place = await reversePlace(pt.latitude, pt.longitude);
          return place == null
              ? null
              : (place: place, alongKm: cumKm[idx]);
        }),
      );
      for (final hit in reverseResults) {
        if (hit != null) sampledPlaces.add(hit);
      }
    }

    // Add explicit viaStops snapped onto the polyline.
    final explicitStops = <({RoutePlace place, double alongKm})>[];
    for (final via in viaStops) {
      final proj = projectOntoPolyline(
        polyline,
        cumKm,
        via.latitude,
        via.longitude,
      );
      explicitStops.add((place: via, alongKm: proj.alongKm));
    }

    final stops = buildOrderedStops(
      origin: origin,
      destination: destination,
      sampledIntermediate: sampledPlaces,
      explicitVia: explicitStops,
      totalDistanceKm: totalKm,
      polyTotalKm: polyTotalKm > 0 ? polyTotalKm : totalKm,
      totalDurationMinutes: totalBusMinutes,
    );

    return DiscoveredRoute(
      polylinePoints: polyline,
      totalDistanceKm: double.parse(totalKm.toStringAsFixed(1)),
      estimatedDurationMinutes: totalBusMinutes,
      stops: stops,
    );
  }

  /// Combines origin, intermediate towns, explicit via stops, and destination
  /// without duplicate consecutive names and with proportional travel timings.
  static List<RouteStop> buildOrderedStops({
    required RoutePlace origin,
    required RoutePlace destination,
    required List<({RoutePlace place, double alongKm})> sampledIntermediate,
    List<({RoutePlace place, double alongKm})> explicitVia = const [],
    required double totalDistanceKm,
    required double polyTotalKm,
    required int totalDurationMinutes,
  }) {
    String cleanKey(String name) => name.toLowerCase().trim();

    final seenNames = <String>{
      cleanKey(origin.name),
      cleanKey(destination.name),
    };

    final merged = <({RoutePlace place, double alongKm, bool isExplicit})>[
      for (final v in explicitVia)
        (place: v.place, alongKm: v.alongKm, isExplicit: true),
      for (final s in sampledIntermediate)
        (place: s.place, alongKm: s.alongKm, isExplicit: false),
    ]..sort((a, b) => a.alongKm.compareTo(b.alongKm));

    final filtered = <({RoutePlace place, double alongKm})>[];
    for (final item in merged) {
      final key = cleanKey(item.place.name);
      if (key.isEmpty) continue;
      if (!item.isExplicit && seenNames.contains(key)) continue;
      // Avoid very close duplicate stops (< 6 km apart) unless explicitly added.
      if (!item.isExplicit &&
          filtered.isNotEmpty &&
          (item.alongKm - filtered.last.alongKm).abs() < 6.0) {
        continue;
      }
      seenNames.add(key);
      filtered.add((place: item.place, alongKm: item.alongKm));
    }

    final scale = polyTotalKm > 0 ? totalDistanceKm / polyTotalKm : 1.0;

    final result = <RouteStop>[
      RouteStop(
        id: 'ST00',
        name: origin.name,
        nameGuj: origin.nameGuj ?? origin.name,
        latitude: origin.latitude,
        longitude: origin.longitude,
        orderIndex: 0,
        isBoardingPoint: true,
        isDropPoint: false,
        distanceFromOriginKm: 0.0,
        estimatedMinutesFromOrigin: 0,
      ),
    ];

    for (var i = 0; i < filtered.length; i++) {
      final item = filtered[i];
      final distKm = (item.alongKm * scale).clamp(1.0, math.max(1.0, totalDistanceKm - 1.0));
      final frac = totalDistanceKm > 0 ? distKm / totalDistanceKm : 0.5;
      final etaMin = (frac * totalDurationMinutes).round().clamp(5, totalDurationMinutes);
      // First 25% of route defaults to Boarding point; remaining mid stops support Boarding + Drop.
      final isPickupZone = frac <= 0.25;
      result.add(RouteStop(
        id: 'ST${(i + 1).toString().padLeft(2, '0')}',
        name: item.place.name,
        nameGuj: item.place.nameGuj ?? item.place.name,
        latitude: item.place.latitude,
        longitude: item.place.longitude,
        orderIndex: i + 1,
        isBoardingPoint: true,
        isDropPoint: !isPickupZone,
        distanceFromOriginKm: double.parse(distKm.toStringAsFixed(1)),
        estimatedMinutesFromOrigin: etaMin,
      ));
    }

    result.add(RouteStop(
      id: 'ST${(result.length).toString().padLeft(2, '0')}',
      name: destination.name,
      nameGuj: destination.nameGuj ?? destination.name,
      latitude: destination.latitude,
      longitude: destination.longitude,
      orderIndex: result.length,
      isBoardingPoint: false,
      isDropPoint: true,
      distanceFromOriginKm: double.parse(totalDistanceKm.toStringAsFixed(1)),
      estimatedMinutesFromOrigin: totalDurationMinutes,
    ));

    return result;
  }

  /// Recomputes `orderIndex`, cumulative distance, and minutes when user edits/reorders stops.
  static List<RouteStop> recalculateStopTimings(
    List<RouteStop> stops, {
    required List<LatLng> polyline,
    required double totalDistanceKm,
    required int totalDurationMinutes,
  }) {
    if (stops.isEmpty) return const [];
    final cumKm = cumulativeKmAlong(polyline);
    final polyLen = cumKm.isNotEmpty ? cumKm.last : totalDistanceKm;
    final effectiveTotalKm = totalDistanceKm > 0
        ? totalDistanceKm
        : _sumDirectKm(stops);
    final scale = polyLen > 0 ? effectiveTotalKm / polyLen : 1.0;

    return List<RouteStop>.generate(stops.length, (i) {
      final s = stops[i];
      double distKm;
      if (i == 0) {
        distKm = 0.0;
      } else if (i == stops.length - 1) {
        distKm = effectiveTotalKm;
      } else if (polyline.length >= 2) {
        final proj = projectOntoPolyline(polyline, cumKm, s.latitude, s.longitude);
        distKm = (proj.alongKm * scale).clamp(0.0, effectiveTotalKm);
      } else {
        distKm = effectiveTotalKm * (i / (stops.length - 1));
      }
      final frac = effectiveTotalKm > 0
          ? (distKm / effectiveTotalKm).clamp(0.0, 1.0)
          : i / math.max(1, stops.length - 1);
      final mins = i == 0
          ? 0
          : i == stops.length - 1
              ? totalDurationMinutes
              : (frac * totalDurationMinutes).round();
      return s.copyWith(
        orderIndex: i,
        id: 'ST${i.toString().padLeft(2, '0')}',
        distanceFromOriginKm: double.parse(distKm.toStringAsFixed(1)),
        estimatedMinutesFromOrigin: mins,
      );
    });
  }

  static double _sumDirectKm(List<RouteStop> stops) {
    var sum = 0.0;
    for (var i = 1; i < stops.length; i++) {
      sum += haversineKm(
        stops[i - 1].latitude,
        stops[i - 1].longitude,
        stops[i].latitude,
        stops[i].longitude,
      );
    }
    return sum * 1.22; // road winding factor fallback
  }

  /// Formats minutes nicely, e.g. `530 -> "8h 50m"`.
  static String formatDuration(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }
}
