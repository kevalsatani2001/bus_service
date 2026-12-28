import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// App Owner / Sub-Admin flavor entrypoint — opens Admin Control Panel directly.
Future<void> main() => bootstrapApp(AppFlavor.admin);
