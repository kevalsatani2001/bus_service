import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/navigation/stub_screens.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/theme/tenant_theme_loader.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ThemeBloc switches Light/Dark/System and preserves themeMode across tenant updates',
      () async {
    final bloc = ThemeBloc();
    expect(bloc.state.themeMode, ThemeMode.system);

    bloc.add(ThemeModeChanged(ThemeMode.dark));
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.themeMode, ThemeMode.dark);

    bloc.add(ThemeLoadTenant(color: Colors.teal, tenantName: 'Patel Travels'));
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.themeMode, ThemeMode.dark);
    expect(bloc.state.themeColor, Colors.teal);

    bloc.add(ThemeReset());
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.themeMode, ThemeMode.dark);

    bloc.add(ThemeToggleRequested());
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.themeMode, ThemeMode.light);

    await bloc.close();
  });

  test('TenantThemeLoader generates crisp Light and Obsidian Dark themes', () {
    final lightTheme = TenantThemeLoader.generateThemeFromColor(
      Colors.indigo,
      brightness: Brightness.light,
    );
    final darkTheme = TenantThemeLoader.generateThemeFromColor(
      Colors.indigo,
      brightness: Brightness.dark,
    );

    expect(lightTheme.brightness, Brightness.light);
    expect(lightTheme.scaffoldBackgroundColor, AppDesign.canvas);

    expect(darkTheme.brightness, Brightness.dark);
    expect(darkTheme.scaffoldBackgroundColor, AppDesign.darkCanvas);
    expect(darkTheme.cardTheme.color, AppDesign.darkSurface);
  });

  testWidgets('App switches cleanly between Light & Dark Mode via ThemeModeButton on Home and Agency screens',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final themeBloc = ThemeBloc(initialMode: ThemeMode.light);
    addTearDown(themeBloc.close);

    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: BlocBuilder<ThemeBloc, ThemeState>(
          builder: (context, state) => MaterialApp(
            theme: TenantThemeLoader.generateThemeFromColor(
              state.themeColor,
              brightness: Brightness.light,
            ),
            darkTheme: TenantThemeLoader.generateThemeFromColor(
              state.themeColor,
              brightness: Brightness.dark,
            ),
            themeMode: state.themeMode,
            home: const PassengerHomeScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(Theme.of(tester.element(find.text('Bus SaaS Hub'))).brightness, Brightness.light);
    expect(find.byType(ThemeModeButton), findsOneWidget);

    await tester.tap(find.byType(ThemeModeButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();

    expect(themeBloc.state.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.text('Bus SaaS Hub'))).brightness, Brightness.dark);

    await tester.pumpWidget(
      BlocProvider<ThemeBloc>.value(
        value: themeBloc,
        child: BlocBuilder<ThemeBloc, ThemeState>(
          builder: (context, state) => MaterialApp(
            theme: TenantThemeLoader.generateThemeFromColor(
              state.themeColor,
              brightness: Brightness.light,
            ),
            darkTheme: TenantThemeLoader.generateThemeFromColor(
              state.themeColor,
              brightness: Brightness.dark,
            ),
            themeMode: state.themeMode,
            home: const AgencyDashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Weekly Booking Revenue'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('Weekly Booking Revenue'))).brightness, Brightness.dark);
  });
}
