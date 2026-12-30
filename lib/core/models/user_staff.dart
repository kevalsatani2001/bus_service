import 'package:meta/meta.dart';
import 'utils.dart';

enum UserRole {
  driver,
  conductor,
  branch,
  agent,
  subAdmin,
  admin;

  /// Parses a string into a [UserRole], defaulting to [UserRole.agent] if unmatched.
  static UserRole fromString(String value) {
    final normalized = value.toLowerCase().trim();
    if (normalized == 'sub_admin' || normalized == 'subadmin') {
      return UserRole.subAdmin;
    }
    if (normalized == 'branch' ||
        normalized == 'sub_office' ||
        normalized == 'peta_office' ||
        normalized == 'counter') {
      return UserRole.branch;
    }
    return UserRole.values.firstWhere(
      (e) => e.name.toLowerCase() == normalized,
      orElse: () => UserRole.agent,
    );
  }

  /// Serializes the role to its string representation.
  String toJson() => name;
}

@immutable
class UserStaff {
  final String uid;
  final String name;
  final String phone;
  final UserRole role;
  final String tenantId;

  // New fields for Driver Registration
  final String? email;
  final String? licenseNumber;
  final String? vehicleDetails;
  final String? status; // 'pending', 'approved'
  final DateTime? licenseExpiresAt;

  // Branch / Peta Office metadata (for UserRole.branch)
  final String? branchName;
  final String? branchCity;
  final double commissionPercent; // Assigned by Main Office ONLY
  final double charterCommissionPercent; // Full bus tour charter commission % (Main Office ONLY)

  const UserStaff({
    required this.uid,
    required this.name,
    required this.phone,
    required this.role,
    required this.tenantId,
    this.email,
    this.licenseNumber,
    this.vehicleDetails,
    this.status = 'approved',
    this.licenseExpiresAt,
    this.branchName,
    this.branchCity,
    this.commissionPercent = 0.0,
    this.charterCommissionPercent = 0.0,
  });

  bool isLicenseExpired({DateTime? now}) =>
      licenseExpiresAt != null &&
      licenseExpiresAt!.isBefore(now ?? DateTime.now());

  bool isLicenseExpiringSoon({int withinDays = 15, DateTime? now}) {
    if (licenseExpiresAt == null) return false;
    final ref = now ?? DateTime.now();
    return !licenseExpiresAt!.isAfter(ref.add(Duration(days: withinDays)));
  }

  /// Returns a new [UserStaff] instance with optionally modified fields.
  UserStaff copyWith({
    String? uid,
    String? name,
    String? phone,
    UserRole? role,
    String? tenantId,
    String? email,
    String? licenseNumber,
    String? vehicleDetails,
    String? status,
    DateTime? licenseExpiresAt,
    bool clearLicenseExpiresAt = false,
    String? branchName,
    String? branchCity,
    double? commissionPercent,
    double? charterCommissionPercent,
  }) {
    return UserStaff(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      tenantId: tenantId ?? this.tenantId,
      email: email ?? this.email,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      vehicleDetails: vehicleDetails ?? this.vehicleDetails,
      status: status ?? this.status,
      licenseExpiresAt: clearLicenseExpiresAt
          ? null
          : (licenseExpiresAt ?? this.licenseExpiresAt),
      branchName: branchName ?? this.branchName,
      branchCity: branchCity ?? this.branchCity,
      commissionPercent: commissionPercent ?? this.commissionPercent,
      charterCommissionPercent:
          charterCommissionPercent ?? this.charterCommissionPercent,
    );
  }

  /// Deserializes a [UserStaff] from a JSON map.
  factory UserStaff.fromJson(Map<String, dynamic> json) {
    return UserStaff(
      uid: json['uid'] as String? ?? '',
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      role: UserRole.fromString(json['role'] as String? ?? ''),
      tenantId: json['tenantId'] as String? ?? '',
      email: json['email'] as String?,
      licenseNumber: json['licenseNumber'] as String?,
      vehicleDetails: json['vehicleDetails'] as String?,
      status: json['status'] as String? ?? 'approved',
      licenseExpiresAt: parseDateTime(json['licenseExpiresAt']),
      branchName: json['branchName'] as String?,
      branchCity: json['branchCity'] as String?,
      commissionPercent: (json['commissionPercent'] as num?)?.toDouble() ?? 0.0,
      charterCommissionPercent:
          (json['charterCommissionPercent'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Serializes a [UserStaff] to a JSON map suitable for Firestore and Realtime Database.
  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'name': name,
      'phone': phone,
      'role': role.toJson(),
      'tenantId': tenantId,
      if (email != null) 'email': email,
      if (licenseNumber != null) 'licenseNumber': licenseNumber,
      if (vehicleDetails != null) 'vehicleDetails': vehicleDetails,
      if (status != null) 'status': status,
      if (licenseExpiresAt != null)
        'licenseExpiresAt': licenseExpiresAt!.toIso8601String(),
      if (branchName != null && branchName!.trim().isNotEmpty)
        'branchName': branchName,
      if (branchCity != null && branchCity!.trim().isNotEmpty)
        'branchCity': branchCity,
      if (commissionPercent > 0) 'commissionPercent': commissionPercent,
      if (charterCommissionPercent > 0)
        'charterCommissionPercent': charterCommissionPercent,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserStaff &&
        other.uid == uid &&
        other.name == name &&
        other.phone == phone &&
        other.role == role &&
        other.tenantId == tenantId &&
        other.email == email &&
        other.licenseNumber == licenseNumber &&
        other.vehicleDetails == vehicleDetails &&
        other.status == status &&
        other.branchName == branchName &&
        other.branchCity == branchCity &&
        other.commissionPercent == commissionPercent &&
        other.charterCommissionPercent == charterCommissionPercent;
  }

  @override
  int get hashCode {
    return Object.hash(
      uid,
      name,
      phone,
      role,
      tenantId,
      email,
      licenseNumber,
      vehicleDetails,
      status,
      branchName,
      branchCity,
      commissionPercent,
      charterCommissionPercent,
    );
  }

  @override
  String toString() {
    return 'UserStaff(uid: $uid, name: $name, phone: $phone, role: $role, tenantId: $tenantId, email: $email, licenseNumber: $licenseNumber, vehicleDetails: $vehicleDetails, status: $status)';
  }
}
