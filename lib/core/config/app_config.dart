/// Global app configuration constants.
class AppConfig {
  AppConfig._();

  /// Native Firestore TTL retention windows (0 Cloud Function reads/cost).
  static const int tripAndTicketRetentionDays = 45;
  static const int noticeAndAlertRetentionDays = 30;

  static DateTime resolveTripExpireAt(
    DateTime referenceDate, {
    int? retentionDays,
  }) {
    final days = (retentionDays ?? tripAndTicketRetentionDays).clamp(1, 365);
    return referenceDate.toUtc().add(Duration(days: days));
  }

  static DateTime resolveTicketExpireAt({
    required DateTime bookedAt,
    DateTime? tripStartTime,
    int? retentionDays,
  }) {
    final days = (retentionDays ?? tripAndTicketRetentionDays).clamp(1, 365);
    final anchor = (tripStartTime != null && tripStartTime.isAfter(bookedAt))
        ? tripStartTime
        : bookedAt;
    return anchor.toUtc().add(Duration(days: days));
  }

  static DateTime resolveNoticeExpireAt(
    DateTime createdAt, {
    int? retentionDays,
  }) {
    final days = (retentionDays ?? noticeAndAlertRetentionDays).clamp(1, 365);
    return createdAt.toUtc().add(Duration(days: days));
  }

  /// Base URL for the standalone HTML passenger tracking page embedded in QR codes.
  static const String trackingBaseUrl =
      'https://yatra-pulse.web.app/track.html';

  /// Builds a public tracking URL for the given ticket ID.
  static String trackingUrl(String ticketId) =>
      '$trackingBaseUrl?ticket=${Uri.encodeComponent(ticketId)}';

  /// Extracts ticket ID from a tracking URL (`?ticket=`, `/track/`, or `/passenger/trip-details/`) or returns null.
  static String? ticketIdFromUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri != null) {
      final queryTicket = uri.queryParameters['ticket'] ??
          uri.queryParameters['t'] ??
          uri.queryParameters['id'];
      if (queryTicket != null && queryTicket.trim().isNotEmpty) {
        return queryTicket.trim();
      }
    }

    if (trimmed.contains('/track/')) {
      final id = trimmed.split('/track/').last.split('?').first.split('#').first.trim();
      return id.isNotEmpty ? id : null;
    }
    if (trimmed.contains('/passenger/trip-details/')) {
      final id = trimmed.split('/passenger/trip-details/').last.split('?').first.trim();
      return id.isNotEmpty ? id : null;
    }
    return null;
  }
}
