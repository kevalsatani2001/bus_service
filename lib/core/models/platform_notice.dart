import 'package:meta/meta.dart';
import 'utils.dart';

enum NoticeDirection {
  ownerToAgency,
  agencyToOwner;

  String toWire() => this == NoticeDirection.ownerToAgency
      ? 'owner_to_agency'
      : 'agency_to_owner';

  static NoticeDirection fromWire(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized == 'agency_to_owner') {
      return NoticeDirection.agencyToOwner;
    }
    return NoticeDirection.ownerToAgency;
  }
}

enum NoticeCategory {
  announcement,
  billing,
  maintenance,
  urgent,
  bug,
  support;

  static NoticeCategory fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return NoticeCategory.values.firstWhere(
      (e) => e.name == normalized,
      orElse: () => NoticeCategory.announcement,
    );
  }
}

@immutable
class PlatformNotice {
  final String id;
  final NoticeDirection direction;
  final String tenantId; // '__ALL__' or specific agencyId
  final String agencyName;
  final String senderUid;
  final String senderName;
  final String senderRole;
  final NoticeCategory category;
  final String title;
  final String message;
  final bool isRead;
  final bool resolved;
  final DateTime createdAt;

  const PlatformNotice({
    required this.id,
    required this.direction,
    required this.tenantId,
    this.agencyName = '',
    required this.senderUid,
    required this.senderName,
    required this.senderRole,
    this.category = NoticeCategory.announcement,
    required this.title,
    required this.message,
    this.isRead = false,
    this.resolved = false,
    required this.createdAt,
  });

  bool get isBroadcast => tenantId == '__ALL__';

  PlatformNotice copyWith({
    bool? isRead,
    bool? resolved,
  }) {
    return PlatformNotice(
      id: id,
      direction: direction,
      tenantId: tenantId,
      agencyName: agencyName,
      senderUid: senderUid,
      senderName: senderName,
      senderRole: senderRole,
      category: category,
      title: title,
      message: message,
      isRead: isRead ?? this.isRead,
      resolved: resolved ?? this.resolved,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'direction': direction.toWire(),
      'tenantId': tenantId,
      'agencyName': agencyName,
      'senderUid': senderUid,
      'senderName': senderName,
      'senderRole': senderRole,
      'category': category.name,
      'title': title.trim(),
      'message': message.trim(),
      'isRead': isRead,
      'resolved': resolved,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory PlatformNotice.fromJson(Map<String, dynamic> json) {
    return PlatformNotice(
      id: json['id'] as String? ?? '',
      direction: NoticeDirection.fromWire(json['direction'] as String?),
      tenantId: json['tenantId'] as String? ?? '',
      agencyName: json['agencyName'] as String? ?? '',
      senderUid: json['senderUid'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      senderRole: json['senderRole'] as String? ?? '',
      category: NoticeCategory.fromString(json['category'] as String?),
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      isRead: json['isRead'] as bool? ?? false,
      resolved: json['resolved'] as bool? ?? false,
      createdAt: parseDateTime(json['createdAt']) ?? DateTime.now(),
    );
  }
}
