/// Supported build/runtime flavors for single-role apps or full testing hub.
enum AppFlavor {
  all,
  passenger,
  driver,
  branch,
  agency,
  admin;

  static AppFlavor fromString(String? raw) {
    final normalized = (raw ?? '').toLowerCase().trim();
    for (final flavor in AppFlavor.values) {
      if (flavor.name == normalized) return flavor;
    }
    return AppFlavor.all;
  }
}

/// Central flavor configuration supporting both dedicated entrypoints
/// (`lib/main_<role>.dart`) and `--dart-define=APP_FLAVOR=<role>`.
class AppFlavorConfig {
  AppFlavorConfig._();

  static const String _envFlavor = String.fromEnvironment('APP_FLAVOR');
  static AppFlavor? _override;

  static AppFlavor get current => _override ?? AppFlavor.fromString(_envFlavor);

  static void setFlavor(AppFlavor flavor) {
    _override = flavor;
  }

  /// Resets explicit override (useful in unit/widget tests).
  static void resetForTesting() {
    _override = null;
  }

  static bool get isSingleRole => current != AppFlavor.all;

  static String get appTitle => switch (current) {
        AppFlavor.all => 'Yatra Pulse — Live Transit OS',
        AppFlavor.passenger => 'Yatra Pulse — Live Bus Tracking',
        AppFlavor.driver => 'Yatra Crew — Driver & Conductor',
        AppFlavor.branch => 'Yatra Branch — Counter & Booking OS',
        AppFlavor.agency => 'Yatra Agency — Booking & Fleet OS',
        AppFlavor.admin => 'Yatra Admin — Platform Control',
      };

  static String get homeRoute => switch (current) {
        AppFlavor.all => '/',
        AppFlavor.passenger => '/passenger/scan',
        AppFlavor.driver => '/driver/login',
        AppFlavor.branch => '/branch/login',
        AppFlavor.agency => '/agency/login',
        AppFlavor.admin => '/admin/login',
      };

  static bool isRouteAllowed(String path) {
    switch (current) {
      case AppFlavor.all:
        return true;
      case AppFlavor.passenger:
        return path.startsWith('/passenger') || path.startsWith('/track');
      case AppFlavor.driver:
        return path.startsWith('/driver');
      case AppFlavor.branch:
        return path.startsWith('/branch');
      case AppFlavor.agency:
        return path.startsWith('/agency') || path.startsWith('/branch');
      case AppFlavor.admin:
        return path.startsWith('/admin') ||
            path.startsWith('/agency') ||
            path.startsWith('/branch');
    }
  }
}
