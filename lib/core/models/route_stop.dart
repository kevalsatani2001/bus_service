import 'package:meta/meta.dart';

enum StopStatus { upcoming, passed, current }

@immutable
class RouteStop {
  final String id;
  final String name;
  final String nameGuj;
  final double latitude;
  final double longitude;
  final int orderIndex;
  final bool isBoardingPoint;
  final bool isDropPoint;
  final double? distanceFromOriginKm;
  final int? estimatedMinutesFromOrigin;

  const RouteStop({
    required this.id,
    required this.name,
    required this.nameGuj,
    required this.latitude,
    required this.longitude,
    required this.orderIndex,
    this.isBoardingPoint = false,
    this.isDropPoint = false,
    this.distanceFromOriginKm,
    this.estimatedMinutesFromOrigin,
  });

  RouteStop copyWith({
    String? id,
    String? name,
    String? nameGuj,
    double? latitude,
    double? longitude,
    int? orderIndex,
    bool? isBoardingPoint,
    bool? isDropPoint,
    double? distanceFromOriginKm,
    int? estimatedMinutesFromOrigin,
  }) {
    return RouteStop(
      id: id ?? this.id,
      name: name ?? this.name,
      nameGuj: nameGuj ?? this.nameGuj,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      orderIndex: orderIndex ?? this.orderIndex,
      isBoardingPoint: isBoardingPoint ?? this.isBoardingPoint,
      isDropPoint: isDropPoint ?? this.isDropPoint,
      distanceFromOriginKm: distanceFromOriginKm ?? this.distanceFromOriginKm,
      estimatedMinutesFromOrigin:
          estimatedMinutesFromOrigin ?? this.estimatedMinutesFromOrigin,
    );
  }

  factory RouteStop.fromJson(Map<String, dynamic> json) {
    return RouteStop(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nameGuj: json['nameGuj'] as String? ?? '',
      latitude: (json['latitude'] as num? ?? 0).toDouble(),
      longitude: (json['longitude'] as num? ?? 0).toDouble(),
      orderIndex: json['orderIndex'] as int? ?? 0,
      isBoardingPoint: json['isBoardingPoint'] as bool? ?? false,
      isDropPoint: json['isDropPoint'] as bool? ?? false,
      distanceFromOriginKm:
          (json['distanceFromOriginKm'] as num?)?.toDouble(),
      estimatedMinutesFromOrigin:
          (json['estimatedMinutesFromOrigin'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'nameGuj': nameGuj,
        'latitude': latitude,
        'longitude': longitude,
        'orderIndex': orderIndex,
        'isBoardingPoint': isBoardingPoint,
        'isDropPoint': isDropPoint,
        if (distanceFromOriginKm != null)
          'distanceFromOriginKm': distanceFromOriginKm,
        if (estimatedMinutesFromOrigin != null)
          'estimatedMinutesFromOrigin': estimatedMinutesFromOrigin,
      };
}

@immutable
class BusRoute {
  final String id;
  final String tenantId;
  final String name;
  final String origin;
  final String destination;
  final List<RouteStop> stops;
  final double? totalDistanceKm;
  final int? estimatedDurationMinutes;
  final List<Map<String, double>> polylinePoints;

  const BusRoute({
    required this.id,
    required this.tenantId,
    required this.name,
    required this.origin,
    required this.destination,
    required this.stops,
    this.totalDistanceKm,
    this.estimatedDurationMinutes,
    this.polylinePoints = const [],
  });

  factory BusRoute.fromJson(Map<String, dynamic> json) {
    final stopsList = (json['stops'] as List<dynamic>? ?? [])
        .map((s) => RouteStop.fromJson(Map<String, dynamic>.from(s as Map)))
        .toList()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final rawPoly = json['polylinePoints'] as List<dynamic>? ?? const [];
    final poly = rawPoly
        .whereType<Map>()
        .map((p) => <String, double>{
              'lat': (p['lat'] as num? ?? 0).toDouble(),
              'lng': (p['lng'] as num? ?? 0).toDouble(),
            })
        .toList();

    return BusRoute(
      id: json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      origin: json['origin'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      stops: stopsList,
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.toDouble(),
      estimatedDurationMinutes:
          (json['estimatedDurationMinutes'] as num?)?.toInt(),
      polylinePoints: poly,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tenantId': tenantId,
        'name': name,
        'origin': origin,
        'destination': destination,
        'stops': stops.map((s) => s.toJson()).toList(),
        if (totalDistanceKm != null) 'totalDistanceKm': totalDistanceKm,
        if (estimatedDurationMinutes != null)
          'estimatedDurationMinutes': estimatedDurationMinutes,
        if (polylinePoints.isNotEmpty) 'polylinePoints': polylinePoints,
      };

  List<String> get boardingPoints =>
      stops.where((s) => s.isBoardingPoint).map((s) => s.nameGuj).toList();

  List<String> get dropPoints =>
      stops.where((s) => s.isDropPoint).map((s) => s.nameGuj).toList();

  RouteStop? stopByName(String name) {
    try {
      return stops.firstWhere(
        (s) => s.nameGuj == name || s.name == name,
      );
    } catch (_) {
      return null;
    }
  }
}
