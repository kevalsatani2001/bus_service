import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/theme/tenant_theme_loader.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppDesign.ambientBackdrop uses light_transit_bg.jpg and coachArtworkPath uses light_bus_horizon.jpg in Light Mode',
      (WidgetTester tester) async {
    String? resolvedLightCoachPath;
    String? resolvedDarkCoachPath;

    await tester.pumpWidget(
      Column(
        children: [
          Expanded(
            child: MaterialApp(
              theme: TenantThemeLoader.generateThemeFromColor(
                Colors.indigo,
                brightness: Brightness.light,
              ),
              home: Builder(
                builder: (context) {
                  resolvedLightCoachPath = AppDesign.coachArtworkPath(context);
                  return Scaffold(
                    body: AppDesign.ambientBackdrop(
                      context,
                      child: const Center(child: Text('Light Surface')),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: MaterialApp(
              theme: TenantThemeLoader.generateThemeFromColor(
                Colors.indigo,
                brightness: Brightness.dark,
              ),
              home: Builder(
                builder: (context) {
                  resolvedDarkCoachPath = AppDesign.coachArtworkPath(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(resolvedLightCoachPath, equals('assets/images/light_bus_horizon.jpg'));
    expect(resolvedDarkCoachPath, equals('assets/images/hero_coach.jpg'));

    final assetImages = tester
        .widgetList<Image>(find.byType(Image))
        .map((img) => img.image)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName)
        .toList();
    expect(assetImages, contains('assets/images/light_transit_bg.jpg'));
  });

  testWidgets('Add New Bus dialog in Light Mode rejects odd sleeper seats and > 42 seats, shows light backdrop',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: TenantThemeLoader.generateThemeFromColor(
          Colors.indigo,
          brightness: Brightness.light,
        ),
        home: const AgencyDashboardScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Light backdrop image is rendered behind AgencyDashboardScreen
    final backdropAssets = tester
        .widgetList<Image>(find.byType(Image))
        .map((img) => img.image)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName)
        .toList();
    expect(backdropAssets, contains('assets/images/light_transit_bg.jpg'));

    await tester.tap(find.text('Buses'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add New Bus'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Bus & HD Photos'), findsOneWidget);

    // Fill plate and enter odd sleeper seat count (37)
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'GJ-05-AB-1234');
    await tester.enterText(fields.at(1), '37');
    await tester.pump();

    await tester.tap(find.text('Save Bus'));
    await tester.pumpAndSettle();

    // Dialog stays open because odd sleeper seat count is invalid
    expect(find.text('Add New Bus & HD Photos'), findsOneWidget);

    // Enter > 42 sleeper seat count (44)
    await tester.enterText(fields.at(1), '44');
    await tester.pump();

    await tester.tap(find.text('Save Bus'));
    await tester.pumpAndSettle();

    expect(find.text('Add New Bus & HD Photos'), findsOneWidget);

    // Cancel cleanly
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
