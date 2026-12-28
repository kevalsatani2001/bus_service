import 'package:meta/meta.dart';
import 'utils.dart';

enum SosEmergencyType {
  breakdown,
  accident,
  medical,
  traffic;

  static SosEmergencyType fromString(String? raw) {
    final normalized = (raw ?? '').toLowerCase().trim();
    return SosEmergencyType.values.firstWhere(
      (e) => e.name == normalized,
      orElse: () => SosEmergencyType.breakdown,
    );
  }
}

enum SosAlertStatus {
  active,
  acknowledged,
  resolved;

  static SosAlertStatus fromString(String? raw) {
    final normalized = (raw ?? '').toLowerCase().trim();
    return SosAlertStatus.values.firstWhere(
      (e) => e.name == normalized,
      orElse: () => SosAlertStatus.active,
    );
  }
}

@immutable
class SosAlert {
  final String id;
  final String tripId;
  final String tenantId;
  final String busNumber;
  final String routeName;
  final String driverName;
  final String driverPhone;
  final SosEmergencyType type;
  final SosAlertStatus status;
  final String note;
  final double? latitude;
  final double? longitude;
  final int delayMinutes;
  final DateTime createdAt;
  final String? acknowledgedBy;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;

  const SosAlert({
    required this.id,
    required this.tripId,
    required this.tenantId,
    required this.busNumber,
    this.routeName = '',
    this.driverName = '',
    this.driverPhone = '',
    required this.type,
    this.status = SosAlertStatus.active,
    this.note = '',
    this.latitude,
    this.longitude,
    this.delayMinutes = 0,
    required this.createdAt,
    this.acknowledgedBy,
    this.acknowledgedAt,
    this.resolvedAt,
  });

  bool get isLiveAlert => status != SosAlertStatus.resolved;
  bool get isUnacknowledged => status == SosAlertStatus.active;

  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      (latitude != 0 || longitude != 0);

  String? get googleMapsUrl =>
      hasCoordinates ? 'https://maps.google.com/?q=$latitude,$longitude' : null;

  SosAlert copyWith({
    String? id,
    String? tripId,
    String? tenantId,
    String? busNumber,
    String? routeName,
    String? driverName,
    String? driverPhone,
    SosEmergencyType? type,
    SosAlertStatus? status,
    String? note,
    double? latitude,
    double? longitude,
    int? delayMinutes,
    DateTime? createdAt,
    String? acknowledgedBy,
    DateTime? acknowledgedAt,
    DateTime? resolvedAt,
  }) {
    return SosAlert(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      tenantId: tenantId ?? this.tenantId,
      busNumber: busNumber ?? this.busNumber,
      routeName: routeName ?? this.routeName,
      driverName: driverName ?? this.driverName,
      driverPhone: driverPhone ?? this.driverPhone,
      type: type ?? this.type,
      status: status ?? this.status,
      note: note ?? this.note,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      delayMinutes: delayMinutes ?? this.delayMinutes,
      createdAt: createdAt ?? this.createdAt,
      acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }

  /// Private agency/owner RTDB + Firestore payload.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'tripId': tripId,
      'tenantId': tenantId,
      'busNumber': busNumber,
      'routeName': routeName,
      'driverName': driverName,
      'driverPhone': driverPhone,
      'type': type.name,
      'status': status.name,
      'note': note.length > 300 ? note.substring(0, 300) : note,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      'delayMinutes': delayMinutes.clamp(0, 1440),
      'createdAt': createdAt.toIso8601String(),
      if (acknowledgedBy != null) 'acknowledgedBy': acknowledgedBy,
      if (acknowledgedAt != null) 'acknowledgedAt': acknowledgedAt!.toIso8601String(),
      if (resolvedAt != null) 'resolvedAt': resolvedAt!.toIso8601String(),
    };
  }

  /// Public passenger-safe RTDB sub-node (`trips/{tripId}/emergency`).
  /// Intentionally excludes crew phone numbers and internal staff details.
  Map<String, dynamic> toPublicTripEmergencyJson({
    bool active = true,
    required String calmPublicMessage,
  }) {
    final trimmed = calmPublicMessage.trim();
    return {
      'active': active,
      'type': type.name,
      'delayMinutes': delayMinutes.clamp(0, 1440),
      'message': trimmed.length > 200 ? trimmed.substring(0, 200) : trimmed,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  factory SosAlert.fromJson(Map<String, dynamic> json) {
    return SosAlert(
      id: json['id'] as String? ?? '${json['tenantId']}_${json['tripId']}',
      tripId: json['tripId'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      busNumber: json['busNumber'] as String? ?? '',
      routeName: json['routeName'] as String? ?? '',
      driverName: json['driverName'] as String? ?? '',
      driverPhone: json['driverPhone'] as String? ?? '',
      type: SosEmergencyType.fromString(json['type'] as String?),
      status: SosAlertStatus.fromString(json['status'] as String?),
      note: json['note'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      delayMinutes: (json['delayMinutes'] as num?)?.toInt() ?? 0,
      createdAt: parseDateTime(json['createdAt']) ?? DateTime.now(),
      acknowledgedBy: json['acknowledgedBy'] as String?,
      acknowledgedAt: parseDateTime(json['acknowledgedAt']),
      resolvedAt: parseDateTime(json['resolvedAt']),
    );
  }
}
