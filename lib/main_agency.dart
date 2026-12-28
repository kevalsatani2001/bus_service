import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// Travel Agency flavor entrypoint — opens Agency Booking & Fleet Portal directly.
Future<void> main() => bootstrapApp(AppFlavor.agency);
