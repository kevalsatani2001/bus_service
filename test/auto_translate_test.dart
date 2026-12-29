import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/route_stop.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/widgets/translated_text.dart';

void main() {
  group('Zero-Cost AutoTranslateService & TranslatedText', () {
    test('Offline phrasebook translates SaaS plans & badges across EN/GU/HI', () async {
      final svc = AutoTranslateService.instance;
      expect(await svc.translate('Free Demo', to: AppLanguage.gu), 'ફ્રી ડેમો');
      expect(await svc.translate('Free Demo', to: AppLanguage.hi), 'फ्री डेमो');
      expect(await svc.translate('7-DAY TRIAL', to: AppLanguage.gu), '૭-દિવસ ટ્રાયલ');
      expect(await svc.translate('Declined by agency', to: AppLanguage.hi), 'एजेंसी द्वारा अस्वीकृत');
    });

    test('Unicode Gujarati <-> Devanagari transliterator handles stop names cleanly', () async {
      final svc = AutoTranslateService.instance;
      final hiStop = await svc.translate('વરાછા', to: AppLanguage.hi);
      expect(hiStop, 'वराछा');
      final backGuj = await svc.translate(hiStop, to: AppLanguage.gu);
      expect(backGuj, 'વરાછા');

      const stop = RouteStop(
        id: 'S1',
        name: 'Adajan',
        nameGuj: 'અડાજણ',
        latitude: 21.19,
        longitude: 72.79,
        orderIndex: 0,
      );
      expect(AutoTranslateService.stopLabelSync(stop, AppLanguage.en), 'Adajan');
      expect(AutoTranslateService.stopLabelSync(stop, AppLanguage.gu), 'અડાજણ');
      expect(AutoTranslateService.stopLabelSync(stop, AppLanguage.hi), 'अडाजण');
    });

    test('Script guard keeps IDs, URLs, and native script strings untouched', () async {
      final svc = AutoTranslateService.instance;
      expect(await svc.translate('TR1042', to: AppLanguage.gu), 'TR1042');
      expect(await svc.translate('https://yatra-pulse.web.app', to: AppLanguage.hi), 'https://yatra-pulse.web.app');
      expect(await svc.translate('નમસ્તે', to: AppLanguage.gu), 'નમસ્તે');
    });

    testWidgets('TranslatedText reacts immediately when ThemeBloc language toggles', (tester) async {
      final themeBloc = ThemeBloc();
      await tester.pumpWidget(
        BlocProvider<ThemeBloc>.value(
          value: themeBloc,
          child: const MaterialApp(
            home: Scaffold(
              body: TranslatedText('Free Demo'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Free Demo'), findsOneWidget);

      themeBloc.add(ThemeLanguageChanged(AppLanguage.gu));
      await tester.pumpAndSettle();
      expect(find.text('ફ્રી ડેમો'), findsOneWidget);

      themeBloc.add(ThemeLanguageChanged(AppLanguage.hi));
      await tester.pumpAndSettle();
      expect(find.text('फ्री डेमो'), findsOneWidget);
    });
  });
}
