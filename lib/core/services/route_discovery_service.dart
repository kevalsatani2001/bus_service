import 'dart:convert';
import 'dart:math' as math;
import 'package:bus_service/core/models/route_stop.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Compact place entry from local Western India / Gujarat towns & villages index.
class IndexedPlace {
  final String name;
  final double latitude;
  final double longitude;
  final int population;
  final String district;
  final List<String> aliases;

  const IndexedPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.population = 0,
    this.district = '',
    this.aliases = const [],
  });
}

/// A geographic place candidate returned by search or map tap.
class RoutePlace {
  final String name;
  final String subtitle;
  final double latitude;
  final double longitude;
  final String? nameGuj;
  final int population;

  const RoutePlace({
    required this.name,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    this.nameGuj,
    this.population = 0,
  });
}

/// Auto-discovered highway route corridor between origin and destination.
class DiscoveredRoute {
  final List<LatLng> polylinePoints;
  final double totalDistanceKm;
  final int estimatedDurationMinutes;

  /// All towns & villages along the highway (`gamda`).
  final List<RouteStop> stops;

  /// Condensed highway cities/hubs + explicit via stops for express schedules.
  final List<RouteStop> majorStops;

  /// Human-readable corridor highlight, e.g. `"via Limbdi, Dhasa, Chavand"`.
  final String corridorSummary;

  const DiscoveredRoute({
    required this.polylinePoints,
    required this.totalDistanceKm,
    required this.estimatedDurationMinutes,
    required this.stops,
    this.majorStops = const [],
    this.corridorSummary = '',
  });
}

/// Free OpenStreetMap + OSRM + GeoNames Western India corridor auto-discovery.
class RouteDiscoveryService {
  RouteDiscoveryService({
    http.Client? client,
    List<IndexedPlace>? customPlacesIndex,
  })  : _client = client ?? http.Client(),
        _customPlacesIndex = customPlacesIndex;

  final http.Client _client;
  final List<IndexedPlace>? _customPlacesIndex;

  static List<IndexedPlace>? _cachedAssetPlaces;
  static Map<int, List<IndexedPlace>>? _cachedAssetGrid;
  static bool _assetAttempted = false;

  static int _gridCellKey(int cellLat, int cellLon) =>
      cellLat * 10000 + cellLon;

  static Map<int, List<IndexedPlace>> _buildSpatialGrid(
      List<IndexedPlace> places) {
    final grid = <int, List<IndexedPlace>>{};
    for (final item in places) {
      final bLat = (item.latitude / 0.15).floor() + 2000;
      final bLon = (item.longitude / 0.15).floor() + 2000;
      final key = _gridCellKey(bLat, bLon);
      (grid[key] ??= <IndexedPlace>[]).add(item);
    }
    return grid;
  }

  // Important: Browser fetch forbids User-Agent / custom headers that break CORS preflight on Nominatim/OSRM.
  static Map<String, String>? get _requestHeaders => kIsWeb
      ? null
      : const {
          'User-Agent': 'BusServiceApp/1.0 (https://yatra-pulse.web.app)',
          'Accept': 'application/json',
        };

  /// Normalizes English transliterations of Gujarati place names for forgiving search
  /// (e.g. "Vallabhipur"/"valabipur", "Vichhiya"/"Vinchhiya", "Dhanduka"/"Dhandhuka").
  static String phoneticKey(String input) {
    final lower = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (lower.isEmpty) return '';
    final buf = StringBuffer();
    var prev = '';
    for (var i = 0; i < lower.length; i++) {
      var ch = lower[i];
      if (ch == 'w') ch = 'v';
      if (ch == 'h' &&
          (prev == 'd' ||
              prev == 't' ||
              prev == 'b' ||
              prev == 'k' ||
              prev == 'g' ||
              prev == 'p' ||
              prev == 'c')) {
        continue;
      }
      if (ch == prev) continue;
      buf.write(ch);
      prev = ch;
    }
    return buf
        .toString()
        .replaceAll('ee', 'i')
        .replaceAll('oo', 'u')
        .replaceAll('sh', 's');
  }

  /// Simple bounded Damerau-Levenshtein / edit distance helper for short place names.
  static int editDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (var j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  /// Loads `assets/data/gujarat_places.tsv` once into memory (~9.8k villages & towns).
  Future<List<IndexedPlace>> _getPlacesIndex() async {
    if (_customPlacesIndex != null) return _customPlacesIndex;
    if (_cachedAssetPlaces != null) return _cachedAssetPlaces!;
    if (_assetAttempted) return const [];
    _assetAttempted = true;
    try {
      final raw = await rootBundle.loadString('assets/data/gujarat_places.tsv');
      final parsed = <IndexedPlace>[];
      for (final line in raw.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final parts = trimmed.split('\t');
        if (parts.length < 3) continue;
        final lat = double.tryParse(parts[1]);
        final lon = double.tryParse(parts[2]);
        if (lat == null || lon == null) continue;
        final pop = parts.length > 3 ? (int.tryParse(parts[3]) ?? 0) : 0;
        final dist = parts.length > 4 ? parts[4].trim() : '';
        final aliases = parts.length > 5 && parts[5].trim().isNotEmpty
            ? parts[5].split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
            : const <String>[];
        parsed.add(IndexedPlace(
          name: parts[0],
          latitude: lat,
          longitude: lon,
          population: pop,
          district: dist,
          aliases: aliases,
        ));
      }
      _cachedAssetPlaces = parsed;
      _cachedAssetGrid = _buildSpatialGrid(parsed);
      return parsed;
    } catch (_) {
      return const [];
    }
  }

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

  /// Projects a point onto [polyline] returning `(offRouteKm, alongKm, snappedLat, snappedLng)`.
  static ({double offRouteKm, double alongKm, double snappedLat, double snappedLng})
      projectOntoPolyline(
    List<LatLng> polyline,
    List<double> cumKm,
    double lat,
    double lng, {
    double? maxSearchDeg,
  }) {
    if (polyline.isEmpty) {
      return (offRouteKm: 0, alongKm: 0, snappedLat: lat, snappedLng: lng);
    }
    if (polyline.length == 1) {
      return (
        offRouteKm: haversineKm(
            lat, lng, polyline.first.latitude, polyline.first.longitude),
        alongKm: 0,
        snappedLat: polyline.first.latitude,
        snappedLng: polyline.first.longitude,
      );
    }
    var bestOff = double.infinity;
    var bestAlong = 0.0;
    var bestSnapLat = lat;
    var bestSnapLng = lng;
    for (var i = 0; i < polyline.length - 1; i++) {
      final a = polyline[i];
      final b = polyline[i + 1];
      if (maxSearchDeg != null) {
        final minLat = (a.latitude < b.latitude ? a.latitude : b.latitude) -
            maxSearchDeg;
        if (lat < minLat) continue;
        final maxLat = (a.latitude > b.latitude ? a.latitude : b.latitude) +
            maxSearchDeg;
        if (lat > maxLat) continue;
        final minLon = (a.longitude < b.longitude ? a.longitude : b.longitude) -
            maxSearchDeg;
        if (lng < minLon) continue;
        final maxLon = (a.longitude > b.longitude ? a.longitude : b.longitude) +
            maxSearchDeg;
        if (lng > maxLon) continue;
      }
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
        bestSnapLat = a.latitude + t * (b.latitude - a.latitude);
        bestSnapLng = a.longitude + t * (b.longitude - a.longitude);
      }
    }
    return (
      offRouteKm: bestOff,
      alongKm: bestAlong,
      snappedLat: bestSnapLat,
      snappedLng: bestSnapLng,
    );
  }

  /// Downsamples dense OSRM full geometries to <= [maxPts] keeping endpoints intact.
  static List<LatLng> downsamplePolyline(List<LatLng> pts, {int maxPts = 220}) {
    if (pts.length <= maxPts) return pts;
    final step = (pts.length - 1) / (maxPts - 1);
    return List<LatLng>.generate(
      maxPts,
      (i) => pts[(i * step).round().clamp(0, pts.length - 1)],
    );
  }

  /// Scores and returns ranked local places matching exact, district, alias, phonetic, or typo queries.
  static String canonicalDistrict(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'\b(dist|district|taluka|taluko|jilla|jilo)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    const map = <String, String>{
      'ahmedabad': 'ahmadabad',
      'amdavad': 'ahmadabad',
      'amd': 'ahmadabad',
      'kachchh': 'kutch',
      'kuchchh': 'kutch',
      'bhuj': 'kutch',
      'mahesana': 'mehsana',
      'mehsana': 'mehsana',
      'baroda': 'vadodara',
      'broach': 'bharuch',
      'panch mahals': 'panchmahal',
      'panchmahals': 'panchmahal',
      'panch mahals district': 'panchmahal',
      'godhra': 'panchmahal',
      'banas kantha': 'banaskantha',
      'banaskantha': 'banaskantha',
      'palanpur': 'banaskantha',
      'sabar kantha': 'sabarkantha',
      'sabarkantha': 'sabarkantha',
      'himatnagar': 'sabarkantha',
      'himmatnagar': 'sabarkantha',
      'chhota udepur': 'chhotaudepur',
      'chotaudepur': 'chhotaudepur',
      'gir somnath': 'girsomnath',
      'veraval': 'girsomnath',
      'devbhoomi dwarka': 'devbhumidwarka',
      'devbhumi dwarka': 'devbhumidwarka',
      'khambhalia': 'devbhumidwarka',
      'the dangs': 'dang',
      'dangs': 'dang',
      'ahwa': 'dang',
      'bhavnagar': 'bhavnagar',
      'jamnagar': 'jamnagar',
      'rajkot': 'rajkot',
      'junagadh': 'junagadh',
      'amreli': 'amreli',
      'surat': 'surat',
      'navsari': 'navsari',
      'valsad': 'valsad',
      'vapi': 'valsad',
      'tapi': 'tapi',
      'vyara': 'tapi',
      'narmada': 'narmada',
      'rajpipla': 'narmada',
      'anand': 'anand',
      'kheda': 'kheda',
      'nadiad': 'kheda',
      'morbi': 'morbi',
      'botad': 'botad',
      'porbandar': 'porbandar',
      'surendranagar': 'surendranagar',
      'patan': 'patan',
      'aravalli': 'aravalli',
      'modasa': 'aravalli',
      'mahisagar': 'mahisagar',
      'lunawada': 'mahisagar',
      'gandhinagar': 'gandhinagar',
      'dahod': 'dahod',
    };
    return map[cleaned] ?? cleaned;
  }

  static bool _districtMatchesToken(String placeDistrict, String token) {
    final dRaw = placeDistrict.trim().toLowerCase();
    final tRaw = token.trim().toLowerCase();
    if (dRaw.isEmpty || tRaw.length < 2) return false;
    final dCan = canonicalDistrict(dRaw);
    final tCan = canonicalDistrict(tRaw);
    if (dRaw == tRaw || dCan == tCan) return true;
    if (dRaw.startsWith(tRaw) || dCan.startsWith(tCan)) return true;
    final dt = phoneticKey(dCan);
    final tt = phoneticKey(tCan);
    if (tt.length >= 3 && (dt == tt || dt.startsWith(tt))) return true;
    return false;
  }

  static bool _nameOrAliasMatchesToken(IndexedPlace p, String token) {
    final n = p.name.toLowerCase();
    if (n.contains(token)) return true;
    if (p.aliases.any((a) => a.toLowerCase().contains(token))) return true;
    final tk = phoneticKey(token);
    if (tk.length >= 3) {
      final np = phoneticKey(n);
      if (np.contains(tk)) return true;
      if (p.aliases.any((a) => phoneticKey(a).contains(tk))) return true;
      if ((np.length - tk.length).abs() <= 1 &&
          tk.length >= 4 &&
          editDistance(np, tk) <= 1) {
        return true;
      }
    }
    return false;
  }

  /// Scores and returns ranked local places matching exact, district, alias, phonetic, or typo queries.
  static List<RoutePlace> rankLocalPlaces(
    String query,
    List<IndexedPlace> index, {
    int limit = 10,
  }) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.length < 2 || index.isEmpty) return const [];

    final tokens = trimmed
        .split(RegExp(r'[\s,()\-]+'))
        .map((t) => t.trim())
        .where((t) => t.length >= 2 && t != 'dist' && t != 'district' && t != 'gujarat')
        .toList();
    if (tokens.isEmpty) return const [];
    final qPhonetic = phoneticKey(trimmed);
    final qDistrictCanon = canonicalDistrict(trimmed);

    final scored = <({IndexedPlace place, double score})>[];

    for (final p in index) {
      final n = p.name.toLowerCase();
      final d = p.district.toLowerCase();
      final dCanon = canonicalDistrict(d);
      final popBoost = math.log(p.population + 1) * 14.0;
      double base = 0;

      if (n == trimmed || p.aliases.any((a) => a.toLowerCase() == trimmed)) {
        base = 1000;
      } else if (n.startsWith(trimmed) ||
          p.aliases.any((a) => a.toLowerCase().startsWith(trimmed))) {
        base = 760;
      } else if (tokens.length > 1) {
        var matchedAll = true;
        var matchedName = false;
        var matchedDist = false;
        for (final tok in tokens) {
          final isNameHit = _nameOrAliasMatchesToken(p, tok);
          final isDistHit = _districtMatchesToken(d, tok);
          if (!isNameHit && !isDistHit) {
            matchedAll = false;
            break;
          }
          if (isNameHit) matchedName = true;
          if (isDistHit) matchedDist = true;
        }
        if (matchedAll) {
          if (matchedName && matchedDist) {
            base = 880;
          } else if (matchedName) {
            base = n.startsWith(tokens.first) ? 740 : 640;
          } else if (matchedDist) {
            base = 490;
          }
        }
      }

      // Single-token or fallback district & phonetic match
      if (base == 0) {
        if (d.isNotEmpty &&
            (d == trimmed ||
                dCanon == qDistrictCanon ||
                d.startsWith(trimmed) ||
                dCanon.startsWith(qDistrictCanon) ||
                _districtMatchesToken(d, trimmed))) {
          base = (d == trimmed || dCanon == qDistrictCanon) ? 510 : 450;
        } else if (n.contains(trimmed) ||
            p.aliases.any((a) => a.toLowerCase().contains(trimmed))) {
          base = 420;
        } else if (qPhonetic.length >= 3) {
          final np = phoneticKey(n);
          if (np == qPhonetic) {
            base = 660;
          } else if (np.startsWith(qPhonetic) ||
              p.aliases.any((a) => phoneticKey(a).startsWith(qPhonetic))) {
            base = 520;
          } else if (np.contains(qPhonetic)) {
            base = 340;
          } else if ((np.length - qPhonetic.length).abs() <= 2 &&
              qPhonetic.length >= 4 &&
              editDistance(np, qPhonetic) <= 2) {
            base = 240;
          }
        }
      }

      if (base > 0) {
        scored.add((place: p, score: base + popBoost));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    return scored.take(limit).map((s) {
      final p = s.place;
      final kind = p.population >= 15000 ? 'City/Town' : 'Village/Stop';
      final distText =
          p.district.isNotEmpty ? '${p.district} Dist.' : 'Gujarat/West India';
      return RoutePlace(
        name: p.name,
        subtitle: '$kind • $distText',
        latitude: p.latitude,
        longitude: p.longitude,
        population: p.population,
      );
    }).toList();
  }

  /// Cached in-memory local places index (populated once routes/places load).
  static List<IndexedPlace>? get cachedPlacesIndex => _cachedAssetPlaces;

  /// Returns true if a single stop/place matches [query] directly, in Gujarati,
  /// phonetically, or via its district in [placeIndex].
  static bool matchesPlaceQuery(
    String query, {
    required String name,
    String nameGuj = '',
    String district = '',
    List<IndexedPlace>? placeIndex,
  }) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    final nLower = name.toLowerCase();
    final gLower = nameGuj.toLowerCase();
    final dLower = district.toLowerCase();
    if (nLower.contains(trimmed) ||
        gLower.contains(trimmed) ||
        (dLower.isNotEmpty && _districtMatchesToken(dLower, trimmed))) {
      return true;
    }

    final qKey = phoneticKey(trimmed);
    if (qKey.length >= 3 && phoneticKey(nLower).contains(qKey)) {
      return true;
    }

    final tokens = trimmed
        .split(RegExp(r'[\s,()\-]+'))
        .where((t) => t.length >= 2)
        .toList();
    if (tokens.isNotEmpty) {
      final resolvedDistrict = dLower.isNotEmpty
          ? dLower
          : _lookupDistrictInIndex(nLower, placeIndex ?? _cachedAssetPlaces);
      final hay = '$nLower $gLower $resolvedDistrict';
      if (tokens.every((t) =>
          hay.contains(t) ||
          (resolvedDistrict.isNotEmpty &&
              _districtMatchesToken(resolvedDistrict, t)) ||
          (phoneticKey(t).length >= 3 &&
              phoneticKey(nLower).contains(phoneticKey(t))))) {
        return true;
      }
    }
    return false;
  }

  static String _lookupDistrictInIndex(
    String lowerName,
    List<IndexedPlace>? index,
  ) {
    if (index == null || index.isEmpty) return '';
    for (final p in index) {
      if (p.name.toLowerCase() == lowerName && p.district.isNotEmpty) {
        return p.district.toLowerCase();
      }
    }
    return '';
  }

  /// App-wide route/trip matcher supporting route metadata, intermediate stops,
  /// Gujarati stop names, phonetic spellings, and district names.
  static bool matchesRouteQuery(
    String query, {
    required String routeName,
    String routeId = '',
    String origin = '',
    String destination = '',
    Iterable<({String name, String nameGuj})> stops = const [],
    List<IndexedPlace>? placeIndex,
  }) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    final idx = placeIndex ?? _cachedAssetPlaces;
    if (routeName.toLowerCase().contains(trimmed) ||
        routeId.toLowerCase().contains(trimmed)) {
      return true;
    }
    if (matchesPlaceQuery(trimmed, name: origin, placeIndex: idx) ||
        matchesPlaceQuery(trimmed, name: destination, placeIndex: idx)) {
      return true;
    }
    for (final s in stops) {
      if (matchesPlaceQuery(
        trimmed,
        name: s.name,
        nameGuj: s.nameGuj,
        placeIndex: idx,
      )) {
        return true;
      }
    }
    return false;
  }

  /// Hybrid search: instant local phonetic/district ranking + parallel Photon OSM + Nominatim fallback.
  Future<List<RoutePlace>> searchPlaces(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    final index = await _getPlacesIndex();
    final localResults = rankLocalPlaces(trimmed, index, limit: 9);

    // Check if we already have an exact top-tier city match + rich local results (still fetch Photon
    // for multi-word, area, district, or highway chokdi queries).
    final hasExactCityHit = localResults.isNotEmpty &&
        localResults.first.name.toLowerCase() == trimmed.toLowerCase() &&
        localResults.first.population >= 25000 &&
        localResults.length >= 3;

    if (hasExactCityHit && !trimmed.contains(' ')) {
      return localResults;
    }

    final merged = List<RoutePlace>.from(localResults);

    // 2. Photon (fast OSM POI/locality search biased around Gujarat / Western India)
    try {
      final queryForPhoton = canonicalDistrict(trimmed) != trimmed.toLowerCase()
          ? '$trimmed, Gujarat'
          : trimmed;
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': queryForPhoton,
        'limit': '7',
        'lat': '22.2587',
        'lon': '71.1924',
      });
      final resp = await _client
          .get(uri, headers: _requestHeaders)
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final features = data['features'] as List<dynamic>? ?? const [];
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
          final lat = (coords[1] as num).toDouble();
          final lon = (coords[0] as num).toDouble();
          final dup = merged.any((r) =>
              r.name.toLowerCase() == name.toLowerCase() &&
              haversineKm(r.latitude, r.longitude, lat, lon) < 4.0);
          if (dup) continue;
          final parts = <String>[
            if ((props['county'] ?? '').toString().isNotEmpty &&
                props['county'].toString() != name)
              props['county'].toString(),
            if ((props['city'] ?? '').toString().isNotEmpty &&
                props['city'].toString() != name)
              props['city'].toString(),
            if ((props['state'] ?? '').toString().isNotEmpty)
              props['state'].toString(),
          ];
          merged.add(RoutePlace(
            name: name,
            subtitle: parts.isNotEmpty ? parts.join(', ') : 'OpenStreetMap',
            longitude: lon,
            latitude: lat,
          ));
        }
      }
    } catch (_) {}

    // 3. Fallback: Nominatim India search (handles District + Village combinations accurately)
    if (merged.length < 3) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
          'q': trimmed,
          'format': 'json',
          'limit': '6',
          'countrycodes': 'in',
        });
        final resp = await _client
            .get(uri, headers: _requestHeaders)
            .timeout(const Duration(seconds: 7));
        if (resp.statusCode == 200) {
          final list = jsonDecode(resp.body) as List<dynamic>;
          for (final item in list) {
            final m = item as Map<String, dynamic>;
            final display = (m['display_name'] ?? '').toString();
            final segments = display.split(',');
            final name = segments.isNotEmpty ? segments.first.trim() : trimmed;
            final lat = double.tryParse('${m['lat']}') ?? 0;
            final lon = double.tryParse('${m['lon']}') ?? 0;
            if (lat == 0 && lon == 0) continue;
            final dup = merged.any((r) =>
                r.name.toLowerCase() == name.toLowerCase() &&
                haversineKm(r.latitude, r.longitude, lat, lon) < 4.0);
            if (dup) continue;
            final sub = segments.length > 1
                ? segments.skip(1).take(3).map((s) => s.trim()).join(', ')
                : '';
            merged.add(RoutePlace(
              name: name,
              subtitle: sub,
              latitude: lat,
              longitude: lon,
            ));
          }
        }
      } catch (_) {}
    }

    return merged.take(10).toList();
  }

  /// Reverse-geocodes coordinates using nearest local town/village first, then BigDataCloud.
  Future<RoutePlace?> reversePlace(double lat, double lng) async {
    final index = await _getPlacesIndex();
    IndexedPlace? nearest;
    var bestKm = 3.0;
    for (final p in index) {
      if ((p.latitude - lat).abs() > 0.04 || (p.longitude - lng).abs() > 0.04) {
        continue;
      }
      final d = haversineKm(lat, lng, p.latitude, p.longitude);
      if (d < bestKm) {
        bestKm = d;
        nearest = p;
      }
    }
    if (nearest != null) {
      return RoutePlace(
        name: nearest.name,
        subtitle: nearest.district.isNotEmpty
            ? '${nearest.district} Dist.'
            : 'Gujarat / West India',
        latitude: lat,
        longitude: lng,
        population: nearest.population,
      );
    }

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
          .get(uri, headers: _requestHeaders)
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

  /// Fetches up to 3 highway route alternatives (when [viaStops] is empty) OR exact
  /// ordered via-corridor route, extracting EVERY intermediate village & major town.
  Future<List<DiscoveredRoute>> discoverRouteOptions({
    required RoutePlace origin,
    required RoutePlace destination,
    List<RoutePlace> viaStops = const [],
  }) async {
    final waypoints = [origin, ...viaStops, destination];
    final coordParam = waypoints
        .map((w) =>
            '${w.longitude.toStringAsFixed(5)},${w.latitude.toStringAsFixed(5)}')
        .join(';');

    final osrmUri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/$coordParam',
      {
        'overview': 'full',
        'geometries': 'geojson',
        'alternatives': viaStops.isEmpty ? '3' : 'false',
      },
    );

    final resp = await _client
        .get(osrmUri, headers: _requestHeaders)
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode != 200) {
      throw Exception('Routing service returned HTTP ${resp.statusCode}');
    }

    final payload = jsonDecode(resp.body) as Map<String, dynamic>;
    final routes = payload['routes'] as List<dynamic>? ?? const [];
    if (routes.isEmpty) {
      throw Exception('No drivable road route found between these places');
    }

    final index = await _getPlacesIndex();
    final options = <DiscoveredRoute>[];

    for (final rawRoute in routes.take(3)) {
      final routeMap = rawRoute as Map<String, dynamic>;
      final rawDistanceKm = ((routeMap['distance'] as num? ?? 0) / 1000.0);
      final rawOsrmMin = ((routeMap['duration'] as num? ?? 0) / 60.0);
      final coords =
          ((routeMap['geometry'] as Map<String, dynamic>)['coordinates']
              as List<dynamic>);

      final fullPolyline = coords.map((c) {
        final pair = c as List<dynamic>;
        return LatLng(
          (pair[1] as num).toDouble(),
          (pair[0] as num).toDouble(),
        );
      }).toList();

      final projPolyline = downsamplePolyline(fullPolyline, maxPts: 900);
      final displayPolyline = downsamplePolyline(fullPolyline, maxPts: 160);
      final projCumKm = cumulativeKmAlong(projPolyline);
      final polyTotalKm = projCumKm.isNotEmpty ? projCumKm.last : rawDistanceKm;
      final totalKm = rawDistanceKm > 0 ? rawDistanceKm : polyTotalKm;
      final totalBusMinutes = busDurationFromOsrm(totalKm, rawOsrmMin);

      final corridorScored = _extractCorridorPlacesScored(
        polyline: projPolyline,
        cumKm: projCumKm,
        index: index,
      );

      if (corridorScored.length < 4 && projPolyline.length > 2) {
        final sampleCount = (totalKm / 30.0).round().clamp(4, 14);
        final sampleIndices = <int>{};
        for (var k = 1; k < sampleCount; k++) {
          final idx = ((k / sampleCount) * (projPolyline.length - 1)).round();
          if (idx > 0 && idx < projPolyline.length - 1) {
            sampleIndices.add(idx);
          }
        }
        final reverseResults = await Future.wait(
          sampleIndices.map((idx) async {
            final pt = projPolyline[idx];
            final place = await reversePlace(pt.latitude, pt.longitude);
            return place == null
                ? null
                : (place: place, alongKm: projCumKm[idx], offRouteKm: 0.0);
          }),
        );
        for (final hit in reverseResults) {
          if (hit != null) {
            corridorScored.add(hit);
          }
        }
      }

      final explicitStops = <({RoutePlace place, double alongKm})>[];
      for (final via in viaStops) {
        final proj = projectOntoPolyline(
          projPolyline,
          projCumKm,
          via.latitude,
          via.longitude,
        );
        explicitStops.add((place: via, alongKm: proj.alongKm));
      }

      final adaptiveMinSpacingKm = totalKm < 60 ? 1.8 : 4.2;
      final corridorCandidates = [
        for (final c in corridorScored) (place: c.place, alongKm: c.alongKm),
      ];
      final corridorOffRoutes = [
        for (final c in corridorScored) c.offRouteKm,
      ];

      final allStops = buildOrderedStops(
        origin: origin,
        destination: destination,
        sampledIntermediate: corridorCandidates,
        intermediateOffRouteKm: corridorOffRoutes,
        explicitVia: explicitStops,
        totalDistanceKm: totalKm,
        polyTotalKm: polyTotalKm > 0 ? polyTotalKm : totalKm,
        totalDurationMinutes: totalBusMinutes,
        minSpacingKm: adaptiveMinSpacingKm,
      );

      final majorScored = corridorScored
          .where((c) => c.place.population >= 10000)
          .toList();
      final majorStops = buildOrderedStops(
        origin: origin,
        destination: destination,
        sampledIntermediate: [
          for (final c in majorScored) (place: c.place, alongKm: c.alongKm),
        ],
        intermediateOffRouteKm: [
          for (final c in majorScored) c.offRouteKm,
        ],
        explicitVia: explicitStops,
        totalDistanceKm: totalKm,
        polyTotalKm: polyTotalKm > 0 ? polyTotalKm : totalKm,
        totalDurationMinutes: totalBusMinutes,
        minSpacingKm: 18.0,
      );

      final corridorNames = _pickCorridorHighlights(
        majorStops: majorStops,
        allStops: allStops,
        explicitVias: viaStops,
      );

      options.add(DiscoveredRoute(
        polylinePoints: displayPolyline,
        totalDistanceKm: double.parse(totalKm.toStringAsFixed(1)),
        estimatedDurationMinutes: totalBusMinutes,
        stops: allStops,
        majorStops: majorStops,
        corridorSummary: corridorNames.isEmpty
            ? 'Direct highway'
            : 'via ${corridorNames.join(', ')}',
      ));
    }

    return options;
  }

  /// Backward-compatible single-best route helper returning the primary route.
  Future<DiscoveredRoute> discoverRoute({
    required RoutePlace origin,
    required RoutePlace destination,
    List<RoutePlace> viaStops = const [],
  }) async {
    final options = await discoverRouteOptions(
      origin: origin,
      destination: destination,
      viaStops: viaStops,
    );
    return options.first;
  }

  /// Extracts ALL cities, towns & villages strictly ON [polyline] sorted by travel order.
  static List<({RoutePlace place, double alongKm})> extractCorridorPlaces({
    required List<LatLng> polyline,
    required List<double> cumKm,
    required List<IndexedPlace> index,
    double? villageCorridorKm,
    double hubCorridorKm = 0.85,
    double majorCityCorridorKm = 1.35,
  }) {
    final scored = _extractCorridorPlacesScored(
      polyline: polyline,
      cumKm: cumKm,
      index: index,
      villageCorridorKm: villageCorridorKm,
      hubCorridorKm: hubCorridorKm,
      majorCityCorridorKm: majorCityCorridorKm,
    );
    return [for (final s in scored) (place: s.place, alongKm: s.alongKm)];
  }

  static final RegExp _noisePlacePattern = RegExp(
    r'\b(outpost|check\s*post|forest|reserve|quarry|mine|mines|estate|dam|reservoir|hill|peak|island|salt\s*pan|industrial\s*area|gidc|sez|sector\s*\d+)\b',
    caseSensitive: false,
  );

  static bool _isNoisePlace(IndexedPlace item) {
    if (item.population == 0 && _noisePlacePattern.hasMatch(item.name)) {
      return true;
    }
    return false;
  }

  static List<({RoutePlace place, double alongKm, double offRouteKm})>
      _extractCorridorPlacesScored({
    required List<LatLng> polyline,
    required List<double> cumKm,
    required List<IndexedPlace> index,
    double? villageCorridorKm,
    double hubCorridorKm = 0.85,
    double majorCityCorridorKm = 1.35,
  }) {
    if (polyline.isEmpty || index.isEmpty) return [];

    final polyTotalKm = cumKm.isNotEmpty ? cumKm.last : 0.0;
    final effectiveVillageKm =
        villageCorridorKm ?? (polyTotalKm > 0 && polyTotalKm < 60 ? 0.65 : 0.45);
    final maxCorridorKm = math.max(
      effectiveVillageKm,
      math.max(hubCorridorKm, majorCityCorridorKm),
    );
    final maxSearchDeg = (maxCorridorKm / 90.0) + 0.02;

    Iterable<IndexedPlace> candidates;
    if (index.length > 400) {
      final grid = identical(index, _cachedAssetPlaces) && _cachedAssetGrid != null
          ? _cachedAssetGrid!
          : _buildSpatialGrid(index);
      final cellSpan = ((maxCorridorKm / 14.0).ceil()).clamp(1, 5);
      final activeCells = <int>{};

      void markNeighbors(double lat, double lon) {
        final bLat = (lat / 0.15).floor() + 2000;
        final bLon = (lon / 0.15).floor() + 2000;
        for (var dLat = -cellSpan; dLat <= cellSpan; dLat++) {
          for (var dLon = -cellSpan; dLon <= cellSpan; dLon++) {
            activeCells.add(_gridCellKey(bLat + dLat, bLon + dLon));
          }
        }
      }

      markNeighbors(polyline.first.latitude, polyline.first.longitude);
      for (var i = 0; i < polyline.length - 1; i++) {
        final a = polyline[i];
        final b = polyline[i + 1];
        final steps = math.max(
          1,
          math.max(
            ((b.latitude - a.latitude).abs() / 0.10).ceil(),
            ((b.longitude - a.longitude).abs() / 0.10).ceil(),
          ),
        );
        for (var s = 1; s <= steps; s++) {
          final frac = s / steps;
          markNeighbors(
            a.latitude + (b.latitude - a.latitude) * frac,
            a.longitude + (b.longitude - a.longitude) * frac,
          );
        }
      }

      final narrowed = <IndexedPlace>[];
      for (final cellKey in activeCells) {
        final bucket = grid[cellKey];
        if (bucket != null) {
          narrowed.addAll(bucket);
        }
      }
      candidates = narrowed;
    } else {
      candidates = index;
    }

    var minLat = double.infinity, maxLat = -double.infinity;
    var minLon = double.infinity, maxLon = -double.infinity;
    for (final p in polyline) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }
    minLat -= maxSearchDeg;
    maxLat += maxSearchDeg;
    minLon -= maxSearchDeg;
    maxLon += maxSearchDeg;

    final matches =
        <({RoutePlace place, double alongKm, double offRouteKm})>[];
    for (final item in candidates) {
      if (_isNoisePlace(item)) continue;
      if (item.latitude < minLat ||
          item.latitude > maxLat ||
          item.longitude < minLon ||
          item.longitude > maxLon) {
        continue;
      }
      final proj = projectOntoPolyline(
        polyline,
        cumKm,
        item.latitude,
        item.longitude,
        maxSearchDeg: maxSearchDeg,
      );
      final threshold = item.population >= 50000
          ? majorCityCorridorKm
          : (item.population >= 15000 ? hubCorridorKm : effectiveVillageKm);
      if (proj.offRouteKm <= threshold) {
        // Snap stop pin onto the highway polyline so off-road village centroids
        // don't appear as side detours on the passenger map.
        final useSnapped = proj.offRouteKm > 0.10;
        matches.add((
          place: RoutePlace(
            name: item.name,
            subtitle: item.district.isNotEmpty
                ? '${item.district} Dist.'
                : 'Gujarat / West India',
            latitude: useSnapped ? proj.snappedLat : item.latitude,
            longitude: useSnapped ? proj.snappedLng : item.longitude,
            population: item.population,
          ),
          alongKm: proj.alongKm,
          offRouteKm: proj.offRouteKm,
        ));
      }
    }
    matches.sort((a, b) => a.alongKm.compareTo(b.alongKm));
    return matches;
  }

  static List<String> _pickCorridorHighlights({
    required List<RouteStop> majorStops,
    required List<RouteStop> allStops,
    required List<RoutePlace> explicitVias,
  }) {
    if (explicitVias.isNotEmpty) {
      return explicitVias.take(4).map((v) => v.name).toList();
    }
    final source = majorStops.length > 3 ? majorStops : allStops;
    if (source.length <= 2) return const [];
    final mid = source.sublist(1, source.length - 1);
    if (mid.length <= 4) return mid.map((s) => s.name).toList();
    return [
      mid[(mid.length * 0.25).floor()].name,
      mid[(mid.length * 0.55).floor()].name,
      mid[(mid.length * 0.85).floor()].name,
    ];
  }

  /// Combines origin, intermediate towns, explicit via stops, and destination
  /// using best-in-cluster selection (closest to road + population prominence)
  /// so side-road hamlets never replace genuine highway stops.
  static List<RouteStop> buildOrderedStops({
    required RoutePlace origin,
    required RoutePlace destination,
    required List<({RoutePlace place, double alongKm})> sampledIntermediate,
    List<double>? intermediateOffRouteKm,
    List<({RoutePlace place, double alongKm})> explicitVia = const [],
    required double totalDistanceKm,
    required double polyTotalKm,
    required int totalDurationMinutes,
    double minSpacingKm = 2.5,
  }) {
    String cleanKey(String name) => name.toLowerCase().trim();
    final minHaversineGapKm = math.min(minSpacingKm * 0.7, 2.4);

    final seenNames = <String>{
      cleanKey(origin.name),
      cleanKey(destination.name),
    };

    final anchors = <RoutePlace>[origin, destination];
    final keptExplicit = <({RoutePlace place, double alongKm})>[];
    for (final v in explicitVia) {
      final key = cleanKey(v.place.name);
      if (key.isEmpty) continue;
      seenNames.add(key);
      anchors.add(v.place);
      keptExplicit.add((place: v.place, alongKm: v.alongKm));
    }

    final scored =
        <({RoutePlace place, double alongKm, double score})>[];
    for (var i = 0; i < sampledIntermediate.length; i++) {
      final s = sampledIntermediate[i];
      final key = cleanKey(s.place.name);
      if (key.isEmpty || seenNames.contains(key)) continue;
      if (s.alongKm < 1.2 || (polyTotalKm - s.alongKm).abs() < 1.2) continue;

      final nearAnchor = anchors.any(
        (a) =>
            haversineKm(
              a.latitude,
              a.longitude,
              s.place.latitude,
              s.place.longitude,
            ) <
            minHaversineGapKm,
      );
      if (nearAnchor) continue;

      final nearExplicitAlong = keptExplicit.any(
        (v) => (v.alongKm - s.alongKm).abs() < minSpacingKm,
      );
      if (nearExplicitAlong) continue;

      final offKm = (intermediateOffRouteKm != null &&
              i < intermediateOffRouteKm.length)
          ? intermediateOffRouteKm[i]
          : 0.0;
      final pop = s.place.population;
      final popBoost =
          (pop >= 5000 ? 1000.0 : 0.0) + math.log(pop + 1) * 28.0;
      final score = popBoost - offKm * 480.0;
      scored.add((place: s.place, alongKm: s.alongKm, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    final chosenIntermediate = <({RoutePlace place, double alongKm})>[];
    for (final cand in scored) {
      final key = cleanKey(cand.place.name);
      if (seenNames.contains(key)) continue;
      final tooClose = chosenIntermediate.any(
        (picked) =>
            (picked.alongKm - cand.alongKm).abs() < minSpacingKm ||
            haversineKm(
                  picked.place.latitude,
                  picked.place.longitude,
                  cand.place.latitude,
                  cand.place.longitude,
                ) <
                minHaversineGapKm,
      );
      if (tooClose) continue;
      seenNames.add(key);
      chosenIntermediate.add((place: cand.place, alongKm: cand.alongKm));
    }

    final filtered = <({RoutePlace place, double alongKm})>[
      ...keptExplicit,
      ...chosenIntermediate,
    ]..sort((a, b) => a.alongKm.compareTo(b.alongKm));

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
      final distKm = (item.alongKm * scale)
          .clamp(1.0, math.max(1.0, totalDistanceKm - 1.0));
      final frac = totalDistanceKm > 0 ? distKm / totalDistanceKm : 0.5;
      final etaMin =
          (frac * totalDurationMinutes).round().clamp(5, totalDurationMinutes);
      final isPickupZone = frac <= 0.20;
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
    final effectiveTotalKm =
        totalDistanceKm > 0 ? totalDistanceKm : _sumDirectKm(stops);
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
    return sum * 1.22;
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
