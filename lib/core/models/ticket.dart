import 'dart:convert';
import 'package:meta/meta.dart';
import 'ticket_policy.dart';
import 'utils.dart';

@immutable
class Ticket {
  final String id;
  final String tenantId;
  final String tripId;
  final String passengerName;
  final String passengerPhone;
  final String whatsappPhone; // Optional alternate WhatsApp number if calling number isn't on WA
  final String seatNumber; // Alphanumeric support (e.g. "12A", "15")
  final String boardingPoint;
  final String dropPoint;
  final String qrHash;
  final String trackingUrl;
  final bool isScanned;
  final DateTime bookedAt;
  final double fareAmount;
  final double paidAmount;
  final double discountAmount;
  final String discountLabel;
  final TicketStatus status;
  final double cancellationFee;
  final double refundAmount;
  final double adjustmentAmount;
  final RefundStatus refundStatus;
  final String refundMethod;
  final String cancellationReason;
  final DateTime? cancelledAt;
  final List<TicketChangeLog> modificationHistory;
  final Map<String, String> seatBoardings;
  final Map<String, String> seatDrops;
  final List<String> pickedSeats;
  final String paymentMode; // 'cash' | 'upi' | 'card' | 'credit'
  final String bookingAgentName;
  final String branchId;
  final String branchName;
  final double agentCommission;
  final double gstAmount;

  const Ticket({
    required this.id,
    required this.tenantId,
    required this.tripId,
    required this.passengerName,
    required this.passengerPhone,
    this.whatsappPhone = '',
    required this.seatNumber,
    this.boardingPoint = '',
    this.dropPoint = '',
    required this.qrHash,
    this.trackingUrl = '',
    required this.isScanned,
    required this.bookedAt,
    this.fareAmount = 0.0,
    this.paidAmount = 0.0,
    this.discountAmount = 0.0,
    this.discountLabel = '',
    this.status = TicketStatus.booked,
    this.cancellationFee = 0.0,
    this.refundAmount = 0.0,
    this.adjustmentAmount = 0.0,
    this.refundStatus = RefundStatus.none,
    this.refundMethod = '',
    this.cancellationReason = '',
    this.cancelledAt,
    this.modificationHistory = const [],
    this.seatBoardings = const {},
    this.seatDrops = const {},
    this.pickedSeats = const [],
    this.paymentMode = 'cash',
    this.bookingAgentName = '',
    this.branchId = '',
    this.branchName = '',
    this.agentCommission = 0.0,
    this.gstAmount = 0.0,
  });

  String get effectiveBranchLabel =>
      branchName.trim().isNotEmpty ? branchName.trim() : bookingAgentName.trim();

  bool get isCancelled => status == TicketStatus.cancelled;
  bool get isActive => status == TicketStatus.booked;

  /// Pre-discount ticket fare (computed client-side -> 0 extra DB bytes).
  double get grossFare => fareAmount + discountAmount;

  /// Computes flat or percentage discount cleanly with zero negative overflow.
  static ({double discountRs, double netFare, String label}) computeDiscount({
    required double grossFare,
    required double value,
    required bool isPercent,
  }) {
    final safeGross = grossFare < 0 ? 0.0 : grossFare;
    if (safeGross <= 0 || value <= 0) {
      return (discountRs: 0.0, netFare: safeGross, label: '');
    }
    if (isPercent) {
      final pct = value.clamp(0.0, 100.0);
      final disc = (safeGross * pct / 100.0).roundToDouble();
      final safeDisc = disc > safeGross ? safeGross : disc;
      final pctStr = pct == pct.roundToDouble()
          ? '${pct.toStringAsFixed(0)}%'
          : '${pct.toStringAsFixed(1)}%';
      final net = safeGross - safeDisc;
      return (
        discountRs: safeDisc,
        netFare: net < 0 ? 0.0 : net,
        label: pctStr,
      );
    }
    final safeDisc = value > safeGross ? safeGross : value;
    final net = safeGross - safeDisc;
    return (
      discountRs: safeDisc,
      netFare: net < 0 ? 0.0 : net,
      label: '₹${safeDisc.toStringAsFixed(0)}',
    );
  }

  /// Branch / Peta-Office commission & known-customer discount settlement:
  /// - Main Office controls [commissionPercent] (e.g. 10%).
  /// - Peta Office may waive up to [maxCommission] as a discount for known customers.
  /// - Main Office's net receivable (`grossFare - maxCommission`) stays 100% protected.
  static ({
    double maxCommission,
    double waivedDiscount,
    double branchEarnedCommission,
    double netFare,
    double mainAgencyPayable,
  }) computeBranchSettlement({
    required double grossFare,
    required double commissionPercent,
    double waivedAsDiscount = 0.0,
  }) {
    final safeGross = grossFare < 0 ? 0.0 : grossFare;
    final safePct = commissionPercent.clamp(0.0, 50.0);
    final maxComm = (safeGross * safePct / 100.0).roundToDouble();
    final safeWaived = waivedAsDiscount.isNaN
        ? 0.0
        : waivedAsDiscount.clamp(0.0, maxComm).roundToDouble();
    final netFare = (safeGross - safeWaived) < 0 ? 0.0 : (safeGross - safeWaived);
    final earnedComm =
        (maxComm - safeWaived) < 0 ? 0.0 : (maxComm - safeWaived);
    final mainPayable =
        (safeGross - maxComm) < 0 ? 0.0 : (safeGross - maxComm);
    return (
      maxCommission: maxComm,
      waivedDiscount: safeWaived,
      branchEarnedCommission: earnedComm,
      netFare: netFare,
      mainAgencyPayable: mainPayable,
    );
  }

  /// Effective total ticket fare after seat/date modifications.
  double get effectiveTotalFare {
    final total = fareAmount + adjustmentAmount;
    return total < 0 ? 0.0 : total;
  }

  /// Remaining unpaid balance due from the passenger (computed client-side -> 0 extra DB bytes).
  double get balanceDue {
    final due = effectiveTotalFare - paidAmount;
    return due < 0 ? 0.0 : due;
  }

  bool get isFullyPaid => effectiveTotalFare <= 0 || paidAmount >= effectiveTotalFare;

  /// Encodes compact offline verification token (`s|f|p`) using URL-safe Base64
  /// so conductor/tracking tools can inspect balance without extra Firestore queries.
  String toCompactToken() {
    final raw =
        '$seatNumber|${effectiveTotalFare.toStringAsFixed(0)}|${paidAmount.toStringAsFixed(0)}';
    return base64Url.encode(utf8.encode(raw)).replaceAll('=', '');
  }

  /// Decodes compact offline token produced by [toCompactToken].
  static ({String seats, double totalFare, double paidAmount})? decodeCompactToken(
    String token,
  ) {
    try {
      final padded = token.padRight((token.length + 3) ~/ 4 * 4, '=');
      final raw = utf8.decode(base64Url.decode(padded));
      final parts = raw.split('|');
      if (parts.length < 3) return null;
      return (
        seats: parts[0],
        totalFare: double.tryParse(parts[1]) ?? 0.0,
        paidAmount: double.tryParse(parts[2]) ?? 0.0,
      );
    } catch (_) {
      return null;
    }
  }

  List<String> get seatList => seatNumber
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  String boardingForSeat(String seat) {
    final override = seatBoardings[seat.trim()]?.trim() ?? '';
    return override.isNotEmpty ? override : boardingPoint;
  }

  String dropForSeat(String seat) {
    final override = seatDrops[seat.trim()]?.trim() ?? '';
    return override.isNotEmpty ? override : dropPoint;
  }

  bool isSeatPicked(String seat) =>
      isScanned || pickedSeats.contains(seat.trim());

  bool get isFullyPicked =>
      seatList.isNotEmpty && seatList.every(isSeatPicked);

  /// Effective WhatsApp destination phone (alternate if provided, else calling number).
  String get effectiveWhatsappPhone =>
      whatsappPhone.trim().isNotEmpty ? whatsappPhone.trim() : passengerPhone.trim();

  /// Returns a new [Ticket] instance with optionally modified fields.
  Ticket copyWith({
    String? id,
    String? tenantId,
    String? tripId,
    String? passengerName,
    String? passengerPhone,
    String? whatsappPhone,
    String? seatNumber,
    String? boardingPoint,
    String? dropPoint,
    String? qrHash,
    String? trackingUrl,
    bool? isScanned,
    DateTime? bookedAt,
    double? fareAmount,
    double? paidAmount,
    double? discountAmount,
    String? discountLabel,
    TicketStatus? status,
    double? cancellationFee,
    double? refundAmount,
    double? adjustmentAmount,
    RefundStatus? refundStatus,
    String? refundMethod,
    String? cancellationReason,
    DateTime? cancelledAt,
    bool clearCancelledAt = false,
    List<TicketChangeLog>? modificationHistory,
    Map<String, String>? seatBoardings,
    Map<String, String>? seatDrops,
    List<String>? pickedSeats,
    String? paymentMode,
    String? bookingAgentName,
    String? branchId,
    String? branchName,
    double? agentCommission,
    double? gstAmount,
  }) {
    return Ticket(
      id: id ?? this.id,
      tenantId: tenantId ?? this.tenantId,
      tripId: tripId ?? this.tripId,
      passengerName: passengerName ?? this.passengerName,
      passengerPhone: passengerPhone ?? this.passengerPhone,
      whatsappPhone: whatsappPhone ?? this.whatsappPhone,
      seatNumber: seatNumber ?? this.seatNumber,
      boardingPoint: boardingPoint ?? this.boardingPoint,
      dropPoint: dropPoint ?? this.dropPoint,
      qrHash: qrHash ?? this.qrHash,
      trackingUrl: trackingUrl ?? this.trackingUrl,
      isScanned: isScanned ?? this.isScanned,
      bookedAt: bookedAt ?? this.bookedAt,
      fareAmount: fareAmount ?? this.fareAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      discountAmount: discountAmount ?? this.discountAmount,
      discountLabel: discountLabel ?? this.discountLabel,
      status: status ?? this.status,
      cancellationFee: cancellationFee ?? this.cancellationFee,
      refundAmount: refundAmount ?? this.refundAmount,
      adjustmentAmount: adjustmentAmount ?? this.adjustmentAmount,
      refundStatus: refundStatus ?? this.refundStatus,
      refundMethod: refundMethod ?? this.refundMethod,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      cancelledAt: clearCancelledAt ? null : (cancelledAt ?? this.cancelledAt),
      modificationHistory: modificationHistory ?? this.modificationHistory,
      seatBoardings: seatBoardings ?? this.seatBoardings,
      seatDrops: seatDrops ?? this.seatDrops,
      pickedSeats: pickedSeats ?? this.pickedSeats,
      paymentMode: paymentMode ?? this.paymentMode,
      bookingAgentName: bookingAgentName ?? this.bookingAgentName,
      branchId: branchId ?? this.branchId,
      branchName: branchName ?? this.branchName,
      agentCommission: agentCommission ?? this.agentCommission,
      gstAmount: gstAmount ?? this.gstAmount,
    );
  }

  /// Deserializes a [Ticket] from a JSON map.
  factory Ticket.fromJson(Map<String, dynamic> json) {
    final rawHistory = json['modificationHistory'];
    final history = rawHistory is List
        ? rawHistory
            .whereType<Map>()
            .map((m) => TicketChangeLog.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <TicketChangeLog>[];
    final rawSeatBoardings = json['seatBoardings'];
    final parsedSeatBoardings = rawSeatBoardings is Map
        ? rawSeatBoardings.map(
            (k, v) => MapEntry(k.toString().trim(), v?.toString().trim() ?? ''),
          )
        : const <String, String>{};
    final rawSeatDrops = json['seatDrops'];
    final parsedSeatDrops = rawSeatDrops is Map
        ? rawSeatDrops.map(
            (k, v) => MapEntry(k.toString().trim(), v?.toString().trim() ?? ''),
          )
        : const <String, String>{};
    final rawPickedSeats = json['pickedSeats'];
    final parsedPickedSeats = rawPickedSeats is List
        ? rawPickedSeats
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];
    return Ticket(
      id: json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      tripId: json['tripId'] as String? ?? '',
      passengerName: json['passengerName'] as String? ?? '',
      passengerPhone: json['passengerPhone'] as String? ?? '',
      whatsappPhone: json['whatsappPhone'] as String? ?? '',
      seatNumber: json['seatNumber'] as String? ?? '',
      boardingPoint: json['boardingPoint'] as String? ?? '',
      dropPoint: json['dropPoint'] as String? ?? '',
      qrHash: json['qrHash'] as String? ?? '',
      trackingUrl: json['trackingUrl'] as String? ?? '',
      isScanned: json['isScanned'] as bool? ?? false,
      bookedAt: parseDateTime(json['bookedAt']) ?? DateTime.now(),
      fareAmount: (json['fareAmount'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
      discountLabel: json['discountLabel'] as String? ?? '',
      status: TicketStatus.fromString(json['status'] as String?),
      cancellationFee: (json['cancellationFee'] as num?)?.toDouble() ?? 0.0,
      refundAmount: (json['refundAmount'] as num?)?.toDouble() ?? 0.0,
      adjustmentAmount: (json['adjustmentAmount'] as num?)?.toDouble() ?? 0.0,
      refundStatus: RefundStatus.fromString(json['refundStatus'] as String?),
      refundMethod: json['refundMethod'] as String? ?? '',
      cancellationReason: json['cancellationReason'] as String? ?? '',
      cancelledAt: parseDateTime(json['cancelledAt']),
      modificationHistory: history,
      seatBoardings: parsedSeatBoardings,
      seatDrops: parsedSeatDrops,
      pickedSeats: parsedPickedSeats,
      paymentMode: json['paymentMode'] as String? ?? 'cash',
      bookingAgentName: json['bookingAgentName'] as String? ?? '',
      branchId: json['branchId'] as String? ?? '',
      branchName: json['branchName'] as String? ?? '',
      agentCommission: (json['agentCommission'] as num?)?.toDouble() ?? 0.0,
      gstAmount: (json['gstAmount'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Serializes a [Ticket] to a JSON map suitable for Firestore and Realtime Database.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'tenantId': tenantId,
      'tripId': tripId,
      'passengerName': passengerName,
      'passengerPhone': passengerPhone,
      if (whatsappPhone.isNotEmpty) 'whatsappPhone': whatsappPhone,
      'seatNumber': seatNumber,
      'boardingPoint': boardingPoint,
      'dropPoint': dropPoint,
      'qrHash': qrHash,
      'trackingUrl': trackingUrl,
      'isScanned': isScanned,
      'bookedAt': bookedAt.toIso8601String(),
      if (fareAmount > 0) 'fareAmount': fareAmount,
      if (paidAmount > 0) 'paidAmount': paidAmount,
      if (discountAmount > 0) 'discountAmount': discountAmount,
      if (discountLabel.isNotEmpty) 'discountLabel': discountLabel,
      if (status != TicketStatus.booked) 'status': status.toJson(),
      if (cancellationFee > 0) 'cancellationFee': cancellationFee,
      if (refundAmount > 0) 'refundAmount': refundAmount,
      if (adjustmentAmount != 0) 'adjustmentAmount': adjustmentAmount,
      if (refundStatus != RefundStatus.none)
        'refundStatus': refundStatus.toJson(),
      if (refundMethod.isNotEmpty) 'refundMethod': refundMethod,
      if (cancellationReason.isNotEmpty)
        'cancellationReason': cancellationReason,
      if (cancelledAt != null) 'cancelledAt': cancelledAt!.toIso8601String(),
      if (modificationHistory.isNotEmpty)
        'modificationHistory':
            modificationHistory.map((e) => e.toJson()).toList(),
      if (seatBoardings.isNotEmpty) 'seatBoardings': seatBoardings,
      if (seatDrops.isNotEmpty) 'seatDrops': seatDrops,
      if (pickedSeats.isNotEmpty) 'pickedSeats': pickedSeats,
      if (paymentMode != 'cash') 'paymentMode': paymentMode,
      if (bookingAgentName.isNotEmpty) 'bookingAgentName': bookingAgentName,
      if (branchId.isNotEmpty) 'branchId': branchId,
      if (branchName.isNotEmpty) 'branchName': branchName,
      if (agentCommission > 0) 'agentCommission': agentCommission,
      if (gstAmount > 0) 'gstAmount': gstAmount,
    };
  }

  static bool _stringMapEquals(Map<String, String> a, Map<String, String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static bool _stringListEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Ticket &&
        other.id == id &&
        other.tenantId == tenantId &&
        other.tripId == tripId &&
        other.passengerName == passengerName &&
        other.passengerPhone == passengerPhone &&
        other.whatsappPhone == whatsappPhone &&
        other.seatNumber == seatNumber &&
        other.boardingPoint == boardingPoint &&
        other.dropPoint == dropPoint &&
        other.qrHash == qrHash &&
        other.isScanned == isScanned &&
        other.bookedAt == bookedAt &&
        other.fareAmount == fareAmount &&
        other.paidAmount == paidAmount &&
        other.discountAmount == discountAmount &&
        other.discountLabel == discountLabel &&
        other.status == status &&
        other.cancellationFee == cancellationFee &&
        other.refundAmount == refundAmount &&
        other.adjustmentAmount == adjustmentAmount &&
        other.refundStatus == refundStatus &&
        other.refundMethod == refundMethod &&
        other.cancellationReason == cancellationReason &&
        other.cancelledAt == cancelledAt &&
        changeLogListEquals(other.modificationHistory, modificationHistory) &&
        _stringMapEquals(other.seatBoardings, seatBoardings) &&
        _stringMapEquals(other.seatDrops, seatDrops) &&
        _stringListEquals(other.pickedSeats, pickedSeats) &&
        other.paymentMode == paymentMode &&
        other.bookingAgentName == bookingAgentName &&
        other.branchId == branchId &&
        other.branchName == branchName &&
        other.agentCommission == agentCommission &&
        other.gstAmount == gstAmount;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      tenantId,
      tripId,
      passengerName,
      passengerPhone,
      whatsappPhone,
      seatNumber,
      qrHash,
      isScanned,
      bookedAt,
      fareAmount,
      Object.hash(paidAmount, discountAmount, discountLabel),
      status,
      refundStatus,
      cancelledAt,
      Object.hashAll(modificationHistory),
    );
  }

  @override
  String toString() {
    return 'Ticket(id: $id, tenantId: $tenantId, tripId: $tripId, passengerName: $passengerName, passengerPhone: $passengerPhone, whatsappPhone: $whatsappPhone, seatNumber: $seatNumber, qrHash: $qrHash, isScanned: $isScanned, bookedAt: $bookedAt)';
  }
}
