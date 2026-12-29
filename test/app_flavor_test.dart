import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/main.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/navigation/app_router.dart';

void main() {
  late AuthBloc authBloc;

  setUp(() {
    AppFlavorConfig.resetForTesting();
    authBloc = AuthBloc();
    AppRouter.authService.bindBloc(authBloc);
    AppRouter.authService.logout();
  });

  tearDown(() {
    AppFlavorConfig.resetForTesting();
  });

  test('AppFlavor.fromString resolves all 5 flavors and defaults safely to all', () {
    expect(AppFlavor.fromString('all'), AppFlavor.all);
    expect(AppFlavor.fromString('PASSENGER'), AppFlavor.passenger);
    expect(AppFlavor.fromString(' driver '), AppFlavor.driver);
    expect(AppFlavor.fromString('branch'), AppFlavor.branch);
    expect(AppFlavor.fromString('agency'), AppFlavor.agency);
    expect(AppFlavor.fromString('admin'), AppFlavor.admin);
    expect(AppFlavor.fromString('unknown'), AppFlavor.all);
    expect(AppFlavor.fromString(null), AppFlavor.all);
  });

  test('AppFlavorConfig enforces strict route isolation per role flavor', () {
    AppFlavorConfig.setFlavor(AppFlavor.passenger);
    expect(AppFlavorConfig.homeRoute, '/passenger/scan');
    expect(AppFlavorConfig.isRouteAllowed('/passenger/scan'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/track/TICK-123'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/driver/login'), isFalse);
    expect(AppFlavorConfig.isRouteAllowed('/agency/login'), isFalse);
    expect(AppFlavorConfig.isRouteAllowed('/admin/login'), isFalse);

    AppFlavorConfig.setFlavor(AppFlavor.driver);
    expect(AppFlavorConfig.homeRoute, '/driver/login');
    expect(AppFlavorConfig.isRouteAllowed('/driver/home'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/agency/dashboard'), isFalse);

    AppFlavorConfig.setFlavor(AppFlavor.branch);
    expect(AppFlavorConfig.homeRoute, '/branch/login');
    expect(AppFlavorConfig.isRouteAllowed('/branch/login'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/branch/dashboard'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/agency/dashboard'), isFalse);
    expect(AppFlavorConfig.isRouteAllowed('/admin/dashboard'), isFalse);

    AppFlavorConfig.setFlavor(AppFlavor.agency);
    expect(AppFlavorConfig.homeRoute, '/agency/login');
    expect(AppFlavorConfig.isRouteAllowed('/agency/dashboard'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/driver/home'), isFalse);

    AppFlavorConfig.setFlavor(AppFlavor.admin);
    expect(AppFlavorConfig.homeRoute, '/admin/login');
    expect(AppFlavorConfig.isRouteAllowed('/admin/dashboard'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/agency/dashboard'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/driver/home'), isFalse);

    AppFlavorConfig.setFlavor(AppFlavor.all);
    expect(AppFlavorConfig.homeRoute, '/');
    expect(AppFlavorConfig.isSingleRole, isFalse);
    expect(AppFlavorConfig.isRouteAllowed('/driver/home'), isTrue);
    expect(AppFlavorConfig.isRouteAllowed('/admin/dashboard'), isTrue);
  });

  testWidgets('driver flavor redirects / to /driver/login and hides Hub back button',
      (WidgetTester tester) async {
    AppFlavorConfig.setFlavor(AppFlavor.driver);
    await tester.pumpWidget(MyApp(authBloc: authBloc));
    await tester.pumpAndSettle();

    AppRouter.router.go('/');
    await tester.pumpAndSettle();

    expect(find.text('Driver / Conductor Login'), findsOneWidget);
    expect(find.text('Hub'), findsNothing);
  });

  testWidgets('passenger flavor redirects / to /passenger/scan and blocks admin routes',
      (WidgetTester tester) async {
    AppFlavorConfig.setFlavor(AppFlavor.passenger);
    await tester.pumpWidget(MyApp(authBloc: authBloc));
    await tester.pumpAndSettle();

    AppRouter.router.go('/admin/login');
    await tester.pumpAndSettle();

    expect(find.text('Scan QR Ticket'), findsOneWidget);
    expect(find.text('Hub'), findsNothing);
  });
}
