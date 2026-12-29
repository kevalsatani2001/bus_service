import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';

enum StopAlertKind { pickup, drop }

class CrewStopSeatTarget {
  final Ticket ticket;
  final String seat;
  final String passengerName;
  final String passengerPhone;

  const CrewStopSeatTarget({
    required this.ticket,
    required this.seat,
    required this.passengerName,
    required this.passengerPhone,
  });

  Map<String, dynamic> toJson() => {
        'ticketId': ticket.id,
        'seat': seat,
        'name': passengerName,
        'phone': passengerPhone,
      };
}

class CrewStopAlert {
  final String key;
  final String tripId;
  final StopAlertKind kind;
  final String stopName;
  final double distanceMeters;
  final List<CrewStopSeatTarget> targets;
  final String title;
  final String body;

  const CrewStopAlert({
    required this.key,
    required this.tripId,
    required this.kind,
    required this.stopName,
    required this.distanceMeters,
    required this.targets,
    required this.title,
    required this.body,
  });

  String toPayloadJson() => jsonEncode({
        'key': key,
        'tripId': tripId,
        'kind': kind.name,
        'stopName': stopName,
        'title': title,
        'body': body,
        'targets': targets.map((t) => t.toJson()).toList(),
      });

  static CrewStopAlert? fromPayloadJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final tripId = map['tripId'] as String? ?? '';
      final stopName = map['stopName'] as String? ?? '';
      if (tripId.isEmpty) return null;
      final kind = (map['kind'] as String?) == 'drop'
          ? StopAlertKind.drop
          : StopAlertKind.pickup;
      final rawTargets = map['targets'] as List? ?? const [];
      final targets = rawTargets.whereType<Map>().map((m) {
        final seat = m['seat']?.toString() ?? '';
        final ticketId = m['ticketId']?.toString() ?? '';
        final name = m['name']?.toString() ?? '';
        final phone = m['phone']?.toString() ?? '';
        return CrewStopSeatTarget(
          ticket: Ticket(
            id: ticketId,
            tenantId: '',
            tripId: tripId,
            passengerName: name,
            passengerPhone: phone,
            seatNumber: seat,
            qrHash: ticketId,
            isScanned: kind == StopAlertKind.drop,
            bookedAt: DateTime.now(),
          ),
          seat: seat,
          passengerName: name,
          passengerPhone: phone,
        );
      }).toList();
      return CrewStopAlert(
        key: map['key'] as String? ?? '${kind.name}:$tripId:$stopName',
        tripId: tripId,
        kind: kind,
        stopName: stopName,
        distanceMeters: 0,
        targets: targets,
        title: map['title'] as String? ?? stopName,
        body: map['body'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Pure local proximity engine + multi-platform system notification dispatcher
/// for Driver & Conductor Pickup and Drop alerts.
///
/// Works 100% locally using GPS fixes and cached trip memo/route stops:
/// zero Firebase Cloud Functions, zero FCM server, zero extra DB reads/writes.
class CrewStopAlertService {
  CrewStopAlertService._();
  static final CrewStopAlertService instance = CrewStopAlertService._();

  static const String _droppedPrefsKey = 'yp_crew_dropped_seats_v1';
  static const String _notifiedPrefsKey = 'yp_crew_notified_stops_v1';
  static const String _androidChannelId = 'crew_stop_alerts_v1';
  static const String _androidSosChannelId = 'sos_emergency_alerts_v1';
  static const String _androidNoticesChannelId = 'platform_notices_v1';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Live foreground/desktop banner state listened to by the root app overlay.
  final ValueNotifier<CrewStopAlert?> activeAlertNotifier =
      ValueNotifier<CrewStopAlert?>(null);

  /// Fires whenever user taps a local system notification to navigate to Memo.
  void Function(CrewStopAlert alert)? onNotificationTapped;

  /// Fires whenever user taps a local SOS emergency notification.
  void Function(String payload)? onSosNotificationTapped;

  /// Fires whenever user taps a local Owner <-> Agency notice notification.
  void Function(String payload)? onNoticeNotificationTapped;

  CrewStopAlert? _pendingLaunchAlert;
  bool _initialized = false;
  bool _stateLoaded = false;

  final Set<String> _droppedSeatKeys = {};
  final Set<String> _notifiedStopKeys = {};

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> _ensureLocalStateLoaded() async {
    if (_stateLoaded) return;
    _stateLoaded = true;
    if (_isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final dropped = prefs.getStringList(_droppedPrefsKey) ?? const [];
      final notified = prefs.getStringList(_notifiedPrefsKey) ?? const [];
      _droppedSeatKeys.addAll(dropped);
      _notifiedStopKeys.addAll(notified);
    } catch (_) {}
  }

  Future<void> _persistLocalState() async {
    if (_isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_droppedPrefsKey, _droppedSeatKeys.toList());
      await prefs.setStringList(_notifiedPrefsKey, _notifiedStopKeys.toList());
    } catch (_) {}
  }

  static String _dropKey(String tripId, String ticketId, String seat) =>
      '$tripId|$ticketId|${seat.trim()}';

  bool isSeatDropped(String tripId, String ticketId, String seat) =>
      _droppedSeatKeys.contains(_dropKey(tripId, ticketId, seat));

  Future<void> setSeatDropped(
    String tripId,
    String ticketId,
    String seat, {
    bool dropped = true,
  }) async {
    await _ensureLocalStateLoaded();
    final key = _dropKey(tripId, ticketId, seat);
    if (dropped) {
      _droppedSeatKeys.add(key);
    } else {
      _droppedSeatKeys.remove(key);
    }
    await _persistLocalState();
    // Dismiss active alert if all targets on it were handled
    final current = activeAlertNotifier.value;
    if (current != null &&
        current.tripId == tripId &&
        current.kind == StopAlertKind.drop) {
      final anyRemaining = current.targets.any(
        (t) => !isSeatDropped(tripId, t.ticket.id, t.seat),
      );
      if (!anyRemaining) {
        activeAlertNotifier.value = null;
      }
    }
  }

  /// Clears active crew banner on logout without deleting persisted trip history.
  void resetOnLogout() {
    activeAlertNotifier.value = null;
    _pendingLaunchAlert = null;
  }

  Future<void> clearTripAlertHistory(String tripId) async {
    await _ensureLocalStateLoaded();
    _notifiedStopKeys.removeWhere((k) => k.contains(':$tripId:'));
    _droppedSeatKeys.removeWhere((k) => k.startsWith('$tripId|'));
    await _persistLocalState();
    if (activeAlertNotifier.value?.tripId == tripId) {
      activeAlertNotifier.value = null;
    }
  }

  InitializationSettings _buildInitSettings() {
    return const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
      linux: LinuxInitializationSettings(
        defaultActionName: 'Open Yatra Crew',
      ),
      windows: WindowsInitializationSettings(
        appName: 'Yatra Pulse',
        appUserModelId: 'com.smarttravel.saas.YatraPulse',
        guid: 'd49b0314-ee7a-4626-bf79-97cdb8a991bb',
      ),
    );
  }

  /// Initializes system notifications across all supported platforms and
  /// captures cold-launch notification payloads when the app was killed.
  Future<void> initialize({
    void Function(CrewStopAlert alert)? onTap,
    bool requestPermissions = true,
  }) async {
    if (onTap != null) onNotificationTapped = onTap;
    await _ensureLocalStateLoaded();
    if (_initialized || _isTesting) return;
    _initialized = true;

    try {
      await _plugin.initialize(
        settings: _buildInitSettings(),
        onDidReceiveNotificationResponse: (response) {
          final rawPayload = response.payload;
          if (rawPayload != null && rawPayload.startsWith('sos:')) {
            onSosNotificationTapped?.call(rawPayload);
            return;
          }
          if (rawPayload != null && rawPayload.startsWith('notice:')) {
            onNoticeNotificationTapped?.call(rawPayload);
            return;
          }
          final parsed = CrewStopAlert.fromPayloadJson(rawPayload);
          if (parsed != null) {
            activeAlertNotifier.value = parsed;
            onNotificationTapped?.call(parsed);
          }
        },
      );

      if (requestPermissions && !kIsWeb) {
        if (defaultTargetPlatform == TargetPlatform.android) {
          await _plugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission();
        } else if (defaultTargetPlatform == TargetPlatform.iOS) {
          await _plugin
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, badge: true, sound: true);
        } else if (defaultTargetPlatform == TargetPlatform.macOS) {
          await _plugin
              .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, badge: true, sound: true);
        }
      }

      // Handle cold start when user tapped notification while app was killed
      if (!kIsWeb) {
        final launchDetails = await _plugin.getNotificationAppLaunchDetails();
        if (launchDetails?.didNotificationLaunchApp == true) {
          final parsed = CrewStopAlert.fromPayloadJson(
            launchDetails?.notificationResponse?.payload,
          );
          if (parsed != null) {
            _pendingLaunchAlert = parsed;
            activeAlertNotifier.value = parsed;
          }
        }
      }
    } catch (_) {
      // Never block boot on unsupported desktop/browser environments
    }
  }

  /// Lightweight initializer safe inside the Android/iOS background isolate.
  Future<void> initializeForBackgroundIsolate() async {
    await initialize(requestPermissions: false);
  }

  CrewStopAlert? consumePendingLaunchAlert() {
    final pending = _pendingLaunchAlert;
    _pendingLaunchAlert = null;
    return pending;
  }

  void dismissBanner() {
    activeAlertNotifier.value = null;
  }

  /// Matches a stop label (English, Gujarati, or phonetic) onto a [RouteStop].
  static RouteStop? matchRouteStop(BusRoute? route, String label) {
    if (route == null || route.stops.isEmpty) return null;
    final clean = label.trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final s in route.stops) {
      if (s.name.trim().toLowerCase() == clean ||
          s.nameGuj.trim().toLowerCase() == clean) {
        return s;
      }
    }
    final targetKey = RouteDiscoveryService.phoneticKey(clean);
    if (targetKey.isEmpty) return null;
    for (final s in route.stops) {
      if (RouteDiscoveryService.phoneticKey(s.name) == targetKey ||
          RouteDiscoveryService.phoneticKey(s.nameGuj) == targetKey) {
        return s;
      }
    }
    return null;
  }

  static String localizedStopLabel(RouteStop stop, AppLanguage language) {
    return AutoTranslateService.stopLabelSync(stop, language);
  }

  /// Pure proximity evaluation shared by runtime GPS tracking and unit tests.
  static CrewStopAlert? evaluateNearestStopAlert({
    required String tripId,
    required BusRoute route,
    required List<Ticket> tickets,
    required double busLat,
    required double busLng,
    required Set<String> droppedSeatKeys,
    required Set<String> alreadyNotifiedKeys,
    required AppL10n l10n,
    double pickupRadiusMeters = 1800.0,
    double dropRadiusMeters = 2000.0,
  }) {
    final activeTickets = tickets.where((t) => !t.isCancelled).toList();
    if (activeTickets.isEmpty || route.stops.isEmpty) return null;

    final pickupByStopId = <String, List<CrewStopSeatTarget>>{};
    final dropByStopId = <String, List<CrewStopSeatTarget>>{};
    final stopById = <String, RouteStop>{};

    for (final t in activeTickets) {
      for (final seat in t.seatList) {
        final target = CrewStopSeatTarget(
          ticket: t,
          seat: seat,
          passengerName: t.passengerName,
          passengerPhone: t.passengerPhone,
        );

        if (!t.isSeatPicked(seat)) {
          final bStop = matchRouteStop(route, t.boardingForSeat(seat));
          if (bStop != null) {
            stopById[bStop.id] = bStop;
            (pickupByStopId[bStop.id] ??= []).add(target);
          }
        } else if (!droppedSeatKeys.contains(_dropKey(tripId, t.id, seat))) {
          final dStop = matchRouteStop(route, t.dropForSeat(seat));
          if (dStop != null) {
            stopById[dStop.id] = dStop;
            (dropByStopId[dStop.id] ??= []).add(target);
          }
        }
      }
    }

    CrewStopAlert? best;

    void consider({
      required StopAlertKind kind,
      required String stopId,
      required List<CrewStopSeatTarget> targets,
      required double radiusMeters,
    }) {
      final key = '${kind.name}:$tripId:$stopId';
      if (alreadyNotifiedKeys.contains(key)) return;
      final stop = stopById[stopId];
      if (stop == null) return;

      final distMeters = Geolocator.distanceBetween(
        busLat,
        busLng,
        stop.latitude,
        stop.longitude,
      );
      if (distMeters > radiusMeters) return;

      if (best != null && distMeters >= best!.distanceMeters) return;

      final stopLabel = localizedStopLabel(stop, l10n.language);
      final summaryItems = targets
          .map((e) => l10n.seatAndNameChip(e.seat, e.passengerName))
          .join(', ');

      best = CrewStopAlert(
        key: key,
        tripId: tripId,
        kind: kind,
        stopName: stopLabel,
        distanceMeters: distMeters,
        targets: targets,
        title: kind == StopAlertKind.pickup
            ? l10n.pickupAlertTitle(stopLabel)
            : l10n.dropAlertTitle(stopLabel),
        body: kind == StopAlertKind.pickup
            ? l10n.pickupAlertSummary(targets.length, summaryItems)
            : l10n.dropAlertSummary(targets.length, summaryItems),
      );
    }

    for (final entry in dropByStopId.entries) {
      consider(
        kind: StopAlertKind.drop,
        stopId: entry.key,
        targets: entry.value,
        radiusMeters: dropRadiusMeters,
      );
    }
    for (final entry in pickupByStopId.entries) {
      consider(
        kind: StopAlertKind.pickup,
        stopId: entry.key,
        targets: entry.value,
        radiusMeters: pickupRadiusMeters,
      );
    }

    return best;
  }

  /// Evaluates nearby Pickup/Drop stops during live GPS tracking using zero-cost
  /// cached Trip + Route + Ticket manifest data and triggers system + UI alerts.
  Future<CrewStopAlert?> checkProximityAndNotify({
    required String tripId,
    required double lat,
    required double lng,
    AppLanguage? language,
  }) async {
    await _ensureLocalStateLoaded();
    final fs = FirestoreService.instance;
    final trip = await fs.getTrip(tripId);
    if (trip == null || trip.routeId.isEmpty) return null;

    final route = await fs.getRoute(trip.routeId);
    if (route == null || route.stops.isEmpty) return null;

    final tickets = await fs.getTicketsForTrip(
      tripId,
      tenantId: trip.tenantId,
    );
    if (tickets.isEmpty) return null;

    final l10n = AppL10n(language ?? AppL10n.currentLanguage);
    final alert = evaluateNearestStopAlert(
      tripId: tripId,
      route: route,
      tickets: tickets,
      busLat: lat,
      busLng: lng,
      droppedSeatKeys: _droppedSeatKeys,
      alreadyNotifiedKeys: _notifiedStopKeys,
      l10n: l10n,
    );
    if (alert == null) return null;

    _notifiedStopKeys.add(alert.key);
    await _persistLocalState();
    await triggerStopNotification(alert);
    return alert;
  }

  /// Triggers a rich platform notification + updates the foreground alert banner.
  Future<void> triggerStopNotification(CrewStopAlert alert) async {
    activeAlertNotifier.value = alert;
    if (_isTesting) return;

    try {
      final accentColor = alert.kind == StopAlertKind.drop
          ? const Color(0xFFEA580C)
          : const Color(0xFF10B981);

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannelId,
          'Crew Pickup & Drop Alerts',
          channelDescription:
              'Local GPS proximity alerts for Driver & Conductor boarding and drop-off stops',
          importance: Importance.max,
          priority: Priority.high,
          color: accentColor,
          playSound: true,
          enableVibration: true,
          category: AndroidNotificationCategory.navigation,
          styleInformation: BigTextStyleInformation(
            alert.body,
            contentTitle: alert.title,
            summaryText: alert.kind == StopAlertKind.drop ? 'Drop Alert' : 'Pickup Alert',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        macOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        windows: const WindowsNotificationDetails(),
        linux: const LinuxNotificationDetails(),
      );

      final notificationId = alert.key.hashCode & 0x7FFFFFFF;
      await _plugin.show(
        id: notificationId,
        title: alert.title,
        body: alert.body,
        notificationDetails: details,
        payload: alert.toPayloadJson(),
      );
    } catch (_) {
      // Foreground banner remains active on platforms where OS toast isn't shown
    }
  }

  /// Displays a high-priority OS notification for Highway SOS alerts on supported platforms.
  Future<void> showSosLocalNotification({
    required String alertId,
    required String title,
    required String body,
  }) async {
    if (_isTesting) return;
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _androidSosChannelId,
          'Highway SOS Emergency Alerts',
          channelDescription:
              'Critical 24x7 red alarm alerts when a bus triggers highway SOS',
          importance: Importance.max,
          priority: Priority.max,
          color: const Color(0xFFDC2626),
          playSound: true,
          enableVibration: true,
          fullScreenIntent: true,
          category: AndroidNotificationCategory.alarm,
          styleInformation: BigTextStyleInformation(
            body,
            contentTitle: title,
            summaryText: 'URGENT BUS SOS',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.critical,
        ),
        macOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.critical,
        ),
        windows: const WindowsNotificationDetails(),
        linux: const LinuxNotificationDetails(),
      );
      await _plugin.show(
        id: (alertId.hashCode & 0x7FFFFFFF) ^ 0x505,
        title: title,
        body: body,
        notificationDetails: details,
        payload: 'sos:$alertId',
      );
    } catch (_) {}
  }

  /// Displays a standard OS notification for Owner <-> Agency announcements & support tickets.
  Future<void> showNoticeLocalNotification({
    required String noticeId,
    required String title,
    required String body,
  }) async {
    if (_isTesting) return;
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _androidNoticesChannelId,
          'Platform Notices & Support Alerts',
          channelDescription: 'Two-way announcements and issue alerts between App Owner and Agencies',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          styleInformation: BigTextStyleInformation(body, contentTitle: title),
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
        macOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
        windows: const WindowsNotificationDetails(),
        linux: const LinuxNotificationDetails(),
      );
      await _plugin.show(
        id: (noticeId.hashCode & 0x7FFFFFFF) ^ 0x4E54,
        title: title,
        body: body,
        notificationDetails: details,
        payload: 'notice:$noticeId',
      );
    } catch (_) {}
  }
}
