import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/animated_bus_logo.dart';
import 'package:bus_service/core/widgets/animated_splash_screen.dart';

void main() {
  testWidgets('AnimatedSplashOverlay animates vector lockup into official app_logo.png, then reveals app child',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimatedSplashOverlay(
          child: Scaffold(body: Center(child: Text('App Ready Child'))),
        ),
      ),
    );

    // Phase 1 (500ms): wireframe vectors & Yatra Pulse lockup start animating
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('LIVE TRANSIT OS'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.byType(AnimatedBusHubLogo), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AnimatedBusHubLogo),
        matching: find.byType(CustomPaint),
      ),
      findsAtLeastNWidgets(1),
    );

    // Phase 2 climax (~1750ms): vectors converge to construct official app_logo.png & Yatra Pulse lockup
    await tester.pump(const Duration(milliseconds: 1250));
    expect(find.text('Yatra Pulse'), findsOneWidget);
    final midImages = tester
        .widgetList<Image>(find.byType(Image))
        .map((img) => img.image)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName)
        .toList();
    expect(midImages, contains('assets/images/app_logo.png'));

    // Settle completely -> splash unmounts cleanly
    await tester.pumpAndSettle();
    expect(find.text('LIVE TRANSIT OS'), findsNothing);
    expect(find.text('App Ready Child'), findsOneWidget);
  });

  testWidgets('AnimatedBusHubLogo standalone settles cleanly and Skip dismisses splash',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AnimatedSplashOverlay(
          child: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AnimatedBusHubLogo(size: 96, showWordmark: true),
                  AppDesign.brandLogoBadge(size: 48),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Skip'), findsNothing);
    expect(find.byType(AnimatedBusHubLogo), findsOneWidget);
    expect(find.text('Yatra Pulse'), findsOneWidget);
    final assetImages = tester
        .widgetList<Image>(find.byType(Image))
        .map((img) => img.image)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName)
        .toList();
    expect(assetImages, contains('assets/images/app_logo.png'));
  });
}
