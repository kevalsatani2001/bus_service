import 'package:meta/meta.dart';
import 'utils.dart';

/// Current lifecycle status of a booked ticket.
enum TicketStatus {
  booked,
  cancelled;

  static TicketStatus fromString(String? value) {
    return TicketStatus.values.firstWhere(
      (e) => e.name == (value ?? '').toLowerCase().trim(),
      orElse: () => TicketStatus.booked,
    );
  }

  String toJson() => name;
}

/// Refund settlement state after full or partial ticket cancellation.
enum RefundStatus {
  none,
  pending,
  refunded;

  static RefundStatus fromString(String? value) {
    return RefundStatus.values.firstWhere(
      (e) => e.name == (value ?? '').toLowerCase().trim(),
      orElse: () => RefundStatus.none,
    );
  }

  String toJson() => name;
}

/// Indian cancellation time-slab classification before bus departure.
enum CancellationSlabTier {
  hours24Plus,
  hours12To24,
  hours4To12,
  under4Hours,
  busCancelled,
  alreadyBoarded,
}

/// Calculated cancellation breakdown for full or partial seat cancellation.
@immutable
class CancellationQuote {
  final CancellationSlabTier tier;
  final double originalFare;
  final int feePercent;
  final double cancellationFee;
  final double refundAmount;
  final double hoursRemaining;
  final bool canCancel;

  const CancellationQuote({
    required this.tier,
    required this.originalFare,
    required this.feePercent,
    required this.cancellationFee,
    required this.refundAmount,
    required this.hoursRemaining,
    required this.canCancel,
  });
}

/// Configurable Indian bus operator cancellation & reschedule policy.
/// Defaults follow standard Indian intercity/sleeper bus industry slabs.
@immutable
class CancellationPolicy {
  final int hours24PlusFeePct;
  final int hours12To24FeePct;
  final int hours4To12FeePct;
  final int under4HoursFeePct;
  final double rescheduleFee;
  final int minRescheduleHours;
  final bool allowPassengerRequests;

  const CancellationPolicy({
    this.hours24PlusFeePct = 10,
    this.hours12To24FeePct = 25,
    this.hours4To12FeePct = 50,
    this.under4HoursFeePct = 100,
    this.rescheduleFee = 50,
    this.minRescheduleHours = 4,
    this.allowPassengerRequests = true,
  });

  /// Calculates cancellation fee and refund for [seatsToCancel] out of [totalSeats].
  CancellationQuote calculateQuote({
    required double fareAmount,
    required DateTime departureTime,
    DateTime? now,
    bool isScanned = false,
    bool busCancelledByAgency = false,
    int seatsToCancel = 1,
    int totalSeats = 1,
  }) {
    final safeTotal = totalSeats < 1 ? 1 : totalSeats;
    final safeCancel = seatsToCancel.clamp(1, safeTotal);
    final sliceFare =
        fareAmount <= 0 ? 0.0 : _round2(fareAmount * (safeCancel / safeTotal));
    final refNow = now ?? DateTime.now();
    final hoursRemaining = departureTime.difference(refNow).inMinutes / 60.0;

    if (busCancelledByAgency) {
      return CancellationQuote(
        tier: CancellationSlabTier.busCancelled,
        originalFare: sliceFare,
        feePercent: 0,
        cancellationFee: 0,
        refundAmount: sliceFare,
        hoursRemaining: hoursRemaining,
        canCancel: true,
      );
    }

    if (isScanned) {
      return CancellationQuote(
        tier: CancellationSlabTier.alreadyBoarded,
        originalFare: sliceFare,
        feePercent: 100,
        cancellationFee: sliceFare,
        refundAmount: 0,
        hoursRemaining: hoursRemaining,
        canCancel: false,
      );
    }

    late final CancellationSlabTier tier;
    late final int pct;
    if (hoursRemaining >= 24.0) {
      tier = CancellationSlabTier.hours24Plus;
      pct = hours24PlusFeePct;
    } else if (hoursRemaining >= 12.0) {
      tier = CancellationSlabTier.hours12To24;
      pct = hours12To24FeePct;
    } else if (hoursRemaining >= 4.0) {
      tier = CancellationSlabTier.hours4To12;
      pct = hours4To12FeePct;
    } else {
      tier = CancellationSlabTier.under4Hours;
      pct = under4HoursFeePct;
    }

    final safePct = pct.clamp(0, 100);
    final fee = _round2(sliceFare * (safePct / 100.0));
    final refund = _round2((sliceFare - fee).clamp(0.0, sliceFare));

    return CancellationQuote(
      tier: tier,
      originalFare: sliceFare,
      feePercent: safePct,
      cancellationFee: fee,
      refundAmount: refund,
      hoursRemaining: hoursRemaining,
      canCancel: true,
    );
  }

  /// Whether rescheduling is within the allowed time window before departure.
  bool canReschedule({
    required DateTime departureTime,
    DateTime? now,
    bool isScanned = false,
    bool isAgencyOverride = false,
  }) {
    if (isScanned && !isAgencyOverride) return false;
    if (isAgencyOverride) return true;
    final refNow = now ?? DateTime.now();
    final hours = departureTime.difference(refNow).inMinutes / 60.0;
    return hours >= minRescheduleHours;
  }

  /// Net adjustment due (> 0 collect extra from passenger, < 0 refund/adjust).
  double netRescheduleAdjustment({
    required double oldFare,
    required double newFare,
    bool waiveFee = false,
  }) {
    final fee = waiveFee ? 0.0 : rescheduleFee;
    return _round2((newFare - oldFare) + fee);
  }

  static double _round2(double value) => (value * 100).round() / 100.0;

  CancellationPolicy copyWith({
    int? hours24PlusFeePct,
    int? hours12To24FeePct,
    int? hours4To12FeePct,
    int? under4HoursFeePct,
    double? rescheduleFee,
    int? minRescheduleHours,
    bool? allowPassengerRequests,
  }) {
    return CancellationPolicy(
      hours24PlusFeePct: hours24PlusFeePct ?? this.hours24PlusFeePct,
      hours12To24FeePct: hours12To24FeePct ?? this.hours12To24FeePct,
      hours4To12FeePct: hours4To12FeePct ?? this.hours4To12FeePct,
      under4HoursFeePct: under4HoursFeePct ?? this.under4HoursFeePct,
      rescheduleFee: rescheduleFee ?? this.rescheduleFee,
      minRescheduleHours: minRescheduleHours ?? this.minRescheduleHours,
      allowPassengerRequests:
          allowPassengerRequests ?? this.allowPassengerRequests,
    );
  }

  factory CancellationPolicy.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CancellationPolicy();
    return CancellationPolicy(
      hours24PlusFeePct: (json['hours24PlusFeePct'] as num?)?.toInt() ?? 10,
      hours12To24FeePct: (json['hours12To24FeePct'] as num?)?.toInt() ?? 25,
      hours4To12FeePct: (json['hours4To12FeePct'] as num?)?.toInt() ?? 50,
      under4HoursFeePct: (json['under4HoursFeePct'] as num?)?.toInt() ?? 100,
      rescheduleFee: (json['rescheduleFee'] as num?)?.toDouble() ?? 50,
      minRescheduleHours: (json['minRescheduleHours'] as num?)?.toInt() ?? 4,
      allowPassengerRequests:
          json['allowPassengerRequests'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'hours24PlusFeePct': hours24PlusFeePct,
        'hours12To24FeePct': hours12To24FeePct,
        'hours4To12FeePct': hours4To12FeePct,
        'under4HoursFeePct': under4HoursFeePct,
        'rescheduleFee': rescheduleFee,
        'minRescheduleHours': minRescheduleHours,
        'allowPassengerRequests': allowPassengerRequests,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CancellationPolicy &&
          other.hours24PlusFeePct == hours24PlusFeePct &&
          other.hours12To24FeePct == hours12To24FeePct &&
          other.hours4To12FeePct == hours4To12FeePct &&
          other.under4HoursFeePct == under4HoursFeePct &&
          other.rescheduleFee == rescheduleFee &&
          other.minRescheduleHours == minRescheduleHours &&
          other.allowPassengerRequests == allowPassengerRequests;

  @override
  int get hashCode => Object.hash(
        hours24PlusFeePct,
        hours12To24FeePct,
        hours4To12FeePct,
        under4HoursFeePct,
        rescheduleFee,
        minRescheduleHours,
        allowPassengerRequests,
      );
}

/// Immutable audit log entry recorded whenever a ticket is booked or modified.
@immutable
class TicketChangeLog {
  final DateTime timestamp;
  final String action; // booked, seatChanged, stopChanged, rescheduled, partialCancelled, cancelled, refunded
  final String summary;
  final String actor; // agency, passenger
  final double feeAmount;
  final double refundAmount;
  final double adjustmentAmount;

  const TicketChangeLog({
    required this.timestamp,
    required this.action,
    required this.summary,
    this.actor = 'agency',
    this.feeAmount = 0,
    this.refundAmount = 0,
    this.adjustmentAmount = 0,
  });

  factory TicketChangeLog.fromJson(Map<String, dynamic> json) {
    return TicketChangeLog(
      timestamp: parseDateTime(json['timestamp']) ?? DateTime.now(),
      action: json['action'] as String? ?? 'booked',
      summary: json['summary'] as String? ?? '',
      actor: json['actor'] as String? ?? 'agency',
      feeAmount: (json['feeAmount'] as num?)?.toDouble() ?? 0,
      refundAmount: (json['refundAmount'] as num?)?.toDouble() ?? 0,
      adjustmentAmount: (json['adjustmentAmount'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'action': action,
        'summary': summary,
        'actor': actor,
        if (feeAmount != 0) 'feeAmount': feeAmount,
        if (refundAmount != 0) 'refundAmount': refundAmount,
        if (adjustmentAmount != 0) 'adjustmentAmount': adjustmentAmount,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TicketChangeLog &&
          other.timestamp == timestamp &&
          other.action == action &&
          other.summary == summary &&
          other.actor == actor &&
          other.feeAmount == feeAmount &&
          other.refundAmount == refundAmount &&
          other.adjustmentAmount == adjustmentAmount;

  @override
  int get hashCode => Object.hash(
        timestamp,
        action,
        summary,
        actor,
        feeAmount,
        refundAmount,
        adjustmentAmount,
      );
}

/// Type of modification requested by a passenger.
enum TicketRequestType {
  cancel,
  seatChange,
  reschedule;

  static TicketRequestType fromString(String? value) {
    return TicketRequestType.values.firstWhere(
      (e) => e.name == (value ?? '').trim(),
      orElse: () => TicketRequestType.cancel,
    );
  }

  String toJson() => name;
}

/// Review status of a passenger modification/cancellation request.
enum TicketRequestStatus {
  pending,
  approved,
  rejected;

  static TicketRequestStatus fromString(String? value) {
    return TicketRequestStatus.values.firstWhere(
      (e) => e.name == (value ?? '').toLowerCase().trim(),
      orElse: () => TicketRequestStatus.pending,
    );
  }

  String toJson() => name;
}

/// Passenger-submitted ticket change / cancellation request reviewed by the agency.
@immutable
class TicketModificationRequest {
  static const int maxRequestsPerTicket = 3;
  static const int cooldownMinutes = 5;

  final String id;
  final String ticketId;
  final String tenantId;
  final String tripId;
  final TicketRequestType type;
  final TicketRequestStatus status;
  final String passengerName;
  final String passengerPhone;
  final String currentSeat;
  final String requestedSeats;
  final String requestedDateOrTrip;
  final String requestedBoardingPoint;
  final String requestedDropPoint;
  final String reason;
  final double estimatedRefund;
  final double estimatedFee;
  final DateTime createdAt;
  final DateTime? submittedAt;
  final int requestCount;
  final bool requestsLocked;
  final DateTime? resolvedAt;
  final String resolutionNote;

  const TicketModificationRequest({
    required this.id,
    required this.ticketId,
    required this.tenantId,
    required this.tripId,
    required this.type,
    this.status = TicketRequestStatus.pending,
    required this.passengerName,
    required this.passengerPhone,
    this.currentSeat = '',
    this.requestedSeats = '',
    this.requestedDateOrTrip = '',
    this.requestedBoardingPoint = '',
    this.requestedDropPoint = '',
    this.reason = '',
    this.estimatedRefund = 0,
    this.estimatedFee = 0,
    required this.createdAt,
    this.submittedAt,
    this.requestCount = 1,
    this.requestsLocked = false,
    this.resolvedAt,
    this.resolutionNote = '',
  });

  bool get isPending => status == TicketRequestStatus.pending;
  bool get isLimitReached => requestCount >= maxRequestsPerTicket;

  int cooldownRemainingSeconds({DateTime? now}) {
    final anchor = submittedAt;
    if (anchor == null) return 0;
    final refNow = now ?? DateTime.now();
    final elapsedSec = refNow.difference(anchor).inSeconds;
    const totalCooldownSec = cooldownMinutes * 60;
    if (elapsedSec < 0) return totalCooldownSec;
    return elapsedSec >= totalCooldownSec ? 0 : (totalCooldownSec - elapsedSec);
  }

  TicketModificationRequest copyWith({
    String? id,
    String? ticketId,
    String? tenantId,
    String? tripId,
    TicketRequestType? type,
    TicketRequestStatus? status,
    String? passengerName,
    String? passengerPhone,
    String? currentSeat,
    String? requestedSeats,
    String? requestedDateOrTrip,
    String? requestedBoardingPoint,
    String? requestedDropPoint,
    String? reason,
    double? estimatedRefund,
    double? estimatedFee,
    DateTime? createdAt,
    DateTime? submittedAt,
    int? requestCount,
    bool? requestsLocked,
    DateTime? resolvedAt,
    String? resolutionNote,
  }) {
    return TicketModificationRequest(
      id: id ?? this.id,
      ticketId: ticketId ?? this.ticketId,
      tenantId: tenantId ?? this.tenantId,
      tripId: tripId ?? this.tripId,
      type: type ?? this.type,
      status: status ?? this.status,
      passengerName: passengerName ?? this.passengerName,
      passengerPhone: passengerPhone ?? this.passengerPhone,
      currentSeat: currentSeat ?? this.currentSeat,
      requestedSeats: requestedSeats ?? this.requestedSeats,
      requestedDateOrTrip: requestedDateOrTrip ?? this.requestedDateOrTrip,
      requestedBoardingPoint:
          requestedBoardingPoint ?? this.requestedBoardingPoint,
      requestedDropPoint: requestedDropPoint ?? this.requestedDropPoint,
      reason: reason ?? this.reason,
      estimatedRefund: estimatedRefund ?? this.estimatedRefund,
      estimatedFee: estimatedFee ?? this.estimatedFee,
      createdAt: createdAt ?? this.createdAt,
      submittedAt: submittedAt ?? this.submittedAt,
      requestCount: requestCount ?? this.requestCount,
      requestsLocked: requestsLocked ?? this.requestsLocked,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      resolutionNote: resolutionNote ?? this.resolutionNote,
    );
  }

  factory TicketModificationRequest.fromJson(Map<String, dynamic> json) {
    final created = parseDateTime(json['createdAt']) ?? DateTime.now();
    return TicketModificationRequest(
      id: json['id'] as String? ?? '',
      ticketId: json['ticketId'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      tripId: json['tripId'] as String? ?? '',
      type: TicketRequestType.fromString(json['type'] as String?),
      status: TicketRequestStatus.fromString(json['status'] as String?),
      passengerName: json['passengerName'] as String? ?? '',
      passengerPhone: json['passengerPhone'] as String? ?? '',
      currentSeat: json['currentSeat'] as String? ?? '',
      requestedSeats: json['requestedSeats'] as String? ?? '',
      requestedDateOrTrip: json['requestedDateOrTrip'] as String? ?? '',
      requestedBoardingPoint: json['requestedBoardingPoint'] as String? ?? '',
      requestedDropPoint: json['requestedDropPoint'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      estimatedRefund: (json['estimatedRefund'] as num?)?.toDouble() ?? 0,
      estimatedFee: (json['estimatedFee'] as num?)?.toDouble() ?? 0,
      createdAt: created,
      submittedAt: parseDateTime(json['submittedAt']),
      requestCount: (json['requestCount'] as num?)?.toInt() ?? 1,
      requestsLocked: json['requestsLocked'] as bool? ?? false,
      resolvedAt: parseDateTime(json['resolvedAt']),
      resolutionNote: json['resolutionNote'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'ticketId': ticketId,
        'tenantId': tenantId,
        'tripId': tripId,
        'type': type.toJson(),
        'status': status.toJson(),
        'passengerName': passengerName,
        'passengerPhone': passengerPhone,
        if (currentSeat.isNotEmpty) 'currentSeat': currentSeat,
        if (requestedSeats.isNotEmpty) 'requestedSeats': requestedSeats,
        if (requestedDateOrTrip.isNotEmpty)
          'requestedDateOrTrip': requestedDateOrTrip,
        if (requestedBoardingPoint.isNotEmpty)
          'requestedBoardingPoint': requestedBoardingPoint,
        if (requestedDropPoint.isNotEmpty)
          'requestedDropPoint': requestedDropPoint,
        if (reason.isNotEmpty) 'reason': reason,
        if (estimatedRefund > 0) 'estimatedRefund': estimatedRefund,
        if (estimatedFee > 0) 'estimatedFee': estimatedFee,
        'createdAt': createdAt.toIso8601String(),
        if (submittedAt != null) 'submittedAt': submittedAt!.toIso8601String(),
        'requestCount': requestCount,
        if (requestsLocked) 'requestsLocked': true,
        if (resolvedAt != null) 'resolvedAt': resolvedAt!.toIso8601String(),
        if (resolutionNote.isNotEmpty) 'resolutionNote': resolutionNote,
      };
}

/// Pure-Dart shallow list equality helper.
bool changeLogListEquals(List<TicketChangeLog> a, List<TicketChangeLog> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
