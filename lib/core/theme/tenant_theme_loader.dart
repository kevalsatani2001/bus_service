import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Loader class to dynamically generate Ultra-Pro Material 3 [ThemeData] properties
/// for BOTH Light (Pearl Slate) and Dark (Obsidian Deep Space) modes, with
/// script-matched luxury typography across English (Outfit + Plus Jakarta Sans),
/// Gujarati (Noto Sans Gujarati), and Hindi (Noto Sans Devanagari).
class TenantThemeLoader {
  static List<String> _fallbacksFor(AppLanguage language) => switch (language) {
        AppLanguage.gu => const [
            'Noto Sans Gujarati',
            'Outfit',
            'Plus Jakarta Sans',
            'Noto Sans Devanagari',
            'sans-serif',
          ],
        AppLanguage.hi => const [
            'Noto Sans Devanagari',
            'Outfit',
            'Plus Jakarta Sans',
            'Noto Sans Gujarati',
            'sans-serif',
          ],
        AppLanguage.en => const [
            'Plus Jakarta Sans',
            'Outfit',
            'Noto Sans Gujarati',
            'Noto Sans Devanagari',
            'sans-serif',
          ],
      };

  static bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static TextStyle? _polishStyle(
    TextStyle? s, {
    required List<String> fallbacks,
    double? letterSpacing,
    double? height,
    FontWeight? weight,
    Color? color,
  }) {
    if (s == null) return null;
    return s.copyWith(
      color: color ?? s.color,
      fontWeight: weight ?? s.fontWeight,
      letterSpacing: letterSpacing ?? s.letterSpacing,
      height: height ?? s.height,
      fontFamilyFallback: fallbacks,
    );
  }

  static ({TextTheme textTheme, String? displayFont, String? bodyFont})
      _buildLuxuryTextTheme(
    Brightness brightness,
    Color inkColor,
    Color mutedInk,
    AppLanguage language,
  ) {
    final baseTheme = brightness == Brightness.dark
        ? ThemeData(brightness: Brightness.dark).textTheme
        : ThemeData(brightness: Brightness.light).textTheme;
    final fallbacks = _fallbacksFor(language);
    final isIndic = language != AppLanguage.en;

    late final TextTheme displaySource;
    late final TextTheme bodySource;
    String? displayFont;
    String? bodyFont;

    if (_isTesting) {
      GoogleFonts.config.allowRuntimeFetching = false;
      displaySource = baseTheme.apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
      bodySource = displaySource;
    } else if (language == AppLanguage.gu) {
      bodySource = GoogleFonts.notoSansGujaratiTextTheme(baseTheme).apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
      displaySource = bodySource;
      bodyFont = GoogleFonts.notoSansGujarati().fontFamily;
      displayFont = bodyFont;
    } else if (language == AppLanguage.hi) {
      bodySource = GoogleFonts.notoSansDevanagariTextTheme(baseTheme).apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
      displaySource = bodySource;
      bodyFont = GoogleFonts.notoSansDevanagari().fontFamily;
      displayFont = bodyFont;
    } else {
      displaySource = GoogleFonts.outfitTextTheme(baseTheme).apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
      bodySource = GoogleFonts.plusJakartaSansTextTheme(baseTheme).apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      );
      displayFont = GoogleFonts.outfit().fontFamily;
      bodyFont = GoogleFonts.plusJakartaSans().fontFamily;
    }

    final textTheme = bodySource.copyWith(
      displayLarge: _polishStyle(
        displaySource.displayLarge,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -1.1,
        height: isIndic ? 1.32 : 1.12,
        weight: FontWeight.w900,
      ),
      displayMedium: _polishStyle(
        displaySource.displayMedium,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.9,
        height: isIndic ? 1.32 : 1.15,
        weight: FontWeight.w900,
      ),
      displaySmall: _polishStyle(
        displaySource.displaySmall,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.7,
        height: isIndic ? 1.35 : 1.18,
        weight: FontWeight.w800,
      ),
      headlineLarge: _polishStyle(
        displaySource.headlineLarge,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.6,
        height: isIndic ? 1.38 : 1.22,
        weight: FontWeight.w800,
      ),
      headlineMedium: _polishStyle(
        displaySource.headlineMedium,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.45,
        height: isIndic ? 1.38 : 1.24,
        weight: FontWeight.w800,
      ),
      headlineSmall: _polishStyle(
        displaySource.headlineSmall,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.35,
        height: isIndic ? 1.4 : 1.26,
        weight: FontWeight.w800,
      ),
      titleLarge: _polishStyle(
        displaySource.titleLarge,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.3,
        height: isIndic ? 1.4 : 1.28,
        weight: FontWeight.w800,
      ),
      titleMedium: _polishStyle(
        bodySource.titleMedium,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.15,
        height: isIndic ? 1.42 : 1.34,
        weight: FontWeight.w700,
      ),
      titleSmall: _polishStyle(
        bodySource.titleSmall,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : -0.08,
        height: isIndic ? 1.42 : 1.34,
        weight: FontWeight.w700,
      ),
      bodyLarge: _polishStyle(
        bodySource.bodyLarge,
        fallbacks: fallbacks,
        height: isIndic ? 1.5 : 1.44,
        color: inkColor,
      ),
      bodyMedium: _polishStyle(
        bodySource.bodyMedium,
        fallbacks: fallbacks,
        height: isIndic ? 1.5 : 1.44,
        color: inkColor,
      ),
      bodySmall: _polishStyle(
        bodySource.bodySmall,
        fallbacks: fallbacks,
        height: isIndic ? 1.45 : 1.4,
        color: mutedInk,
      ),
      labelLarge: _polishStyle(
        bodySource.labelLarge,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : 0.1,
        weight: FontWeight.w700,
      ),
      labelMedium: _polishStyle(
        bodySource.labelMedium,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : 0.15,
        weight: FontWeight.w700,
      ),
      labelSmall: _polishStyle(
        bodySource.labelSmall,
        fallbacks: fallbacks,
        letterSpacing: isIndic ? 0.0 : 0.2,
        color: mutedInk,
        weight: FontWeight.w600,
      ),
    );
    return (
      textTheme: textTheme,
      displayFont: displayFont,
      bodyFont: bodyFont,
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
    AppLanguage language = AppLanguage.en,
  }) {
    return generateThemeFromColor(
      hexToColor(hexColor),
      brightness: brightness,
      language: language,
    );
  }

  /// Generates a fully configured Material 3 [ThemeData] object using a [Color] object directly.
  static ThemeData generateThemeFromColor(
    Color primaryColor, {
    Brightness brightness = Brightness.light,
    AppLanguage language = AppLanguage.en,
  }) {
    final isDark = brightness == Brightness.dark;
    final bgCanvas = isDark ? AppDesign.darkCanvas : AppDesign.canvas;
    final cardSurface = isDark ? AppDesign.darkSurface : AppDesign.surface;
    final subtleSurface =
        isDark ? AppDesign.darkSurfaceSubtle : AppDesign.surfaceSubtle;
    final inkColor = isDark ? AppDesign.darkInk : AppDesign.ink;
    final mutedInk = isDark ? AppDesign.darkInkMuted : AppDesign.inkMuted;
    final borderColor = isDark ? AppDesign.darkBorder : AppDesign.border;
    final adaptivePrimary = isDark
        ? AppDesign.lightenForDark(primaryColor, minLightness: 0.74)
        : primaryColor;
    final fallbacks = _fallbacksFor(language);
    final isIndic = language != AppLanguage.en;

    final scheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      primary: primaryColor,
      brightness: brightness,
      surface: cardSurface,
      onSurface: inkColor,
    );

    final built = _buildLuxuryTextTheme(brightness, inkColor, mutedInk, language);
    final textTheme = built.textTheme;
    final baseFontFamily = built.bodyFont;
    final displayFontFamily = built.displayFont;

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
          fontFamily: displayFontFamily,
          fontFamilyFallback: fallbacks,
          color: Colors.white,
          fontSize: 17.5,
          fontWeight: FontWeight.w800,
          letterSpacing: isIndic ? 0.0 : -0.35,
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
        labelColor: adaptivePrimary,
        unselectedLabelColor: mutedInk,
        indicatorColor: adaptivePrimary,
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
            color: selected ? adaptivePrimary : mutedInk,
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
          color: mutedInk.withValues(alpha: isDark ? 0.78 : 0.70),
          fontSize: 12.8,
          overflow: TextOverflow.ellipsis,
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
          borderSide: BorderSide(color: adaptivePrimary, width: 1.8),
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
          disabledBackgroundColor: primaryColor.withValues(alpha: 0.74),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.92),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor: primaryColor.withValues(alpha: 0.74),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.92),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: adaptivePrimary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white : primaryColor,
          side: BorderSide(
            color: (isDark ? Colors.white : primaryColor).withValues(alpha: isDark ? 0.24 : 0.30),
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
