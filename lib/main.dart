import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:bus_service/firebase_options.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/navigation/app_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';
import 'package:bus_service/core/theme/tenant_theme_loader.dart';
import 'package:bus_service/features/live_tracking/services/driver_tracking_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/auth_service.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/widgets/animated_splash_screen.dart';
import 'package:bus_service/core/widgets/sos_alarm_banner_overlay.dart';
import 'package:bus_service/core/models/user_staff.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';
import 'package:bus_service/features/driver/widgets/crew_stop_alert_banner.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

Future<void> main() => bootstrapApp();

/// Shared bootstrap used by `main.dart` (`--dart-define=APP_FLAVOR=...` / `all`)
/// and role-specific entrypoints (`main_passenger.dart`, `main_driver.dart`,
/// `main_agency.dart`, `main_admin.dart`).
Future<void> bootstrapApp([AppFlavor? flavor]) async {
  if (flavor != null) {
    AppFlavorConfig.setFlavor(flavor);
  }
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();

  AuthUserSession? restoredSession;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Suppress errors during tests, hot-reloads, or unconfigured platforms
  }
  try {
    await DriverTrackingService.initializeService();
  } catch (_) {}
  try {
    await OfflineLocationQueue.instance.syncPending();
  } catch (_) {}
  try {
    restoredSession = await AuthService.instance.restoreSession();
  } catch (_) {}

  try {
    CrewStopAlertService.instance.onSosNotificationTapped = (_) {
      final role = AppRouter.authService.role;
      if (role == UserRole.agent) {
        AppRouter.router.go('/agency/dashboard');
      } else if (role == UserRole.admin || role == UserRole.subAdmin) {
        AppRouter.router.go('/admin/dashboard');
      }
    };
    CrewStopAlertService.instance.onNoticeNotificationTapped = (_) {
      final role = AppRouter.authService.role;
      if (role == UserRole.agent) {
        AppRouter.router.go('/agency/dashboard');
      } else if (role == UserRole.admin || role == UserRole.subAdmin) {
        AppRouter.router.go('/admin/dashboard');
      }
    };
    await CrewStopAlertService.instance.initialize(
      onTap: (alert) {
        final stopParam = Uri.encodeComponent(alert.stopName);
        AppRouter.router.go(
          '/driver/chart/${alert.tripId}?tab=${alert.kind.name}&stop=$stopParam',
        );
      },
    );
  } catch (_) {}

  final authBloc = AuthBloc(initialSession: restoredSession);

  // Link GoRouter redirects to AuthBloc transitions
  AppRouter.authService.bindBloc(authBloc);

  runApp(MyApp(authBloc: authBloc));
}

class MyApp extends StatefulWidget {
  final AuthBloc authBloc;

  const MyApp({super.key, required this.authBloc});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  bool _splashCompleted = false;

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pendingAlert = CrewStopAlertService.instance.consumePendingLaunchAlert();
      if (pendingAlert != null) {
        final stopParam = Uri.encodeComponent(pendingAlert.stopName);
        AppRouter.router.go(
          '/driver/chart/${pendingAlert.tripId}?tab=${pendingAlert.kind.name}&stop=$stopParam',
        );
      }
    });
  }

  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();

    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        _handleDeepLink(initialUri);
      }
    } catch (_) {}

    _linkSubscription = _appLinks.uriLinkStream.listen(
      (uri) => _handleDeepLink(uri),
      onError: (err) => debugPrint("Deep link stream error: $err"),
    );
  }

  void _handleDeepLink(Uri uri) {
    final queryTicket = uri.queryParameters['ticket'] ??
        uri.queryParameters['t'] ??
        uri.queryParameters['id'];
    if (queryTicket != null && queryTicket.trim().isNotEmpty) {
      AppRouter.router.go('/passenger/trip-details/${queryTicket.trim()}');
      return;
    }
    if (uri.path.startsWith('/track/')) {
      final ticketHash = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
      if (ticketHash.isNotEmpty) {
        AppRouter.router.go('/track/$ticketHash');
      }
    }
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: widget.authBloc),
        BlocProvider<ThemeBloc>(create: (context) => ThemeBloc()..add(ThemeRestoreRequested())),
        BlocProvider<TrackingBloc>(create: (context) => TrackingBloc()..add(TrackingCheckStatusRequested())),
      ],
      child: BlocBuilder<ThemeBloc, ThemeState>(
        builder: (context, themeState) {
          return MaterialApp.router(
            title: AppFlavorConfig.appTitle,
            debugShowCheckedModeBanner: false,
            theme: TenantThemeLoader.generateThemeFromColor(
              themeState.themeColor,
              brightness: Brightness.light,
              language: themeState.language,
            ),
            darkTheme: TenantThemeLoader.generateThemeFromColor(
              themeState.themeColor,
              brightness: Brightness.dark,
              language: themeState.language,
            ),
            themeMode: themeState.themeMode,
            routerConfig: AppRouter.router,
            builder: (context, child) => AnimatedSplashOverlay(
              key: const ValueKey('app_single_splash'),
              accentColor: themeState.themeColor,
              enabled: !_splashCompleted,
              onCompleted: () {
                if (mounted && !_splashCompleted) {
                  setState(() => _splashCompleted = true);
                }
              },
              child: SosAlarmBannerOverlay(
                child: CrewStopAlertBannerOverlay(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
