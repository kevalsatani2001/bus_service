import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/main.dart';

/// Travel Agency Sub-Office (Branch Counter) flavor entrypoint — opens Branch Booking Portal directly.
Future<void> main() => bootstrapApp(AppFlavor.branch);
