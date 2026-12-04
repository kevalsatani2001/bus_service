import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_l10n.dart';

// Events
abstract class ThemeEvent {}

class ThemeLoadTenant extends ThemeEvent {
  final Color color;
  final String? logoUrl;
  final String? tenantName;

  ThemeLoadTenant({required this.color, this.logoUrl, this.tenantName});
}

class ThemeReset extends ThemeEvent {}

class ThemeModeChanged extends ThemeEvent {
  final ThemeMode mode;
  ThemeModeChanged(this.mode);
}

class ThemeLanguageChanged extends ThemeEvent {
  final AppLanguage language;
  ThemeLanguageChanged(this.language);
}

class ThemeToggleRequested extends ThemeEvent {
  final Brightness platformBrightness;
  ThemeToggleRequested({this.platformBrightness = Brightness.light});
}

class ThemeRestoreRequested extends ThemeEvent {}

// State
class ThemeState {
  final Color themeColor;
  final String? logoUrl;
  final String? tenantName;
  final ThemeMode themeMode;
  final AppLanguage language;

  const ThemeState({
    required this.themeColor,
    this.logoUrl,
    this.tenantName,
    this.themeMode = ThemeMode.system,
    this.language = AppLanguage.en,
  });

  ThemeState copyWith({
    Color? themeColor,
    String? logoUrl,
    String? tenantName,
    ThemeMode? themeMode,
    AppLanguage? language,
    bool clearTenantMeta = false,
  }) {
    return ThemeState(
      themeColor: themeColor ?? this.themeColor,
      logoUrl: clearTenantMeta ? null : (logoUrl ?? this.logoUrl),
      tenantName: clearTenantMeta ? null : (tenantName ?? this.tenantName),
      themeMode: themeMode ?? this.themeMode,
      language: language ?? this.language,
    );
  }

  factory ThemeState.initial({
    ThemeMode themeMode = ThemeMode.system,
    AppLanguage language = AppLanguage.en,
  }) =>
      ThemeState(
        themeColor: Colors.indigo,
        logoUrl: null,
        tenantName: null,
        themeMode: themeMode,
        language: language,
      );
}

// BLoC
class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  static const String prefsKey = 'app_theme_mode';
  static const String languagePrefsKey = 'app_language';

  ThemeBloc({
    ThemeMode initialMode = ThemeMode.system,
    AppLanguage initialLanguage = AppLanguage.en,
  }) : super(ThemeState.initial(
          themeMode: initialMode,
          language: initialLanguage,
        )) {
    AppL10n.currentLanguage = initialLanguage;
    on<ThemeLoadTenant>((event, emit) {
      emit(state.copyWith(
        themeColor: event.color,
        logoUrl: event.logoUrl,
        tenantName: event.tenantName,
      ));
    });

    on<ThemeReset>((event, emit) {
      emit(ThemeState.initial(
        themeMode: state.themeMode,
        language: state.language,
      ));
    });

    on<ThemeModeChanged>((event, emit) async {
      emit(state.copyWith(themeMode: event.mode));
      await _persistMode(event.mode);
    });

    on<ThemeLanguageChanged>((event, emit) async {
      AppL10n.currentLanguage = event.language;
      emit(state.copyWith(language: event.language));
      await _persistLanguage(event.language);
    });

    on<ThemeToggleRequested>((event, emit) async {
      final currentlyDark = state.themeMode == ThemeMode.dark ||
          (state.themeMode == ThemeMode.system &&
              event.platformBrightness == Brightness.dark);
      final nextMode = currentlyDark ? ThemeMode.light : ThemeMode.dark;
      emit(state.copyWith(themeMode: nextMode));
      await _persistMode(nextMode);
    });

    on<ThemeRestoreRequested>((event, emit) async {
      final isTesting =
          !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
      if (isTesting) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString(prefsKey);
        final savedLang = prefs.getString(languagePrefsKey);
        final nextLang = savedLang != null
            ? AppLanguage.fromCode(savedLang)
            : state.language;
        AppL10n.currentLanguage = nextLang;
        emit(state.copyWith(
          themeMode: saved != null ? _parseMode(saved) : state.themeMode,
          language: nextLang,
        ));
      } catch (_) {}
    });
  }

  static ThemeMode _parseMode(String raw) => switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static Future<void> _persistMode(ThemeMode mode) async {
    final isTesting =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, mode.name);
    } catch (_) {}
  }

  static Future<void> _persistLanguage(AppLanguage language) async {
    final isTesting =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(languagePrefsKey, language.code);
    } catch (_) {}
  }
}
