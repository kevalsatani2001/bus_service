import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// Passenger-only flavor entrypoint — opens QR Scan & Live Tracking directly.
Future<void> main() => bootstrapApp(AppFlavor.passenger);
