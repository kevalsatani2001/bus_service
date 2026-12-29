import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Loader class to dynamically generate Ultra-Pro Material 3 [ThemeData] properties
/// for BOTH Light (Pearl Slate) and Dark (Obsidian Deep Space) modes.
class TenantThemeLoader {
  static const List<String> _indicFallbacks = [
    'Noto Sans Gujarati',
    'Noto Sans Devanagari',
    'Plus Jakarta Sans',
    'sans-serif',
  ];

  static bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static TextStyle? _polishStyle(
    TextStyle? s, {
    double? letterSpacing,
    FontWeight? weight,
    Color? color,
  }) {
    if (s == null) return null;
    return s.copyWith(
      color: color ?? s.color,
      fontWeight: weight ?? s.fontWeight,
      letterSpacing: letterSpacing ?? s.letterSpacing,
      fontFamilyFallback: _indicFallbacks,
    );
  }

  static TextTheme _buildLuxuryTextTheme(
    Brightness brightness,
    Color inkColor,
    Color mutedInk,
  ) {
    final baseTheme = brightness == Brightness.dark
        ? ThemeData(brightness: Brightness.dark).textTheme
        : ThemeData(brightness: Brightness.light).textTheme;

    late final TextTheme jakarta;
    if (_isTesting) {
      GoogleFonts.config.allowRuntimeFetching = false;
      jakarta = baseTheme.apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
    } else {
      jakarta = GoogleFonts.plusJakartaSansTextTheme(baseTheme).apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
    }

    return jakarta.copyWith(
      displayLarge: _polishStyle(jakarta.displayLarge, letterSpacing: -1.1, weight: FontWeight.w900),
      displayMedium: _polishStyle(jakarta.displayMedium, letterSpacing: -0.9, weight: FontWeight.w900),
      displaySmall: _polishStyle(jakarta.displaySmall, letterSpacing: -0.7, weight: FontWeight.w800),
      headlineLarge: _polishStyle(jakarta.headlineLarge, letterSpacing: -0.6, weight: FontWeight.w800),
      headlineMedium: _polishStyle(jakarta.headlineMedium, letterSpacing: -0.5, weight: FontWeight.w800),
      headlineSmall: _polishStyle(jakarta.headlineSmall, letterSpacing: -0.4, weight: FontWeight.w800),
      titleLarge: _polishStyle(jakarta.titleLarge, letterSpacing: -0.35, weight: FontWeight.w800),
      titleMedium: _polishStyle(jakarta.titleMedium, letterSpacing: -0.2, weight: FontWeight.w700),
      titleSmall: _polishStyle(jakarta.titleSmall, letterSpacing: -0.1, weight: FontWeight.w700),
      bodyLarge: _polishStyle(jakarta.bodyLarge, color: inkColor),
      bodyMedium: _polishStyle(jakarta.bodyMedium, color: inkColor),
      bodySmall: _polishStyle(jakarta.bodySmall, color: mutedInk),
      labelLarge: _polishStyle(jakarta.labelLarge, weight: FontWeight.w700),
      labelMedium: _polishStyle(jakarta.labelMedium, weight: FontWeight.w700),
      labelSmall: _polishStyle(jakarta.labelSmall, color: mutedInk, weight: FontWeight.w600),
    );
  }
  /// Parses a hex color string (e.g. '#F44336' or '#2dd4bf') and returns a [Color] object.
  /// Defaults to `#4F46E5` / `#2dd4bf` if invalid.
  static Color hexToColor(String hexString) {
    try {
      final buffer = StringBuffer();
      if (hexString.length == 6 || hexString.length == 7) {
        buffer.write('ff');
      }
      buffer.write(hexString.replaceFirst('#', ''));
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return const Color(0xff2dd4bf);
    }
  }

  /// Generates a fully configured Material 3 [ThemeData] object using the parsed brand color.
  static ThemeData generateTheme(
    String hexColor, {
    Brightness brightness = Brightness.light,
  }) {
    return generateThemeFromColor(
      hexToColor(hexColor),
      brightness: brightness,
    );
  }

  /// Generates a fully configured Material 3 [ThemeData] object using a [Color] object directly.
  static ThemeData generateThemeFromColor(
    Color primaryColor, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    final bgCanvas = isDark ? AppDesign.darkCanvas : AppDesign.canvas;
    final cardSurface = isDark ? AppDesign.darkSurface : AppDesign.surface;
    final subtleSurface =
        isDark ? AppDesign.darkSurfaceSubtle : AppDesign.surfaceSubtle;
    final inkColor = isDark ? AppDesign.darkInk : AppDesign.ink;
    final mutedInk = isDark ? AppDesign.darkInkMuted : AppDesign.inkMuted;
    final borderColor = isDark ? AppDesign.darkBorder : AppDesign.border;

    final scheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      primary: primaryColor,
      brightness: brightness,
      surface: cardSurface,
      onSurface: inkColor,
    );

    final textTheme = _buildLuxuryTextTheme(brightness, inkColor, mutedInk);
    final baseFontFamily =
        _isTesting ? null : GoogleFonts.plusJakartaSans().fontFamily;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: baseFontFamily,
      scaffoldBackgroundColor: bgCanvas,
      colorScheme: scheme,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppDesign.obsidian,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: baseFontFamily,
          fontFamilyFallback: _indicFallbacks,
          color: Colors.white,
          fontSize: 17.5,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderColor, width: 1.1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        titleTextStyle: TextStyle(
          color: inkColor,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: TextStyle(color: mutedInk, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: isDark
              ? BorderSide(color: borderColor, width: 1.1)
              : BorderSide.none,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: subtleSurface,
        selectedColor: primaryColor.withValues(alpha: isDark ? 0.28 : 0.14),
        labelStyle: TextStyle(
          color: inkColor,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        side: BorderSide(color: borderColor),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primaryColor,
        unselectedLabelColor: mutedInk,
        indicatorColor: primaryColor,
        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        unselectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        dividerColor: borderColor,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primaryColor.withValues(alpha: isDark ? 0.28 : 0.14),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? primaryColor : mutedInk,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppDesign.obsidian,
        indicatorColor: primaryColor.withValues(alpha: 0.25),
        selectedIconTheme: const IconThemeData(color: Colors.white),
        unselectedIconTheme: const IconThemeData(color: Colors.white60),
        selectedLabelTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: const TextStyle(
          color: Colors.white60,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(subtleSurface),
        headingTextStyle: TextStyle(
          color: mutedInk,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 0.4,
        ),
        dataTextStyle: TextStyle(
          color: inkColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        dividerThickness: 0.8,
        horizontalMargin: 18,
        columnSpacing: 24,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppDesign.darkSurfaceSubtle : AppDesign.obsidianMid,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: subtleSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        labelStyle: TextStyle(
          color: mutedInk,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          color: mutedInk.withValues(alpha: 0.7),
          fontSize: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primaryColor, width: 1.8),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white : primaryColor,
          side: BorderSide(
            color: (isDark ? Colors.white : primaryColor).withValues(alpha: 0.30),
            width: 1.3,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: inkColor, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor),
        ),
      ),
    );
  }
}
