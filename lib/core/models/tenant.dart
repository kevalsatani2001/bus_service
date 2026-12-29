import 'package:meta/meta.dart';
import 'ticket_policy.dart';
import 'utils.dart';

@immutable
class Tenant {
  final String id;
  final String name;
  final String? logoUrl;
  final String themeColorHex; // Hex color representation (Default #2dd4bf)
  final bool isActive;
  final DateTime createdAt;

  // New fields for Agency Registration
  final String? ownerName;
  final String? email;
  final String? phone;
  final String? nightEmergencyPhone;
  final String? backupHelplinePhone;
  final String? businessLicenseNo;
  final String status; // 'pending', 'approved', 'blocked'
  final CancellationPolicy cancellationPolicy;

  // Subscription / Plan tracking (maxBuses == 0 means Unlimited)
  final String planId; // e.g. 'starter', 'growth', 'custom', or ''
  final String planName;
  final int maxBuses;
  final int planPriceInr;
  final DateTime? planExpiresAt;
  final int dataRetentionDays;
  final int noticeRetentionDays;

  /// Getter for backward compatibility referencing the theme color hex.
  String get themeColor => themeColorHex;

  /// Returns 24x7 night emergency phone if configured, otherwise falls back to agency phone.
  String? get effectiveEmergencyPhone {
    final night = nightEmergencyPhone?.trim() ?? '';
    if (night.isNotEmpty) return night;
    final main = phone?.trim() ?? '';
    return main.isNotEmpty ? main : null;
  }

  bool get hasBusLimit => maxBuses > 0;
  bool get isCustomPlan => planId == 'custom';
  bool get isPlanExpired =>
      planExpiresAt != null && DateTime.now().isAfter(planExpiresAt!);

  int? get daysRemaining =>
      planExpiresAt == null ? null : planExpiresAt!.difference(DateTime.now()).inDays;

  int daysPastPlanExpiry({DateTime? now}) {
    if (planExpiresAt == null) return 0;
    final ref = now ?? DateTime.now();
    if (!ref.isAfter(planExpiresAt!)) return 0;
    return ref.difference(planExpiresAt!).inDays;
  }

  bool isPlanExpiringSoon({int withinDays = 5, DateTime? now}) {
    if (planExpiresAt == null) return false;
    final ref = now ?? DateTime.now();
    return !ref.isAfter(planExpiresAt!) &&
        planExpiresAt!.difference(ref).inDays <= withinDays;
  }

  bool isSubscriptionLocked({int graceDays = 3, DateTime? now}) {
    if (planExpiresAt == null) return false;
    return daysPastPlanExpiry(now: now) > graceDays;
  }

  const Tenant({
    required this.id,
    required this.name,
    this.logoUrl,
    this.themeColorHex = '#2dd4bf',
    required this.isActive,
    required this.createdAt,
    this.ownerName,
    this.email,
    this.phone,
    this.nightEmergencyPhone,
    this.backupHelplinePhone,
    this.businessLicenseNo,
    this.status = 'pending',
    this.cancellationPolicy = const CancellationPolicy(),
    this.planId = '',
    this.planName = '',
    this.maxBuses = 0,
    this.planPriceInr = 0,
    this.planExpiresAt,
    this.dataRetentionDays = 45,
    this.noticeRetentionDays = 30,
  });

  /// Returns a new [Tenant] instance with optionally modified fields.
  Tenant copyWith({
    String? id,
    String? name,
    String? logoUrl,
    bool clearLogoUrl = false,
    String? themeColorHex,
    bool? isActive,
    DateTime? createdAt,
    String? ownerName,
    String? email,
    String? phone,
    String? nightEmergencyPhone,
    String? backupHelplinePhone,
    String? businessLicenseNo,
    String? status,
    CancellationPolicy? cancellationPolicy,
    String? planId,
    String? planName,
    int? maxBuses,
    int? planPriceInr,
    DateTime? planExpiresAt,
    bool clearPlanExpiresAt = false,
    int? dataRetentionDays,
    int? noticeRetentionDays,
  }) {
    return Tenant(
      id: id ?? this.id,
      name: name ?? this.name,
      logoUrl: clearLogoUrl ? null : (logoUrl ?? this.logoUrl),
      themeColorHex: themeColorHex ?? this.themeColorHex,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      ownerName: ownerName ?? this.ownerName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      nightEmergencyPhone: nightEmergencyPhone ?? this.nightEmergencyPhone,
      backupHelplinePhone: backupHelplinePhone ?? this.backupHelplinePhone,
      businessLicenseNo: businessLicenseNo ?? this.businessLicenseNo,
      status: status ?? this.status,
      cancellationPolicy: cancellationPolicy ?? this.cancellationPolicy,
      planId: planId ?? this.planId,
      planName: planName ?? this.planName,
      maxBuses: maxBuses ?? this.maxBuses,
      planPriceInr: planPriceInr ?? this.planPriceInr,
      planExpiresAt:
          clearPlanExpiresAt ? null : (planExpiresAt ?? this.planExpiresAt),
      dataRetentionDays: dataRetentionDays ?? this.dataRetentionDays,
      noticeRetentionDays: noticeRetentionDays ?? this.noticeRetentionDays,
    );
  }

  /// Deserializes a [Tenant] from a JSON map.
  factory Tenant.fromJson(Map<String, dynamic> json) {
    final statusVal = json['status'] as String? ??
        ((json['isActive'] as bool? ?? false) ? 'approved' : 'pending');
    final rawPolicy = json['cancellationPolicy'];
    return Tenant(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      logoUrl: json['logoUrl'] as String?,
      themeColorHex: json['themeColorHex'] as String? ?? json['themeColor'] as String? ?? '#2dd4bf',
      isActive: json['isActive'] as bool? ?? (statusVal == 'approved'),
      createdAt: parseDateTime(json['createdAt']) ?? DateTime.now(),
      ownerName: json['ownerName'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      nightEmergencyPhone: json['nightEmergencyPhone'] as String?,
      backupHelplinePhone: json['backupHelplinePhone'] as String?,
      businessLicenseNo: json['businessLicenseNo'] as String?,
      status: statusVal,
      cancellationPolicy: rawPolicy is Map
          ? CancellationPolicy.fromJson(Map<String, dynamic>.from(rawPolicy))
          : const CancellationPolicy(),
      planId: json['planId'] as String? ?? '',
      planName: json['planName'] as String? ?? '',
      maxBuses: (json['maxBuses'] as num?)?.toInt() ?? 0,
      planPriceInr: (json['planPriceInr'] as num?)?.toInt() ?? 0,
      planExpiresAt: parseDateTime(json['planExpiresAt']),
      dataRetentionDays:
          ((json['dataRetentionDays'] as num?)?.toInt() ?? 45).clamp(1, 365),
      noticeRetentionDays:
          ((json['noticeRetentionDays'] as num?)?.toInt() ?? 30).clamp(1, 365),
    );
  }

  /// Serializes a [Tenant] to a JSON map suitable for Firestore and Realtime Database.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (logoUrl != null) 'logoUrl': logoUrl,
      'themeColorHex': themeColorHex,
      'themeColor': themeColorHex, // backward compatibility
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
      if (ownerName != null) 'ownerName': ownerName,
      if (email != null) 'email': email,
      if (phone != null) 'phone': phone,
      if (nightEmergencyPhone != null && nightEmergencyPhone!.isNotEmpty)
        'nightEmergencyPhone': nightEmergencyPhone,
      if (backupHelplinePhone != null && backupHelplinePhone!.isNotEmpty)
        'backupHelplinePhone': backupHelplinePhone,
      if (businessLicenseNo != null) 'businessLicenseNo': businessLicenseNo,
      'status': status,
      if (cancellationPolicy != const CancellationPolicy())
        'cancellationPolicy': cancellationPolicy.toJson(),
      if (planId.isNotEmpty) 'planId': planId,
      if (planName.isNotEmpty) 'planName': planName,
      if (maxBuses > 0) 'maxBuses': maxBuses,
      if (planPriceInr > 0) 'planPriceInr': planPriceInr,
      if (planExpiresAt != null) 'planExpiresAt': planExpiresAt!.toIso8601String(),
      if (dataRetentionDays != 45) 'dataRetentionDays': dataRetentionDays,
      if (noticeRetentionDays != 30) 'noticeRetentionDays': noticeRetentionDays,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Tenant &&
        other.id == id &&
        other.name == name &&
        other.logoUrl == logoUrl &&
        other.themeColorHex == themeColorHex &&
        other.isActive == isActive &&
        other.createdAt == createdAt &&
        other.ownerName == ownerName &&
        other.email == email &&
        other.phone == phone &&
        other.nightEmergencyPhone == nightEmergencyPhone &&
        other.backupHelplinePhone == backupHelplinePhone &&
        other.businessLicenseNo == businessLicenseNo &&
        other.status == status &&
        other.cancellationPolicy == cancellationPolicy &&
        other.planId == planId &&
        other.planName == planName &&
        other.maxBuses == maxBuses &&
        other.planPriceInr == planPriceInr &&
        other.planExpiresAt == planExpiresAt &&
        other.dataRetentionDays == dataRetentionDays &&
        other.noticeRetentionDays == noticeRetentionDays;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      name,
      logoUrl,
      themeColorHex,
      isActive,
      createdAt,
      ownerName,
      email,
      phone,
      nightEmergencyPhone,
      backupHelplinePhone,
      businessLicenseNo,
      status,
      cancellationPolicy,
      planId,
      planName,
      maxBuses,
      planPriceInr,
      planExpiresAt,
      Object.hash(dataRetentionDays, noticeRetentionDays),
    );
  }

  @override
  String toString() {
    return 'Tenant(id: $id, name: $name, logoUrl: $logoUrl, themeColorHex: $themeColorHex, isActive: $isActive, createdAt: $createdAt, ownerName: $ownerName, email: $email, phone: $phone, businessLicenseNo: $businessLicenseNo, status: $status)';
  }
}
