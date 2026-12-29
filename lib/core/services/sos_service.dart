import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show SystemSound, SystemSoundType;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';

/// Top-level background FCM handler for Android/iOS when app is closed or backgrounded.
@pragma('vm:entry-point')
Future<void> yatraPulseFcmBackgroundHandler(RemoteMessage message) async {
  // System tray notification is rendered directly by FCM from the Cloud Function payload.
}

/// Manages Highway SOS emergency alerts, Night SOS Watch mode, and
/// quota-minimal FCM token synchronization across `bus-service` Firestore + RTDB.
class SosService {
  SosService._();
  static final SosService instance = SosService._();

  static const String _nightWatchPrefsPrefix = 'yp_night_sos_watch_v1_';
  static const String _fcmSyncPrefsPrefix = 'yp_fcm_sync_v1_';
  static const String _topicsPrefsKey = 'yp_fcm_topics_v1';
  static const Duration _fcmRefreshInterval = Duration(days: 7);

  final ValueNotifier<List<SosAlert>> activeAlertsNotifier =
      ValueNotifier<List<SosAlert>>(const []);
  final ValueNotifier<bool> nightWatchEnabledNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<bool> alarmMutedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> tenantSuspendedNotifier = ValueNotifier<bool>(false);

  StreamSubscription<DatabaseEvent>? _rtdbSub;
  StreamSubscription<DatabaseEvent>? _tenantStatusSub;
  StreamSubscription<RemoteMessage>? _fcmForegroundSub;
  StreamSubscription<String>? _tokenRefreshSub;
  Timer? _alarmBeepTimer;
  String? _listeningKey;
  String? _watchedTenantId;
  String? _activeFcmToken;
  final Set<String> _subscribedTopics = {};
  final Set<String> _notifiedAlertIds = {};
  final List<SosAlert> _memoryAlerts = [];

  @visibleForTesting
  Set<String> get activeTopicsForTest => Set.unmodifiable(_subscribedTopics);

  /// Isolated `bus_service_*` FCM topics for native mobile notifications (never collides with other apps).
  static List<String> topicsForSession(AuthUserSession session) {
    if (session.role == UserRole.admin || session.role == UserRole.subAdmin) {
      return const ['bus_service_owner_alerts'];
    }
    if (session.role == UserRole.agent && session.tenantId.trim().isNotEmpty) {
      final safeTenant = session.tenantId
          .trim()
          .replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
      return ['bus_service_agency_$safeTenant', 'bus_service_notices_all'];
    }
    return const [];
  }

  bool get _supportsFcmTopics =>
      !kIsWeb &&
      !_isTesting &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool get _supportsFcm {
    if (_isTesting) return false;
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  String _platformLabel() {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform.name;
  }

  String _tokenDocId(String uid, String token) {
    final digest = sha256.convert(utf8.encode('$uid|$token')).toString();
    return '${uid}_${digest.substring(0, 20)}';
  }

  /// Loads persisted Night SOS Watch toggle for the signed-in user.
  Future<bool> loadNightWatchPreference(String uid) async {
    if (_isTesting || uid.isEmpty) return nightWatchEnabledNotifier.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('$_nightWatchPrefsPrefix$uid') ?? false;
      nightWatchEnabledNotifier.value = enabled;
      return enabled;
    } catch (_) {
      return false;
    }
  }

  Future<void> setNightWatchEnabled(
    AuthUserSession session, {
    required bool enabled,
  }) async {
    nightWatchEnabledNotifier.value = enabled;
    if (enabled) {
      alarmMutedNotifier.value = false;
    } else {
      _stopAlarmBeep();
    }
    if (!_isTesting && session.uid.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('$_nightWatchPrefsPrefix${session.uid}', enabled);
      } catch (_) {}
    }

    if (session.role == UserRole.admin || session.role == UserRole.subAdmin) {
      if (enabled) {
        startListeningForSession(session, includeOwnerWatch: true);
      } else {
        stopListening();
      }
    } else if (session.role == UserRole.agent) {
      if (enabled) {
        await registerFcmTokenIfNeeded(session, forcePrompt: true);
      }
      _syncAlarmBeepState();
    }
  }

  void muteActiveAlarm() {
    alarmMutedNotifier.value = true;
    _stopAlarmBeep();
  }

  /// Registers/syncs the device FCM push token for Agency / Owner / SubAdmin ONLY,
  /// deduplicating via SharedPreferences so normal app opens consume 0 Firestore writes.
  Future<void> registerFcmTokenIfNeeded(
    AuthUserSession session, {
    bool forcePrompt = false,
  }) async {
    if (!_supportsFcm) return;
    final canReceiveSos = session.role == UserRole.agent ||
        session.role == UserRole.admin ||
        session.role == UserRole.subAdmin;
    if (!canReceiveSos) return;

    final targetScope = (session.role == UserRole.admin ||
            session.role == UserRole.subAdmin)
        ? '__OWNER__'
        : session.tenantId.trim();
    if (targetScope.isEmpty) return;

    try {
      final messaging = FirebaseMessaging.instance;
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(yatraPulseFcmBackgroundHandler);
      }

      if (forcePrompt || !kIsWeb) {
        final settings = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          criticalAlert: true,
        );
        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          return;
        }
      }

      final token = await messaging.getToken();
      if (token == null || token.trim().length <= 10) return;

      _activeFcmToken = token.trim();
      await _writeTokenIfChanged(
        session: session,
        targetScope: targetScope,
        token: _activeFcmToken!,
      );
      await _syncFcmTopicsForSession(session);

      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        if (newToken.trim().length > 10) {
          unawaited(_writeTokenIfChanged(
            session: session,
            targetScope: targetScope,
            token: newToken.trim(),
            forceWrite: true,
          ));
        }
      });

      _fcmForegroundSub?.cancel();
      _fcmForegroundSub = FirebaseMessaging.onMessage.listen((msg) {
        _handleForegroundMessageData(
          msg.data,
          title: msg.notification?.title,
          body: msg.notification?.body,
        );
      });
    } catch (_) {
      // Never block auth or dashboard if browser blocks push permission or VAPID unavailable
    }
  }

  /// Exposes foreground FCM routing for unit tests.
  @visibleForTesting
  void handleForegroundFcmForTest(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) =>
      _handleForegroundMessageData(data, title: title, body: body);

  void _handleForegroundMessageData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    final kind = data['kind']?.toString() ?? '';
    if (kind == 'notice_alert') {
      final noticeId = data['noticeId']?.toString() ??
          'fcm_notice_${DateTime.now().millisecondsSinceEpoch}';
      final senderUid = data['senderUid']?.toString() ?? '';
      unawaited(
        NoticeService.instance.presentNotificationOnce(
          noticeId: noticeId,
          title: (title ?? '').trim(),
          body: (body ?? '').trim(),
          senderUid: senderUid,
        ),
      );
      return;
    }

    final alertId = data['alertId']?.toString() ??
        'fcm_${DateTime.now().millisecondsSinceEpoch}';
    if (_notifiedAlertIds.contains(alertId)) return;
    _notifiedAlertIds.add(alertId);
    unawaited(
      CrewStopAlertService.instance.showSosLocalNotification(
        alertId: alertId,
        title: title ?? AppL10n.current.sosAlarmHeader,
        body: body ?? '',
      ),
    );
  }

  Future<void> _writeTokenIfChanged({
    required AuthUserSession session,
    required String targetScope,
    required String token,
    bool forceWrite = false,
  }) async {
    final prefsKey = '$_fcmSyncPrefsPrefix${session.uid}';
    String? previousToken;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(prefsKey);
      if (cached != null) {
        final parsed = jsonDecode(cached) as Map<String, dynamic>;
        previousToken = parsed['token'] as String?;
        final lastScope = parsed['scope'] as String?;
        final syncedAtMs = (parsed['ts'] as num?)?.toInt() ?? 0;
        final age = DateTime.now().millisecondsSinceEpoch - syncedAtMs;
        if (!forceWrite &&
            previousToken == token &&
            lastScope == targetScope &&
            age < _fcmRefreshInterval.inMilliseconds) {
          return; // 0 Firestore writes!
        }
      }
    } catch (_) {}

    try {
      final db = FirestoreService.database;
      final docId = _tokenDocId(session.uid, token);
      await db.collection('fcmTokens').doc(docId).set({
        'token': token,
        'uid': session.uid,
        'role': session.role.name,
        'tenantId': targetScope,
        'platform': _platformLabel(),
        'updatedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));

      if (previousToken != null &&
          previousToken.isNotEmpty &&
          previousToken != token) {
        try {
          await db
              .collection('fcmTokens')
              .doc(_tokenDocId(session.uid, previousToken))
              .delete();
        } catch (_) {}
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({
          'token': token,
          'scope': targetScope,
          'ts': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  Future<void> _syncFcmTopicsForSession(AuthUserSession session) async {
    final desired = topicsForSession(session).toSet();
    final stale = _subscribedTopics.difference(desired).toList();
    for (final topic in stale) {
      if (_supportsFcmTopics) {
        try {
          await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
        } catch (_) {}
      }
      _subscribedTopics.remove(topic);
    }
    for (final topic in desired) {
      if (_subscribedTopics.contains(topic)) continue;
      if (_supportsFcmTopics) {
        try {
          await FirebaseMessaging.instance.subscribeToTopic(topic);
        } catch (_) {}
      }
      _subscribedTopics.add(topic);
    }
    if (!_isTesting) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(_topicsPrefsKey, _subscribedTopics.toList());
      } catch (_) {}
    }
  }

  /// Completely unregisters push delivery on logout:
  /// 1) Unsubscribes all FCM topics (Android/iOS/macOS)
  /// 2) Deletes the Firestore `fcmTokens` doc while still authenticated
  /// 3) Deletes the local FCM instance token and clears cached token prefs
  /// 4) Stops all RTDB alert/suspension listeners & resets live alerts
  Future<void> unregisterPushOnLogout(AuthUserSession? session) async {
    stopListening();
    _memoryAlerts.clear();
    _notifiedAlertIds.clear();
    nightWatchEnabledNotifier.value = false;
    alarmMutedNotifier.value = false;

    final topicsToClear = <String>{
      ..._subscribedTopics,
      if (session != null) ...topicsForSession(session),
    };
    if (!_isTesting) {
      try {
        final prefs = await SharedPreferences.getInstance();
        topicsToClear.addAll(prefs.getStringList(_topicsPrefsKey) ?? const []);
        await prefs.remove(_topicsPrefsKey);
      } catch (_) {}
    }
    for (final topic in topicsToClear) {
      if (_supportsFcmTopics) {
        try {
          await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
        } catch (_) {}
      }
    }
    _subscribedTopics.clear();

    if (_isTesting) {
      _activeFcmToken = null;
      return;
    }

    String? tokenToRemove = _activeFcmToken;
    _activeFcmToken = null;
    if (session != null) {
      final prefsKey = '$_fcmSyncPrefsPrefix${session.uid}';
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString(prefsKey);
        if (cached != null) {
          final parsed = jsonDecode(cached) as Map<String, dynamic>;
          tokenToRemove ??= parsed['token'] as String?;
        }
        await prefs.remove(prefsKey);
      } catch (_) {}

      if (tokenToRemove != null && tokenToRemove.trim().length > 10) {
        try {
          final docId = _tokenDocId(session.uid, tokenToRemove.trim());
          await FirestoreService.database
              .collection('fcmTokens')
              .doc(docId)
              .delete();
        } catch (_) {}
      }
    }

    if (_supportsFcm) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
    }
  }

  /// Starts lightweight RTDB SOS stream:
  /// - Agencies listen ONLY to `sosAlerts/{tenantId}` (0 reads for other agencies).
  /// - Owners listen to `sosAlerts` ONLY when Night SOS Watch Mode is toggled ON.
  void startListeningForSession(
    AuthUserSession session, {
    bool includeOwnerWatch = false,
  }) {
    if (_isTesting) return;

    final String key;
    final DatabaseReference ref;
    if (session.role == UserRole.agent && session.tenantId.isNotEmpty) {
      key = 'tenant:${session.tenantId}';
      ref = FirebaseDatabase.instance.ref('sosAlerts/${session.tenantId}');
    } else if ((session.role == UserRole.admin ||
            session.role == UserRole.subAdmin) &&
        includeOwnerWatch) {
      key = 'owner:all';
      ref = FirebaseDatabase.instance.ref('sosAlerts');
    } else {
      stopListening();
      return;
    }

    if (_listeningKey == key && _rtdbSub != null) return;
    _rtdbSub?.cancel();
    _listeningKey = key;

    try {
      _rtdbSub = ref.onValue.listen((event) {
        final raw = event.snapshot.value;
        final List<SosAlert> parsed = [];
        if (raw is Map) {
          if (key.startsWith('tenant:')) {
            for (final entry in raw.values) {
              if (entry is Map) {
                final alert = SosAlert.fromJson(Map<String, dynamic>.from(entry));
                if (alert.isLiveAlert) parsed.add(alert);
              }
            }
          } else {
            // Owner watch spans sosAlerts/{tenantId}/{tripId}
            for (final tenantMap in raw.values) {
              if (tenantMap is Map) {
                for (final entry in tenantMap.values) {
                  if (entry is Map) {
                    final alert =
                        SosAlert.fromJson(Map<String, dynamic>.from(entry));
                    if (alert.isLiveAlert) parsed.add(alert);
                  }
                }
              }
            }
          }
        }
        parsed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        activeAlertsNotifier.value = parsed;
        _notifyNewlyArrived(parsed);
        _syncAlarmBeepState();
      }, onError: (_) {});
    } catch (_) {}
  }

  void _notifyNewlyArrived(List<SosAlert> alerts) {
    for (final a in alerts) {
      if (a.isUnacknowledged && !_notifiedAlertIds.contains(a.id)) {
        _notifiedAlertIds.add(a.id);
        alarmMutedNotifier.value = false;
        final l10n = AppL10n.current;
        unawaited(() async {
          final noteTx = a.note.isEmpty
              ? ''
              : await AutoTranslateService.instance.translate(
                  a.note,
                  to: l10n.language,
                  timeout: const Duration(milliseconds: 1500),
                );
          await CrewStopAlertService.instance.showSosLocalNotification(
            alertId: a.id,
            title: l10n.sosNotificationTitle(a.busNumber, l10n.sosTypeLabel(a.type.name)),
            body: '${a.routeName.isNotEmpty ? "${a.routeName} • " : ""}${a.driverName}${noteTx.isNotEmpty ? " — $noteTx" : ""}',
          );
        }());
      }
    }
    _notifiedAlertIds.removeWhere((id) => !alerts.any((a) => a.id == id));
  }

  void _syncAlarmBeepState() {
    final hasUnack = activeAlertsNotifier.value.any((a) => a.isUnacknowledged);
    if (hasUnack && !alarmMutedNotifier.value) {
      if (_alarmBeepTimer == null) {
        unawaited(_playChime());
        _alarmBeepTimer = Timer.periodic(const Duration(seconds: 4), (_) {
          if (!alarmMutedNotifier.value &&
              activeAlertsNotifier.value.any((a) => a.isUnacknowledged)) {
            unawaited(_playChime());
          } else {
            _stopAlarmBeep();
          }
        });
      }
    } else {
      _stopAlarmBeep();
    }
  }

  Future<void> _playChime() async {
    if (_isTesting) return;
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }

  void _stopAlarmBeep() {
    _alarmBeepTimer?.cancel();
    _alarmBeepTimer = null;
  }

  /// Watches lightweight RTDB `tenantStatus/{tenantId}` (~40 bytes, 0 Firestore reads)
  /// so active Agency/Driver/Conductor sessions lock immediately when blocked & unlock on unblock.
  void startTenantStatusWatch(
    AuthUserSession session, {
    void Function()? onSuspended,
  }) {
    if (_isTesting) return;
    final isTenantUser = session.role == UserRole.agent ||
        session.role == UserRole.branch ||
        session.role == UserRole.driver ||
        session.role == UserRole.conductor;
    if (!isTenantUser || session.tenantId.isEmpty) {
      _stopTenantStatusWatch();
      return;
    }
    if (_watchedTenantId == session.tenantId && _tenantStatusSub != null) {
      return;
    }
    _stopTenantStatusWatch();
    _watchedTenantId = session.tenantId;
    try {
      _tenantStatusSub = FirebaseDatabase.instance
          .ref('tenantStatus/${session.tenantId}')
          .onValue
          .listen((event) {
        final raw = event.snapshot.value;
        if (raw is Map) {
          final status = (raw['status'] as String? ?? '').toLowerCase().trim();
          final isActive = raw['isActive'] as bool? ?? true;
          final blocked = status == 'blocked' || !isActive;
          tenantSuspendedNotifier.value = blocked;
          if (blocked) {
            onSuspended?.call();
          }
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  void _stopTenantStatusWatch() {
    _tenantStatusSub?.cancel();
    _tenantStatusSub = null;
    _watchedTenantId = null;
    tenantSuspendedNotifier.value = false;
  }

  void stopListening() {
    _rtdbSub?.cancel();
    _rtdbSub = null;
    _stopTenantStatusWatch();
    _fcmForegroundSub?.cancel();
    _fcmForegroundSub = null;
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    _listeningKey = null;
    _stopAlarmBeep();
    activeAlertsNotifier.value = const [];
  }

  /// Captures best-effort current coordinates without blocking the driver UI > 4s.
  Future<(double?, double?)> captureCurrentCoordinates({Trip? fallbackTrip}) async {
    if (!_isTesting) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        );
        return (
          double.parse(pos.latitude.toStringAsFixed(5)),
          double.parse(pos.longitude.toStringAsFixed(5)),
        );
      } catch (_) {
        if (!kIsWeb) {
          try {
            final last = await Geolocator.getLastKnownPosition();
            if (last != null) {
              return (
                double.parse(last.latitude.toStringAsFixed(5)),
                double.parse(last.longitude.toStringAsFixed(5)),
              );
            }
          } catch (_) {}
        }
      }
    }
    if (fallbackTrip?.currentLocation != null) {
      return (
        fallbackTrip!.currentLocation!.latitude,
        fallbackTrip.currentLocation!.longitude,
      );
    }
    return (null, null);
  }

  /// Triggers an emergency SOS alert:
  /// - Writes RTDB `sosAlerts/{tenantId}/{tripId}` (private agency monitor)
  /// - Writes RTDB `trips/{tripId}/emergency` (calm public status; NO phone number)
  /// - Creates 1 Firestore doc in `sosAlerts` (fires isolated Cloud Function push once)
  Future<SosAlert> triggerSos({
    required Trip trip,
    required String busNumber,
    required String routeName,
    required String driverName,
    required String driverPhone,
    required SosEmergencyType type,
    String note = '',
    int? delayMinutes,
    double? latitude,
    double? longitude,
    required String calmPublicMessage,
  }) async {
    final now = DateTime.now();
    final alertId = '${trip.tenantId}_${trip.id}_${now.millisecondsSinceEpoch}';
    final effectiveDelay = delayMinutes ??
        (type == SosEmergencyType.breakdown
            ? 45
            : (type == SosEmergencyType.traffic ? 30 : trip.delayMinutes));

    final alert = SosAlert(
      id: alertId,
      tripId: trip.id,
      tenantId: trip.tenantId,
      busNumber: busNumber,
      routeName: routeName,
      driverName: driverName,
      driverPhone: driverPhone,
      type: type,
      status: SosAlertStatus.active,
      note: note.trim(),
      latitude: latitude,
      longitude: longitude,
      delayMinutes: effectiveDelay,
      createdAt: now,
    );

    _memoryAlerts.removeWhere(
      (a) => a.tenantId == alert.tenantId && a.tripId == alert.tripId,
    );
    _memoryAlerts.insert(0, alert);
    activeAlertsNotifier.value = List.unmodifiable(
      _memoryAlerts.where((a) => a.isLiveAlert),
    );

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance
            .ref('sosAlerts/${alert.tenantId}/${alert.tripId}')
            .set(alert.toJson());
      } catch (_) {}

      try {
        final tripUpdate = <String, dynamic>{
          'emergency': alert.toPublicTripEmergencyJson(
            active: true,
            calmPublicMessage: calmPublicMessage,
          ),
          if (effectiveDelay > trip.delayMinutes) 'delayMinutes': effectiveDelay,
        };
        await FirebaseDatabase.instance.ref('trips/${alert.tripId}').update(tripUpdate);
      } catch (_) {}

      try {
        final (_, noticeDays) =
            FirestoreService.instance.retentionForTenant(alert.tenantId);
        await FirestoreService.database
            .collection('sosAlerts')
            .doc(alert.id)
            .set({
              ...alert.toJson(),
              'expireAt': Timestamp.fromDate(
                AppConfig.resolveNoticeExpireAt(now, retentionDays: noticeDays),
              ),
            });
      } catch (_) {}
    }

    return alert;
  }

  Future<void> acknowledgeSos(SosAlert alert, {required String byName}) async {
    final now = DateTime.now();
    final updated = alert.copyWith(
      status: SosAlertStatus.acknowledged,
      acknowledgedBy: byName,
      acknowledgedAt: now,
    );
    _updateMemoryAlert(updated);
    alarmMutedNotifier.value = true;
    _stopAlarmBeep();

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance
            .ref('sosAlerts/${alert.tenantId}/${alert.tripId}')
            .update({
          'status': SosAlertStatus.acknowledged.name,
          'acknowledgedBy': byName,
          'acknowledgedAt': now.toIso8601String(),
        });
      } catch (_) {}
      try {
        await FirestoreService.database
            .collection('sosAlerts')
            .doc(alert.id)
            .update({
          'status': SosAlertStatus.acknowledged.name,
          'acknowledgedBy': byName,
          'acknowledgedAt': now.toIso8601String(),
        });
      } catch (_) {}
    }
  }

  Future<void> resolveSos(SosAlert alert) async {
    final now = DateTime.now();
    final updated = alert.copyWith(
      status: SosAlertStatus.resolved,
      resolvedAt: now,
    );
    _updateMemoryAlert(updated);

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance
            .ref('sosAlerts/${alert.tenantId}/${alert.tripId}')
            .update({
          'status': SosAlertStatus.resolved.name,
          'resolvedAt': now.toIso8601String(),
        });
      } catch (_) {}
      try {
        await FirebaseDatabase.instance
            .ref('trips/${alert.tripId}/emergency')
            .update({
          'active': false,
          'type': alert.type.name,
          'message': '',
          'updatedAt': now.toIso8601String(),
        });
      } catch (_) {}
      try {
        await FirestoreService.database
            .collection('sosAlerts')
            .doc(alert.id)
            .update({
          'status': SosAlertStatus.resolved.name,
          'resolvedAt': now.toIso8601String(),
        });
      } catch (_) {}
    }
  }

  void _updateMemoryAlert(SosAlert updated) {
    final idx = _memoryAlerts.indexWhere(
      (a) => a.tenantId == updated.tenantId && a.tripId == updated.tripId,
    );
    if (idx != -1) {
      _memoryAlerts[idx] = updated;
    } else if (updated.isLiveAlert) {
      _memoryAlerts.insert(0, updated);
    }
    activeAlertsNotifier.value = List.unmodifiable(
      _memoryAlerts.where((a) => a.isLiveAlert),
    );
    _syncAlarmBeepState();
  }

  /// Builds pre-filled WhatsApp / SMS emergency message with live Google Maps pin.
  static String buildEmergencyShareText({
    required AppL10n l10n,
    required String busNumber,
    required String tripId,
    required String routeName,
    required SosEmergencyType type,
    required String driverName,
    required String driverPhone,
    String note = '',
    double? lat,
    double? lng,
  }) {
    final typeText = l10n.sosTypeLabel(type.name);
    final pin = (lat != null && lng != null && (lat != 0 || lng != 0))
        ? 'https://maps.google.com/?q=$lat,$lng'
        : l10n.sosLocationUnavailable;
    final lines = <String>[
      '🚨 *Yatra Pulse SOS — $typeText*',
      '${l10n.busLabel}: $busNumber ($tripId)',
      if (routeName.isNotEmpty) '${l10n.routeLabel}: $routeName',
      '${l10n.driverRole}: $driverName${driverPhone.isNotEmpty ? " ($driverPhone)" : ""}',
      if (note.trim().isNotEmpty) '${l10n.sosNoteLabel}: ${note.trim()}',
      '📍 ${l10n.sosLivePinLabel}: $pin',
    ];
    return lines.join('\n');
  }

  static Uri buildWhatsAppSosUrl({
    required String targetPhone,
    required String message,
  }) {
    final digits = targetPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final phoneWithCountry =
        digits.length == 10 ? '91$digits' : digits;
    final encoded = Uri.encodeComponent(message);
    if (phoneWithCountry.isEmpty) {
      return Uri.parse('https://wa.me/?text=$encoded');
    }
    return Uri.parse('https://wa.me/$phoneWithCountry?text=$encoded');
  }

  static Uri buildSmsSosUrl({
    required String targetPhone,
    required String message,
  }) {
    final cleaned = targetPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final encoded = Uri.encodeComponent(message);
    return Uri.parse('sms:$cleaned?body=$encoded');
  }
}
