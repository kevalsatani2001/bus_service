import 'package:meta/meta.dart';
import '../l10n/app_l10n.dart';
import 'utils.dart';

enum BusLayoutType {
  sleeper,
  seater;

  /// Parses a string into a [BusLayoutType], defaulting to [BusLayoutType.seater] if unmatched.
  static BusLayoutType fromString(String value) {
    return BusLayoutType.values.firstWhere(
      (e) => e.name == value.toLowerCase().trim(),
      orElse: () => BusLayoutType.seater,
    );
  }

  /// Serializes the layout type to its string representation.
  String toJson() => name;
}

@immutable
class Bus {
  final String id;
  final String busNumber;
  final String tenantId;
  final int totalSeats;
  final BusLayoutType layoutType;
  final String exteriorPhotoUrl;
  final String interiorPhotoUrl;
  final List<String> berthPhotoUrls;
  final DateTime? insuranceExpiresAt;
  final DateTime? pucExpiresAt;
  final DateTime? fitnessExpiresAt;
  final DateTime? permitExpiresAt;

  const Bus({
    required this.id,
    required this.busNumber,
    required this.tenantId,
    required this.totalSeats,
    required this.layoutType,
    this.exteriorPhotoUrl = '',
    this.interiorPhotoUrl = '',
    this.berthPhotoUrls = const [],
    this.insuranceExpiresAt,
    this.pucExpiresAt,
    this.fitnessExpiresAt,
    this.permitExpiresAt,
  });

  List<({String docType, DateTime expiry, bool isExpired})> expiringDocuments({
    int withinDays = 15,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final cutoff = ref.add(Duration(days: withinDays));
    final items = <({String docType, DateTime expiry, bool isExpired})>[];
    void check(String label, DateTime? dt) {
      if (dt == null) return;
      if (!dt.isAfter(cutoff)) {
        items.add((docType: label, expiry: dt, isExpired: dt.isBefore(ref)));
      }
    }

    check('Insurance', insuranceExpiresAt);
    check('PUC', pucExpiresAt);
    check('Fitness', fitnessExpiresAt);
    check('Permit', permitExpiresAt);
    return items;
  }

  static const int minSleeperSeats = 24;
  static const int maxSleeperSeats = 42;
  static const int minSeaterSeats = 16;
  static const int maxSeaterSeats = 60;
  static const List<int> sleeperSeatPresets = [30, 36, 38, 40, 42];
  static const List<int> seaterSeatPresets = [32, 36, 40, 45, 50];

  /// Validates coach seat count: sleeper buses always have an even count
  /// up to [maxSleeperSeats] (e.g. 36, 38, 40, 42) across Lower & Upper decks.
  static String? validateSeatCount(
    int? seats,
    BusLayoutType layout, {
    AppL10n l10n = AppL10n.english,
  }) {
    if (seats == null || seats <= 0) {
      return l10n.invalidSeatCount;
    }
    if (layout == BusLayoutType.sleeper) {
      if (seats.isOdd) {
        return l10n.sleeperSeatsMustBeEven;
      }
      if (seats < minSleeperSeats || seats > maxSleeperSeats) {
        return l10n.sleeperSeatRangeError(minSleeperSeats, maxSleeperSeats);
      }
    } else {
      if (seats < minSeaterSeats || seats > maxSeaterSeats) {
        return l10n.seaterSeatRangeError(minSeaterSeats, maxSeaterSeats);
      }
    }
    return null;
  }

  /// Returns a new [Bus] instance with optionally modified fields.
  Bus copyWith({
    String? id,
    String? busNumber,
    String? tenantId,
    int? totalSeats,
    BusLayoutType? layoutType,
    String? exteriorPhotoUrl,
    String? interiorPhotoUrl,
    List<String>? berthPhotoUrls,
    DateTime? insuranceExpiresAt,
    DateTime? pucExpiresAt,
    DateTime? fitnessExpiresAt,
    DateTime? permitExpiresAt,
    bool clearComplianceDates = false,
  }) {
    return Bus(
      id: id ?? this.id,
      busNumber: busNumber ?? this.busNumber,
      tenantId: tenantId ?? this.tenantId,
      totalSeats: totalSeats ?? this.totalSeats,
      layoutType: layoutType ?? this.layoutType,
      exteriorPhotoUrl: exteriorPhotoUrl ?? this.exteriorPhotoUrl,
      interiorPhotoUrl: interiorPhotoUrl ?? this.interiorPhotoUrl,
      berthPhotoUrls: berthPhotoUrls ?? this.berthPhotoUrls,
      insuranceExpiresAt: clearComplianceDates
          ? insuranceExpiresAt
          : (insuranceExpiresAt ?? this.insuranceExpiresAt),
      pucExpiresAt:
          clearComplianceDates ? pucExpiresAt : (pucExpiresAt ?? this.pucExpiresAt),
      fitnessExpiresAt: clearComplianceDates
          ? fitnessExpiresAt
          : (fitnessExpiresAt ?? this.fitnessExpiresAt),
      permitExpiresAt: clearComplianceDates
          ? permitExpiresAt
          : (permitExpiresAt ?? this.permitExpiresAt),
    );
  }

  /// Deserializes a [Bus] from a JSON map.
  factory Bus.fromJson(Map<String, dynamic> json) {
    return Bus(
      id: json['id'] as String? ?? '',
      busNumber: json['busNumber'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      totalSeats: json['totalSeats'] as int? ?? 0,
      layoutType: BusLayoutType.fromString(json['layoutType'] as String? ?? ''),
      exteriorPhotoUrl: json['exteriorPhotoUrl'] as String? ?? '',
      interiorPhotoUrl: json['interiorPhotoUrl'] as String? ?? '',
      berthPhotoUrls: (json['berthPhotoUrls'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      insuranceExpiresAt: parseDateTime(json['insuranceExpiresAt']),
      pucExpiresAt: parseDateTime(json['pucExpiresAt']),
      fitnessExpiresAt: parseDateTime(json['fitnessExpiresAt']),
      permitExpiresAt: parseDateTime(json['permitExpiresAt']),
    );
  }

  /// Serializes a [Bus] to a JSON map suitable for Firestore and Realtime Database.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'busNumber': busNumber,
      'tenantId': tenantId,
      'totalSeats': totalSeats,
      'layoutType': layoutType.toJson(),
      'exteriorPhotoUrl': exteriorPhotoUrl,
      'interiorPhotoUrl': interiorPhotoUrl,
      'berthPhotoUrls': berthPhotoUrls,
      if (insuranceExpiresAt != null)
        'insuranceExpiresAt': insuranceExpiresAt!.toIso8601String(),
      if (pucExpiresAt != null) 'pucExpiresAt': pucExpiresAt!.toIso8601String(),
      if (fitnessExpiresAt != null)
        'fitnessExpiresAt': fitnessExpiresAt!.toIso8601String(),
      if (permitExpiresAt != null)
        'permitExpiresAt': permitExpiresAt!.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Bus &&
        other.id == id &&
        other.busNumber == busNumber &&
        other.tenantId == tenantId &&
        other.totalSeats == totalSeats &&
        other.layoutType == layoutType;
  }

  @override
  int get hashCode {
    return Object.hash(id, busNumber, tenantId, totalSeats, layoutType);
  }

  @override
  String toString() {
    return 'Bus(id: $id, busNumber: $busNumber, tenantId: $tenantId, totalSeats: $totalSeats, layoutType: $layoutType)';
  }
}
