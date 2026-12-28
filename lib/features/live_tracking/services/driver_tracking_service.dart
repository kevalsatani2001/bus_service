import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:bus_service/firebase_options.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';

/// A production-ready background location tracking service for the Driver's role.
///
/// Uses [flutter_background_service] for foreground execution on Android & tasks on iOS
/// and [geolocator] to fetch accurate GPS coordinates.
class DriverTrackingService {
  static const String notificationChannelId = 'my_foreground';
  static const int notificationId = 999;

  static bool get _supportsBackgroundService =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Configures and initializes the background service configuration.
  /// This should be called inside `main()` or during app boot lifecycle.
  static Future<void> initializeService() async {
    if (!_supportsBackgroundService) return;
    final service = FlutterBackgroundService();

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: notificationChannelId,
        initialNotificationTitle: AppL10n.current.notifBusTrackingTitle,
        initialNotificationContent: AppL10n.current.notifWaitingTripStart,
        foregroundServiceNotificationId: notificationId,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }

  static Timer? _foregroundTimer;
  static String? _activeForegroundTripId;
  static double? _lastPushedLat;
  static double? _lastPushedLng;
  static String? _lastPushedTripId;
  static DateTime? _lastPushedAt;

  /// Adaptive cost-saving throttle: pushes immediately when bus is moving (>= 15m or >= 3 km/h)
  /// or on trip switch, filters noisy high-accuracy-radius GPS drift, and sends a heartbeat
  /// only once every 30s when stationary.
  static bool shouldPushGpsUpdate({
    required String tripId,
    required double lat,
    required double lng,
    required double speedKmh,
    required DateTime now,
    String? lastTripId,
    double? lastLat,
    double? lastLng,
    DateTime? lastPushAt,
    double? accuracyMeters,
  }) {
    if (lastTripId != tripId || lastLat == null || lastLng == null || lastPushAt == null) {
      return true;
    }
    final movedMeters = Geolocator.distanceBetween(lastLat, lastLng, lat, lng);
    final elapsedSec = now.difference(lastPushAt).inSeconds;
    if (accuracyMeters != null && accuracyMeters > 80.0 && movedMeters < 35.0) {
      return elapsedSec >= 30;
    }
    if (movedMeters >= 15.0 || speedKmh >= 3.0) {
      return true;
    }
    return elapsedSec >= 30;
  }

  /// Shared helper to capture current GPS coordinates & push live speed/location
  /// to Firebase Realtime Database (with motion-adaptive throttling & offline queue).
  static Future<void> _pushGpsFix(String tripId, {AppLanguage? language}) async {
    try {
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 7),
          ),
        );
      } catch (_) {
        if (!kIsWeb) {
          position = await Geolocator.getLastKnownPosition();
        }
      }
      if (position == null) return;

      // Evaluate local pickup/drop proximity alerts on every GPS fix even if RTDB write is throttled
      unawaited(
        CrewStopAlertService.instance.checkProximityAndNotify(
          tripId: tripId,
          lat: position.latitude,
          lng: position.longitude,
          language: language,
        ),
      );

      final speedKmh = (position.speed.isFinite && position.speed >= 0)
          ? (position.speed * 3.6).clamp(0.0, 140.0)
          : 0.0;
      final now = DateTime.now();

      if (!shouldPushGpsUpdate(
        tripId: tripId,
        lat: position.latitude,
        lng: position.longitude,
        speedKmh: speedKmh,
        now: now,
        lastTripId: _lastPushedTripId,
        lastLat: _lastPushedLat,
        lastLng: _lastPushedLng,
        lastPushAt: _lastPushedAt,
        accuracyMeters: position.accuracy.isFinite ? position.accuracy : null,
      )) {
        FirestoreService.metrics.rtdbWritesSaved++;
        return;
      }

      final tripRef = FirebaseDatabase.instance.ref('trips/$tripId');

      final roundedLat = double.parse(position.latitude.toStringAsFixed(5));
      final roundedLng = double.parse(position.longitude.toStringAsFixed(5));
      final roundedSpeed = double.parse(speedKmh.toStringAsFixed(1));
      final roundedHeading = position.heading.isFinite
          ? double.parse(position.heading.toStringAsFixed(1))
          : 0.0;

      final locationData = {
        'latitude': roundedLat,
        'longitude': roundedLng,
        'heading': roundedHeading,
        'lastUpdated': now.toIso8601String(),
      };

      final isTripSwitch = _lastPushedTripId != tripId;
      try {
        await tripRef.update({
          if (isTripSwitch) 'status': 'live',
          if (isTripSwitch) 'isGpsLost': false,
          'speed': roundedSpeed,
          'currentLocation': locationData,
        });
        _lastPushedTripId = tripId;
        _lastPushedLat = position.latitude;
        _lastPushedLng = position.longitude;
        _lastPushedAt = now;
        await OfflineLocationQueue.instance.syncPending();
      } catch (_) {
        await OfflineLocationQueue.instance.enqueue(
          tripId: tripId,
          lat: position.latitude,
          lng: position.longitude,
        );
      }
    } catch (_) {
      // GPS timeout or hardware warmup — next tick retries automatically
    }
  }

  static void _startForegroundFallbackTracking(String tripId) {
    _foregroundTimer?.cancel();
    _activeForegroundTripId = tripId;
    unawaited(_pushGpsFix(tripId));

    _foregroundTimer = Timer.periodic(const Duration(seconds: 6), (timer) async {
      final activeId = _activeForegroundTripId;
      if (activeId == null) {
        timer.cancel();
        return;
      }
      await _pushGpsFix(activeId);
    });
  }

  /// Starts location tracking in the foreground/background for the given [tripId].
  /// Validates and prompts for GPS location permissions and starts the service.
  static Future<bool> startTracking(String tripId, {BuildContext? context}) async {
    final l10n = context != null ? AppL10n.read(context) : AppL10n.current;
    // 1. Check if location services are enabled on the device
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (context != null && context.mounted) {
        _showAlert(
          context,
          l10n.gpsDisabledTitle,
          l10n.gpsDisabledMsg,
          okLabel: l10n.gotItOk,
        );
      }
      return false;
    }

    // 2. Check and request location permissions
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (context != null && context.mounted) {
          _showAlert(
            context,
            l10n.permDeniedTitle,
            l10n.permDeniedMsg,
            okLabel: l10n.gotItOk,
          );
        }
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (context != null && context.mounted) {
        _showAlert(
          context,
          l10n.permBlockedTitle,
          l10n.permBlockedMsg,
          okLabel: l10n.gotItOk,
        );
      }
      return false;
    }

    // 3. Start foreground/web/desktop tracking immediately, and background isolate on Android/iOS
    if (!_supportsBackgroundService) {
      _startForegroundFallbackTracking(tripId);
      return true;
    }

    try {
      final service = FlutterBackgroundService();
      bool isRunning = await service.isRunning();
      if (!isRunning) {
        await service.startService();
      }

      // Wait for the background isolate to be ready, then send tripId
      int retries = 0;
      while (!(await service.isRunning()) && retries < 15) {
        await Future.delayed(const Duration(milliseconds: 200));
        retries++;
      }

      service.invoke('startTracking', {
        'tripId': tripId,
        'lang': l10n.language.code,
      });
      // Also push an immediate initial fix right away so Agency & Passengers see it in <2s
      unawaited(_pushGpsFix(tripId));
    } catch (e) {
      debugPrint("Background service not supported or failed to start: $e. Falling back to foreground tracking.");
      _startForegroundFallbackTracking(tripId);
    }
    return true;
  }

  /// Stops tracking, removes the foreground notification, and stops the service.
  static Future<void> stopTracking() async {
    _foregroundTimer?.cancel();
    _foregroundTimer = null;
    _activeForegroundTripId = null;
    _lastPushedTripId = null;
    _lastPushedLat = null;
    _lastPushedLng = null;
    _lastPushedAt = null;

    if (!_supportsBackgroundService) return;
    final service = FlutterBackgroundService();
    try {
      if (await service.isRunning()) {
        service.invoke('stopService');
      }
    } catch (_) {}
  }

  /// Returns true if background tracking is currently active.
  static Future<bool> isTrackingActive() async {
    if (_foregroundTimer != null) return true;
    if (!_supportsBackgroundService) return false;
    try {
      return await FlutterBackgroundService().isRunning();
    } catch (_) {
      return false;
    }
  }

  /// Simple dialog pop-up helper to communicate permissions/hardware requirements to the Driver.
  static void _showAlert(
    BuildContext context,
    String title,
    String message, {
    String okLabel = 'OK',
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(okLabel),
          ),
        ],
      ),
    );
  }
}

/// The entrypoint function running inside the background isolate.
/// Avoid invoking visual layout commands directly inside this isolate context.
@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase inside the background Dart isolate.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Already initialized or fails (e.g. running in testing mockup scenarios)
  }

  String? activeTripId;
  Timer? trackingTimer;

  await CrewStopAlertService.instance.initializeForBackgroundIsolate();

  // Listen for the start tracking event containing the trip ID
  service.on('startTracking').listen((event) {
    if (event == null) return;
    activeTripId = event['tripId'] as String?;
    final lang = AppLanguage.fromCode(event['lang'] as String?);
    final bgL10n = AppL10n(lang);

    if (activeTripId != null) {
      // Update Android foreground notification parameters
      if (service is AndroidServiceInstance) {
        service.setAsForegroundService();
        service.setForegroundNotificationInfo(
          title: bgL10n.notifBusTrackingTitle,
          content: bgL10n.notifTripActiveContent(activeTripId!),
        );
      }

      // Configure location periodic updates (immediate initial fix + every 6 seconds)
      trackingTimer?.cancel();
      unawaited(DriverTrackingService._pushGpsFix(activeTripId!, language: lang));
      trackingTimer = Timer.periodic(const Duration(seconds: 6), (timer) async {
        if (activeTripId == null) {
          timer.cancel();
          return;
        }
        await DriverTrackingService._pushGpsFix(activeTripId!, language: lang);
      });
    }
  });

  // Listen for the stop service command
  service.on('stopService').listen((event) {
    trackingTimer?.cancel();
    service.stopSelf();
  });
}

/// The iOS background service callback.
@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  return true;
}
