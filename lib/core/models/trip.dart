import 'package:meta/meta.dart';
import 'utils.dart';

enum TripStatus {
  scheduled,
  live,
  completed;

  /// Parses a string into a [TripStatus], defaulting to [TripStatus.scheduled] if unmatched.
  static TripStatus fromString(String value) {
    return TripStatus.values.firstWhere(
      (e) => e.name == value.toLowerCase().trim(),
      orElse: () => TripStatus.scheduled,
    );
  }

  /// Serializes the status to its string representation.
  String toJson() => name;
}

/// High-level passenger-facing phase derived from [TripStatus] and [Trip.startDateTime].
enum TripTrackingPhase {
  futureScheduled,
  atParking,
  live,
  completed,
}

@immutable
class CurrentLocation {
  final double latitude;
  final double longitude;
  final DateTime lastUpdated;

  /// Getters for backward compatibility referencing latitude and longitude
  double get lat => latitude;
  double get lng => longitude;

  const CurrentLocation({
    required this.latitude,
    required this.longitude,
    required this.lastUpdated,
  });

  /// Returns a new [CurrentLocation] instance with optionally modified fields.
  CurrentLocation copyWith({
    double? latitude,
    double? longitude,
    DateTime? lastUpdated,
  }) {
    return CurrentLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  /// Deserializes a [CurrentLocation] from a JSON map.
  factory CurrentLocation.fromJson(Map<String, dynamic> json) {
    return CurrentLocation(
      latitude: (json['latitude'] as num? ?? json['lat'] as num? ?? 0.0).toDouble(),
      longitude: (json['longitude'] as num? ?? json['lng'] as num? ?? 0.0).toDouble(),
      lastUpdated: parseDateTime(json['lastUpdated']) ?? DateTime.now(),
    );
  }

  /// Serializes a [CurrentLocation] to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'lat': latitude, // backward compatibility
      'lng': longitude, // backward compatibility
      'lastUpdated': lastUpdated.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CurrentLocation &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode => Object.hash(latitude, longitude, lastUpdated);

  @override
  String toString() => 'CurrentLocation(latitude: $latitude, longitude: $longitude, lastUpdated: $lastUpdated)';
}

/// Lightweight road/trip expense embedded directly inside [Trip] doc (0 extra Firestore reads).
@immutable
class TripExpense {
  final String id;
  final String category; // 'diesel' | 'toll' | 'bhatta' | 'maintenance' | 'other'
  final double amount;
  final String note;
  final DateTime addedAt;
  final String addedBy;

  const TripExpense({
    required this.id,
    required this.category,
    required this.amount,
    this.note = '',
    required this.addedAt,
    this.addedBy = '',
  });

  factory TripExpense.fromJson(Map<String, dynamic> json) {
    return TripExpense(
      id: json['id'] as String? ?? '',
      category: json['category'] as String? ?? 'other',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      note: json['note'] as String? ?? '',
      addedAt: parseDateTime(json['addedAt']) ?? DateTime.now(),
      addedBy: json['addedBy'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'amount': amount,
        if (note.isNotEmpty) 'note': note,
        'addedAt': addedAt.toIso8601String(),
        if (addedBy.isNotEmpty) 'addedBy': addedBy,
      };
}

/// Luggage / cargo parcel embedded directly inside [Trip] doc (0 extra Firestore reads).
@immutable
class TripParcel {
  final String id;
  final String lrNumber;
  final String senderName;
  final String senderPhone;
  final String receiverName;
  final String receiverPhone;
  final String fromStop;
  final String toStop;
  final String description;
  final double freightAmount;
  final double paidAmount;
  final String paymentMode; // 'cash' | 'upi' | 'toPay'
  final bool isDelivered;
  final DateTime createdAt;

  const TripParcel({
    required this.id,
    required this.lrNumber,
    required this.senderName,
    this.senderPhone = '',
    required this.receiverName,
    this.receiverPhone = '',
    required this.fromStop,
    required this.toStop,
    this.description = '',
    required this.freightAmount,
    this.paidAmount = 0.0,
    this.paymentMode = 'cash',
    this.isDelivered = false,
    required this.createdAt,
  });

  double get balanceDue =>
      (freightAmount - paidAmount) < 0 ? 0.0 : (freightAmount - paidAmount);

  TripParcel copyWith({
    String? id,
    String? lrNumber,
    String? senderName,
    String? senderPhone,
    String? receiverName,
    String? receiverPhone,
    String? fromStop,
    String? toStop,
    String? description,
    double? freightAmount,
    double? paidAmount,
    String? paymentMode,
    bool? isDelivered,
    DateTime? createdAt,
  }) {
    return TripParcel(
      id: id ?? this.id,
      lrNumber: lrNumber ?? this.lrNumber,
      senderName: senderName ?? this.senderName,
      senderPhone: senderPhone ?? this.senderPhone,
      receiverName: receiverName ?? this.receiverName,
      receiverPhone: receiverPhone ?? this.receiverPhone,
      fromStop: fromStop ?? this.fromStop,
      toStop: toStop ?? this.toStop,
      description: description ?? this.description,
      freightAmount: freightAmount ?? this.freightAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      paymentMode: paymentMode ?? this.paymentMode,
      isDelivered: isDelivered ?? this.isDelivered,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory TripParcel.fromJson(Map<String, dynamic> json) {
    return TripParcel(
      id: json['id'] as String? ?? '',
      lrNumber: json['lrNumber'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      senderPhone: json['senderPhone'] as String? ?? '',
      receiverName: json['receiverName'] as String? ?? '',
      receiverPhone: json['receiverPhone'] as String? ?? '',
      fromStop: json['fromStop'] as String? ?? '',
      toStop: json['toStop'] as String? ?? '',
      description: json['description'] as String? ?? '',
      freightAmount: (json['freightAmount'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
      paymentMode: json['paymentMode'] as String? ?? 'cash',
      isDelivered: json['isDelivered'] as bool? ?? false,
      createdAt: parseDateTime(json['createdAt']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lrNumber': lrNumber,
        'senderName': senderName,
        if (senderPhone.isNotEmpty) 'senderPhone': senderPhone,
        'receiverName': receiverName,
        if (receiverPhone.isNotEmpty) 'receiverPhone': receiverPhone,
        'fromStop': fromStop,
        'toStop': toStop,
        if (description.isNotEmpty) 'description': description,
        'freightAmount': freightAmount,
        if (paidAmount > 0) 'paidAmount': paidAmount,
        if (paymentMode != 'cash') 'paymentMode': paymentMode,
        if (isDelivered) 'isDelivered': isDelivered,
        'createdAt': createdAt.toIso8601String(),
      };
}

/// Temporary phone-enquiry seat hold embedded inside [Trip] doc (auto-expires client-side).
@immutable
class SeatHold {
  final String seat;
  final DateTime heldUntil;
  final String note;
  final String heldBy;

  const SeatHold({
    required this.seat,
    required this.heldUntil,
    this.note = '',
    this.heldBy = '',
  });

  bool isActive({DateTime? now}) =>
      (now ?? DateTime.now()).isBefore(heldUntil);

  factory SeatHold.fromJson(Map<String, dynamic> json) {
    return SeatHold(
      seat: (json['seat'] as String? ?? '').trim(),
      heldUntil: parseDateTime(json['heldUntil']) ?? DateTime.now(),
      note: json['note'] as String? ?? '',
      heldBy: json['heldBy'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'seat': seat,
        'heldUntil': heldUntil.toIso8601String(),
        if (note.isNotEmpty) 'note': note,
        if (heldBy.isNotEmpty) 'heldBy': heldBy,
      };
}

@immutable
class Trip {
  static const String tbaSleeperBusId = '__TBA_SLEEPER__';
  static const String tbaSeaterBusId = '__TBA_SEATER__';

  static bool isTbaBusId(String busId) =>
      busId.trim().isEmpty || busId.startsWith('__TBA_');

  bool get isBusPendingAssign => isTbaBusId(busId);

  final String id;
  final String tenantId;
  final String busId;
  final String driverId;
  final String conductorId;
  final String routeId;
  final TripStatus status;
  final DateTime startDateTime;
  final CurrentLocation? currentLocation;
  final DateTime? departedAt;
  final DateTime? completedAt;
  final int delayMinutes;
  final double seatFare; // Main-office fixed per-seat fare (0 = default counter fare)
  final double doubleSofaFare; // Main-office fixed double sofa fare (0 = auto 2x seatFare)
  final List<TripExpense> expenses;
  final List<TripParcel> parcels;
  final List<SeatHold> seatHolds;

  const Trip({
    required this.id,
    required this.tenantId,
    required this.busId,
    required this.driverId,
    this.conductorId = '',
    required this.routeId,
    required this.status,
    required this.startDateTime,
    this.currentLocation,
    this.departedAt,
    this.completedAt,
    this.delayMinutes = 0,
    this.seatFare = 0.0,
    this.doubleSofaFare = 0.0,
    this.expenses = const [],
    this.parcels = const [],
    this.seatHolds = const [],
  });

  double get totalExpenses =>
      expenses.fold<double>(0.0, (sum, e) => sum + e.amount);

  double get totalParcelFreight =>
      parcels.fold<double>(0.0, (sum, p) => sum + p.freightAmount);

  double get totalParcelCollected =>
      parcels.fold<double>(0.0, (sum, p) => sum + p.paidAmount);

  Set<String> activeHeldSeatSet({DateTime? now}) {
    final ref = now ?? DateTime.now();
    return seatHolds
        .where((h) => h.seat.isNotEmpty && ref.isBefore(h.heldUntil))
        .map((h) => h.seat)
        .toSet();
  }

  SeatHold? activeHoldFor(String seat, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final key = seat.trim();
    for (final h in seatHolds) {
      if (h.seat == key && ref.isBefore(h.heldUntil)) return h;
    }
    return null;
  }

  /// Effective departure time used to compute stop ETAs:
  /// 1) Actual [departedAt] timestamp if already started (e.g., bus scheduled at 4:00 PM
  ///    but departed at 4:35 PM shifts all downstream stop times cleanly by +35m).
  /// 2) Otherwise scheduled [startDateTime] + explicit [delayMinutes] — and if still
  ///    parked (`scheduled`) past that time, automatically slides forward to [now].
  DateTime effectiveDepartureTime({DateTime? now}) {
    if (departedAt != null) return departedAt!;
    final delayedStart = startDateTime.add(Duration(minutes: delayMinutes));
    if (status == TripStatus.scheduled) {
      final refNow = now ?? DateTime.now();
      if (refNow.isAfter(delayedStart)) {
        return refNow;
      }
    }
    return delayedStart;
  }

  /// Effective departure delay in minutes vs scheduled [startDateTime].
  int effectiveDelayMinutes({DateTime? now}) {
    final diff = effectiveDepartureTime(now: now).difference(startDateTime).inMinutes;
    return diff > 0 ? diff : 0;
  }

  /// Determines passenger-facing tracking phase from status and scheduled start time.
  TripTrackingPhase trackingPhase({DateTime? now}) {
    if (status == TripStatus.completed) return TripTrackingPhase.completed;
    if (status == TripStatus.live) return TripTrackingPhase.live;

    final refNow = now ?? DateTime.now();
    final startDay = DateTime(startDateTime.year, startDateTime.month, startDateTime.day);
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    if (startDay.isAfter(today) && startDateTime.difference(refNow).inHours >= 8) {
      return TripTrackingPhase.futureScheduled;
    }
    return TripTrackingPhase.atParking;
  }

  /// Returns a new [Trip] instance with optionally modified fields.
  Trip copyWith({
    String? id,
    String? tenantId,
    String? busId,
    String? driverId,
    String? conductorId,
    String? routeId,
    TripStatus? status,
    DateTime? startDateTime,
    CurrentLocation? currentLocation,
    DateTime? departedAt,
    DateTime? completedAt,
    int? delayMinutes,
    double? seatFare,
    double? doubleSofaFare,
    List<TripExpense>? expenses,
    List<TripParcel>? parcels,
    List<SeatHold>? seatHolds,
  }) {
    return Trip(
      id: id ?? this.id,
      tenantId: tenantId ?? this.tenantId,
      busId: busId ?? this.busId,
      driverId: driverId ?? this.driverId,
      conductorId: conductorId ?? this.conductorId,
      routeId: routeId ?? this.routeId,
      status: status ?? this.status,
      startDateTime: startDateTime ?? this.startDateTime,
      currentLocation: currentLocation ?? this.currentLocation,
      departedAt: departedAt ?? this.departedAt,
      completedAt: completedAt ?? this.completedAt,
      delayMinutes: delayMinutes ?? this.delayMinutes,
      seatFare: seatFare ?? this.seatFare,
      doubleSofaFare: doubleSofaFare ?? this.doubleSofaFare,
      expenses: expenses ?? this.expenses,
      parcels: parcels ?? this.parcels,
      seatHolds: seatHolds ?? this.seatHolds,
    );
  }

  /// Deserializes a [Trip] from a JSON map.
  factory Trip.fromJson(Map<String, dynamic> json) {
    final rawLocation = json['currentLocation'];
    final locationMap = rawLocation is Map
        ? Map<String, dynamic>.from(rawLocation)
        : null;
    final rawExpenses = json['expenses'];
    final parsedExpenses = rawExpenses is List
        ? rawExpenses
            .whereType<Map>()
            .map((e) => TripExpense.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <TripExpense>[];
    final rawParcels = json['parcels'];
    final parsedParcels = rawParcels is List
        ? rawParcels
            .whereType<Map>()
            .map((p) => TripParcel.fromJson(Map<String, dynamic>.from(p)))
            .toList()
        : const <TripParcel>[];
    final rawHolds = json['seatHolds'];
    final parsedHolds = rawHolds is List
        ? rawHolds
            .whereType<Map>()
            .map((h) => SeatHold.fromJson(Map<String, dynamic>.from(h)))
            .toList()
        : const <SeatHold>[];
    return Trip(
      id: json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      busId: json['busId'] as String? ?? '',
      driverId: json['driverId'] as String? ?? '',
      conductorId: json['conductorId'] as String? ?? '',
      routeId: json['routeId'] as String? ?? '',
      status: TripStatus.fromString(json['status'] as String? ?? ''),
      startDateTime: parseDateTime(json['startDateTime']) ?? DateTime.now(),
      currentLocation: locationMap != null ? CurrentLocation.fromJson(locationMap) : null,
      departedAt: parseDateTime(json['departedAt']),
      completedAt: parseDateTime(json['completedAt']),
      delayMinutes: (json['delayMinutes'] as num?)?.toInt() ?? 0,
      seatFare: (json['seatFare'] as num?)?.toDouble() ?? 0.0,
      doubleSofaFare: (json['doubleSofaFare'] as num?)?.toDouble() ?? 0.0,
      expenses: parsedExpenses,
      parcels: parsedParcels,
      seatHolds: parsedHolds,
    );
  }

  /// Serializes a [Trip] to a JSON map suitable for Firestore and Realtime Database.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'tenantId': tenantId,
      'busId': busId,
      'driverId': driverId,
      'conductorId': conductorId,
      'routeId': routeId,
      'status': status.toJson(),
      'startDateTime': startDateTime.toIso8601String(),
      if (currentLocation != null) 'currentLocation': currentLocation!.toJson(),
      if (departedAt != null) 'departedAt': departedAt!.toIso8601String(),
      if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
      if (delayMinutes != 0) 'delayMinutes': delayMinutes,
      if (seatFare > 0) 'seatFare': seatFare,
      if (doubleSofaFare > 0) 'doubleSofaFare': doubleSofaFare,
      if (expenses.isNotEmpty)
        'expenses': expenses.map((e) => e.toJson()).toList(),
      if (parcels.isNotEmpty)
        'parcels': parcels.map((p) => p.toJson()).toList(),
      if (seatHolds.isNotEmpty)
        'seatHolds': seatHolds.map((h) => h.toJson()).toList(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Trip &&
        other.id == id &&
        other.tenantId == tenantId &&
        other.busId == busId &&
        other.driverId == driverId &&
        other.conductorId == conductorId &&
        other.routeId == routeId &&
        other.status == status &&
        other.startDateTime == startDateTime &&
        other.currentLocation == currentLocation;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      tenantId,
      busId,
      driverId,
      conductorId,
      routeId,
      status,
      startDateTime,
      currentLocation,
    );
  }

  @override
  String toString() {
    return 'Trip(id: $id, tenantId: $tenantId, busId: $busId, driverId: $driverId, conductorId: $conductorId, routeId: $routeId, status: $status, startDateTime: $startDateTime, currentLocation: $currentLocation)';
  }
}
