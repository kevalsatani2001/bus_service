import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  const ThemeState({
    required this.themeColor,
    this.logoUrl,
    this.tenantName,
    this.themeMode = ThemeMode.system,
  });

  ThemeState copyWith({
    Color? themeColor,
    String? logoUrl,
    String? tenantName,
    ThemeMode? themeMode,
    bool clearTenantMeta = false,
  }) {
    return ThemeState(
      themeColor: themeColor ?? this.themeColor,
      logoUrl: clearTenantMeta ? null : (logoUrl ?? this.logoUrl),
      tenantName: clearTenantMeta ? null : (tenantName ?? this.tenantName),
      themeMode: themeMode ?? this.themeMode,
    );
  }

  factory ThemeState.initial({ThemeMode themeMode = ThemeMode.system}) =>
      ThemeState(
        themeColor: Colors.indigo,
        logoUrl: null,
        tenantName: null,
        themeMode: themeMode,
      );
}

// BLoC
class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  static const String prefsKey = 'app_theme_mode';

  ThemeBloc({ThemeMode initialMode = ThemeMode.system})
      : super(ThemeState.initial(themeMode: initialMode)) {
    on<ThemeLoadTenant>((event, emit) {
      emit(state.copyWith(
        themeColor: event.color,
        logoUrl: event.logoUrl,
        tenantName: event.tenantName,
      ));
    });

    on<ThemeReset>((event, emit) {
      emit(ThemeState.initial(themeMode: state.themeMode));
    });

    on<ThemeModeChanged>((event, emit) async {
      emit(state.copyWith(themeMode: event.mode));
      await _persistMode(event.mode);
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
        if (saved != null) {
          emit(state.copyWith(themeMode: _parseMode(saved)));
        }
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
}
