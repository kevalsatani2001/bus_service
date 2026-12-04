import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/navigation/stub_screens.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';
import 'package:bus_service/features/live_tracking/presentation/driver_control_panel.dart';
import 'package:bus_service/features/seat_layout/widgets/sleeper_layout.dart';
import 'package:bus_service/features/ticket_verification/presentation/passenger_scan_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    AppL10n.currentLanguage = AppLanguage.en;
  });

  group('AppLanguage & AppL10n unit tests', () {
    test('AppLanguage.fromCode resolves en, gu, hi and falls back to en', () {
      expect(AppLanguage.fromCode('en'), AppLanguage.en);
      expect(AppLanguage.fromCode('gu'), AppLanguage.gu);
      expect(AppLanguage.fromCode('hi'), AppLanguage.hi);
      expect(AppLanguage.fromCode('GU'), AppLanguage.gu);
      expect(AppLanguage.fromCode('hi-IN'), AppLanguage.hi);
      expect(AppLanguage.fromCode('fr'), AppLanguage.en);
      expect(AppLanguage.fromCode(null), AppLanguage.en);
    });

    test('AppL10n provides distinct English, Gujarati, and Hindi copy', () {
      const en = AppL10n(AppLanguage.en);
      const gu = AppL10n(AppLanguage.gu);
      const hi = AppL10n(AppLanguage.hi);

      expect(en.trackBusWithQr, 'Track Bus with QR');
      expect(gu.trackBusWithQr, 'QR થી બસ ટ્રેક કરો');
      expect(hi.trackBusWithQr, 'QR से बस ट्रैक करें');

      expect(en.lowerBerth, 'Lower Berth');
      expect(gu.lowerBerth, 'નીચલો માળ');
      expect(hi.lowerBerth, 'निचला बर्थ');

      expect(en.startTrackingBtn, 'Start Tracking');
      expect(gu.startTrackingBtn, 'ટ્રેકિંગ શરૂ કરો');
      expect(hi.startTrackingBtn, 'ट्रैकिंग शुरू करें');

      expect(en.busGalleryTitle('GJ-05-BT-9999'), 'GJ-05-BT-9999 • Bus Gallery');
      expect(gu.busGalleryTitle('GJ-05-BT-9999'), 'GJ-05-BT-9999 • બસ ફોટો ગેલેરી');
      expect(hi.busGalleryTitle('GJ-05-BT-9999'), 'GJ-05-BT-9999 • बस फोटो गैलरी');
    });

    test('ThemeBloc updates language state, preserves across ThemeReset, and syncs AppL10n.currentLanguage',
        () async {
      final bloc = ThemeBloc();
      expect(bloc.state.language, AppLanguage.en);
      expect(AppL10n.currentLanguage, AppLanguage.en);

      bloc.add(ThemeLanguageChanged(AppLanguage.gu));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.language, AppLanguage.gu);
      expect(AppL10n.currentLanguage, AppLanguage.gu);

      bloc.add(ThemeReset());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.language, AppLanguage.gu);
      expect(AppL10n.currentLanguage, AppLanguage.gu);

      bloc.add(ThemeLanguageChanged(AppLanguage.hi));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.language, AppLanguage.hi);
      expect(AppL10n.currentLanguage, AppLanguage.hi);

      await bloc.close();
    });
  });

  group('Trilingual live UI switching & layout tests', () {
    testWidgets('LanguageSwitchButton switches PassengerHomeScreen across EN -> GU -> HI -> EN',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final themeBloc = ThemeBloc();
      addTearDown(themeBloc.close);

      await tester.pumpWidget(
        BlocProvider<ThemeBloc>.value(
          value: themeBloc,
          child: const MaterialApp(
            home: PassengerHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default English
      expect(find.byType(LanguageSwitchButton), findsOneWidget);
      expect(find.text('Track Bus with QR'), findsOneWidget);

      // Switch to Gujarati via PopupMenu
      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ગુજરાતી').last);
      await tester.pumpAndSettle();

      expect(themeBloc.state.language, AppLanguage.gu);
      expect(find.text('QR થી બસ ટ્રેક કરો'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Hindi via PopupMenu
      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('हिन्दी').last);
      await tester.pumpAndSettle();

      expect(themeBloc.state.language, AppLanguage.hi);
      expect(find.text('QR से बस ट्रैक करें'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch back to English
      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();

      expect(themeBloc.state.language, AppLanguage.en);
      expect(find.text('Track Bus with QR'), findsOneWidget);
    });

    testWidgets('AgencyDashboardScreen switches tabs & KPIs dynamically via LanguageSwitchButton without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final themeBloc = ThemeBloc();
      addTearDown(themeBloc.close);

      await tester.pumpWidget(
        BlocProvider<ThemeBloc>.value(
          value: themeBloc,
          child: const MaterialApp(
            home: AgencyDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // English initial state
      expect(find.text('Active Fleet'), findsOneWidget);
      expect(find.text('Total Income'), findsOneWidget);

      // Switch to Gujarati
      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ગુજરાતી').last);
      await tester.pumpAndSettle();

      expect(find.text('સક્રિય ફ્લીટ'), findsOneWidget);
      expect(find.text('કુલ આવક'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Hindi
      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('हिन्दी').last);
      await tester.pumpAndSettle();

      expect(find.text('सक्रिय फ्लीट'), findsOneWidget);
      expect(find.text('कुल आय'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SleeperLayout, DriverControlPanel & PassengerScanScreen render cleanly in EN, GU & HI on 360px mobile',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final themeBloc = ThemeBloc();
      final trackingBloc = TrackingBloc();
      addTearDown(themeBloc.close);
      addTearDown(trackingBloc.close);

      // Test SleeperLayout + DriverControlPanel reactivity
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<ThemeBloc>.value(value: themeBloc),
            BlocProvider<TrackingBloc>.value(value: trackingBloc),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DriverControlPanel(
                tripId: 'TR001',
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 140),
                  child: SleeperLayout(
                    bookedSeats: const ['L1'],
                    onSeatSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lower Berth'), findsOneWidget);
      expect(find.text('Start Tracking'), findsOneWidget);

      themeBloc.add(ThemeLanguageChanged(AppLanguage.gu));
      await tester.pumpAndSettle();
      expect(find.text('નીચલો માળ'), findsOneWidget);
      expect(find.text('ટ્રેકિંગ શરૂ કરો'), findsOneWidget);
      expect(tester.takeException(), isNull);

      themeBloc.add(ThemeLanguageChanged(AppLanguage.hi));
      await tester.pumpAndSettle();
      expect(find.text('निचला बर्थ'), findsOneWidget);
      expect(find.text('ट्रैकिंग शुरू करें'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Verify PassengerScanScreen switcher works cleanly on mobile width
      await tester.pumpWidget(
        BlocProvider<ThemeBloc>.value(
          value: themeBloc,
          child: const MaterialApp(
            home: PassengerScanScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LanguageSwitchButton), findsOneWidget);
      expect(find.text(const AppL10n(AppLanguage.hi).scanQrTicketTitle), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(LanguageSwitchButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ગુજરાતી').last);
      await tester.pumpAndSettle();
      expect(find.text(const AppL10n(AppLanguage.gu).scanQrTicketTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
