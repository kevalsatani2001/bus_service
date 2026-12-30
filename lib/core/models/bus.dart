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

/// Full-bus charter / tour booking attached to a [Bus] document.
/// Stored inside `Bus.charterBookings` so date locks cost 0 extra Firestore reads.
@immutable
class BusCharterBooking {
  final String id;
  final String busId;
  final String tenantId;
  final DateTime startDate;
  final DateTime endDate;
  final String customerName;
  final String customerPhone;
  final String origin;
  final List<String> viaStops;
  final String destination;
  final String selectedRoadSummary;
  final double distanceKm;
  final int durationMinutes;
  final String departureTime;
  final bool isRoundTrip;
  final String notes;
  final double totalAmount;
  final double advancePaid;
  final double commissionPercent;
  final double commissionAmount;
  final String branchId;
  final String branchName;
  final String status; // 'confirmed' | 'cancelled'
  final bool confirmedWithAgency;
  final DateTime createdAt;

  const BusCharterBooking({
    required this.id,
    required this.busId,
    required this.tenantId,
    required this.startDate,
    required this.endDate,
    required this.customerName,
    required this.customerPhone,
    this.origin = '',
    this.viaStops = const [],
    required this.destination,
    this.selectedRoadSummary = '',
    this.distanceKm = 0.0,
    this.durationMinutes = 0,
    this.departureTime = '',
    this.isRoundTrip = false,
    this.notes = '',
    required this.totalAmount,
    this.advancePaid = 0.0,
    this.commissionPercent = 0.0,
    this.commissionAmount = 0.0,
    this.branchId = '',
    this.branchName = '',
    this.status = 'confirmed',
    this.confirmedWithAgency = false,
    required this.createdAt,
  });

  bool get isActive => status != 'cancelled';

  String get routeDisplayLabel {
    final o = origin.trim();
    final d = destination.trim();
    if (o.isNotEmpty && d.isNotEmpty) {
      final cleanVias =
          viaStops.map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
      final forward = cleanVias.isEmpty
          ? '$o → $d'
          : '$o → ${cleanVias.join(' → ')} → $d';
      return isRoundTrip ? '$forward → $o' : forward;
    }
    return d.isNotEmpty ? d : o;
  }

  double get balanceDue {
    final rem = totalAmount - advancePaid;
    return rem > 0 ? rem : 0.0;
  }

  double get agencyPayable {
    final rem = totalAmount - commissionAmount;
    return rem > 0 ? rem : 0.0;
  }

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  /// True when this active charter covers calendar [date] (inclusive).
  bool coversDate(DateTime date) {
    if (!isActive) return false;
    final d = dateOnly(date);
    final s = dateOnly(startDate);
    final e = dateOnly(endDate);
    return !d.isBefore(s) && !d.isAfter(e);
  }

  /// True when this active charter overlaps [rangeStart]..[rangeEnd] (inclusive).
  bool overlapsRange(DateTime rangeStart, DateTime rangeEnd) {
    if (!isActive) return false;
    final s = dateOnly(startDate);
    final e = dateOnly(endDate);
    final rs = dateOnly(rangeStart);
    final re = dateOnly(rangeEnd);
    return !e.isBefore(rs) && !s.isAfter(re);
  }

  BusCharterBooking copyWith({
    String? id,
    String? busId,
    String? tenantId,
    DateTime? startDate,
    DateTime? endDate,
    String? customerName,
    String? customerPhone,
    String? origin,
    List<String>? viaStops,
    String? destination,
    String? selectedRoadSummary,
    double? distanceKm,
    int? durationMinutes,
    String? departureTime,
    bool? isRoundTrip,
    String? notes,
    double? totalAmount,
    double? advancePaid,
    double? commissionPercent,
    double? commissionAmount,
    String? branchId,
    String? branchName,
    String? status,
    bool? confirmedWithAgency,
    DateTime? createdAt,
  }) {
    return BusCharterBooking(
      id: id ?? this.id,
      busId: busId ?? this.busId,
      tenantId: tenantId ?? this.tenantId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      origin: origin ?? this.origin,
      viaStops: viaStops ?? this.viaStops,
      destination: destination ?? this.destination,
      selectedRoadSummary: selectedRoadSummary ?? this.selectedRoadSummary,
      distanceKm: distanceKm ?? this.distanceKm,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      departureTime: departureTime ?? this.departureTime,
      isRoundTrip: isRoundTrip ?? this.isRoundTrip,
      notes: notes ?? this.notes,
      totalAmount: totalAmount ?? this.totalAmount,
      advancePaid: advancePaid ?? this.advancePaid,
      commissionPercent: commissionPercent ?? this.commissionPercent,
      commissionAmount: commissionAmount ?? this.commissionAmount,
      branchId: branchId ?? this.branchId,
      branchName: branchName ?? this.branchName,
      status: status ?? this.status,
      confirmedWithAgency: confirmedWithAgency ?? this.confirmedWithAgency,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory BusCharterBooking.fromJson(Map<String, dynamic> json) {
    final parsedStart = parseDateTime(json['startDate']) ?? DateTime.now();
    final parsedEnd = parseDateTime(json['endDate']) ?? parsedStart;
    return BusCharterBooking(
      id: json['id'] as String? ?? '',
      busId: json['busId'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      startDate: dateOnly(parsedStart),
      endDate: dateOnly(parsedEnd.isBefore(parsedStart) ? parsedStart : parsedEnd),
      customerName: json['customerName'] as String? ?? '',
      customerPhone: json['customerPhone'] as String? ?? '',
      origin: json['origin'] as String? ?? '',
      viaStops: (json['viaStops'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      destination: json['destination'] as String? ?? '',
      selectedRoadSummary: json['selectedRoadSummary'] as String? ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      departureTime: json['departureTime'] as String? ?? '',
      isRoundTrip: json['isRoundTrip'] as bool? ?? false,
      notes: json['notes'] as String? ?? '',
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      advancePaid: (json['advancePaid'] as num?)?.toDouble() ?? 0.0,
      commissionPercent: (json['commissionPercent'] as num?)?.toDouble() ?? 0.0,
      commissionAmount: (json['commissionAmount'] as num?)?.toDouble() ?? 0.0,
      branchId: json['branchId'] as String? ?? '',
      branchName: json['branchName'] as String? ?? '',
      status: json['status'] as String? ?? 'confirmed',
      confirmedWithAgency: json['confirmedWithAgency'] as bool? ?? false,
      createdAt: parseDateTime(json['createdAt']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'busId': busId,
      'tenantId': tenantId,
      'startDate': dateOnly(startDate).toIso8601String(),
      'endDate': dateOnly(endDate).toIso8601String(),
      'customerName': customerName,
      'customerPhone': customerPhone,
      if (origin.isNotEmpty) 'origin': origin,
      if (viaStops.isNotEmpty) 'viaStops': viaStops,
      'destination': destination,
      if (selectedRoadSummary.isNotEmpty)
        'selectedRoadSummary': selectedRoadSummary,
      if (distanceKm > 0) 'distanceKm': distanceKm,
      if (durationMinutes > 0) 'durationMinutes': durationMinutes,
      if (departureTime.isNotEmpty) 'departureTime': departureTime,
      if (isRoundTrip) 'isRoundTrip': true,
      if (notes.isNotEmpty) 'notes': notes,
      'totalAmount': totalAmount,
      'advancePaid': advancePaid,
      'commissionPercent': commissionPercent,
      'commissionAmount': commissionAmount,
      if (branchId.isNotEmpty) 'branchId': branchId,
      if (branchName.isNotEmpty) 'branchName': branchName,
      'status': status,
      'confirmedWithAgency': confirmedWithAgency,
      'createdAt': createdAt.toIso8601String(),
    };
  }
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
  final List<BusCharterBooking> charterBookings;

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
    this.charterBookings = const [],
  });

  List<BusCharterBooking> get activeCharters =>
      charterBookings.where((c) => c.isActive).toList();

  /// Returns the active full-bus charter covering [date] (if any).
  BusCharterBooking? activeCharterForDate(DateTime date) {
    for (final c in charterBookings) {
      if (c.coversDate(date)) return c;
    }
    return null;
  }

  /// Returns the first active full-bus charter overlapping [start]..[end] (if any).
  BusCharterBooking? charterOverlappingRange(DateTime start, DateTime end) {
    for (final c in charterBookings) {
      if (c.overlapsRange(start, end)) return c;
    }
    return null;
  }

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
    List<BusCharterBooking>? charterBookings,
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
      charterBookings: charterBookings ?? this.charterBookings,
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
      charterBookings: (json['charterBookings'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => BusCharterBooking.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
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
      if (charterBookings.isNotEmpty)
        'charterBookings': charterBookings.map((e) => e.toJson()).toList(),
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
