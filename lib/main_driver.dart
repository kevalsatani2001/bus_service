import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// Driver & Conductor flavor entrypoint — opens Crew Login / Trip Control directly.
Future<void> main() => bootstrapApp(AppFlavor.driver);
