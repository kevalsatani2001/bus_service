import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// Full testing flavor entrypoint — opens the multi-role hub (`/`).
Future<void> main() => bootstrapApp(AppFlavor.all);
