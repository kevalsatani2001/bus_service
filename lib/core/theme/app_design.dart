import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Shared Ultra-Pro Obsidian Aurora & Pearl Transit SaaS design system.
class AppDesign {
  AppDesign._();

  static const Color canvas = Color(0xFFF3F6FC);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF7F9FD);
  static const Color ink = Color(0xFF0A1020);
  static const Color inkMuted = Color(0xFF5B6B82);
  static const Color border = Color(0xFFE2E8F2);

  // Dark theme semantic palette (refined deep slate-obsidian, low-glare borders)
  static const Color darkCanvas = Color(0xFF060A13);
  static const Color darkSurface = Color(0xFF0D1424);
  static const Color darkSurfaceSubtle = Color(0xFF141D32);
  static const Color darkInk = Color(0xFFF1F5F9);
  static const Color darkInkMuted = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF1E293B);

  static const Color sidebarDark = Color(0xFF070C18);
  static const Color sidebarDarkElevated = Color(0xFF111A2E);
  static const Color obsidian = Color(0xFF060B16);
  static const Color obsidianMid = Color(0xFF0E172A);
  static const Color obsidianLight = Color(0xFF18233C);
  static const Color champagneGold = Color(0xFFD4AF37);
  static const Color royalIndigo = Color(0xFF4F46E5);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFEF4444);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color canvasOf(BuildContext context) =>
      isDark(context) ? darkCanvas : canvas;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color surfaceSubtleOf(BuildContext context) =>
      isDark(context) ? darkSurfaceSubtle : surfaceSubtle;

  static Color inkOf(BuildContext context) =>
      isDark(context) ? darkInk : ink;

  static Color inkMutedOf(BuildContext context) =>
      isDark(context) ? darkInkMuted : inkMuted;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : border;

  /// Lightens deep brand/semantic colors so badges, links, and icons remain
  /// crisp and readable on dark obsidian surfaces.
  static Color lightenForDark(Color color, {double minLightness = 0.72}) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness >= minLightness) return color;
    return hsl
        .withLightness(minLightness.clamp(0.0, 0.94))
        .withSaturation((hsl.saturation * 0.95).clamp(0.35, 1.0))
        .toColor();
  }

  /// Returns [color] on light surfaces and a luminous lifted variant in dark mode.
  static Color adaptiveAccent(
    BuildContext context,
    Color color, {
    double minDarkLightness = 0.74,
  }) =>
      isDark(context)
          ? lightenForDark(color, minLightness: minDarkLightness)
          : color;

  static const String osmTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Standard OpenStreetMap URL (zero API keys, zero billing) for all themes.
  static String mapTileUrl(BuildContext context) => osmTileUrl;

  /// Obsidian Slate Dark Mode matrix (Invert + Hue-Rotate 180deg) applied client-side
  /// to free OpenStreetMap tiles so zero third-party API keys are ever required.
  static const ColorFilter _darkOsmColorFilter = ColorFilter.matrix(<double>[
    0.5166, -1.2870, -0.1296, 0, 232.0,
    -0.3834, -0.3870, -0.1296, 0, 238.0,
    -0.3834, -1.2870, 0.7704, 0, 250.0,
    0, 0, 0, 1, 0,
  ]);

  static TileLayer adaptiveMapTileLayer(
    BuildContext context, {
    String userAgentPackageName = 'com.smarttravel.saas',
  }) {
    final dark = isDark(context);
    return TileLayer(
      key: ValueKey('map_tiles_${dark ? 'dark' : 'light'}'),
      urlTemplate: osmTileUrl,
      userAgentPackageName: userAgentPackageName,
      tileBuilder: dark
          ? (ctx, tileWidget, tile) => ColorFiltered(
                colorFilter: _darkOsmColorFilter,
                child: tileWidget,
              )
          : null,
    );
  }

  /// Theme-matched default sleeper coach artwork path for cards & hero frames.
  static String coachArtworkPath(BuildContext context) => isDark(context)
      ? 'assets/images/hero_coach.jpg'
      : 'assets/images/light_bus_horizon.jpg';

  /// Right-aligned blended hero artwork strip with smooth Obsidian left scrim.
  static Widget heroBlendArtwork({
    required String assetPath,
    double width = 360,
    double opacity = 0.44,
  }) {
    return Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      width: width,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                assetPath,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      obsidian,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Theme-adaptive subtle background image + gradient wash across screens.
  /// Displays airy pearl-white highway topography in Light Mode and dark
  /// obsidian telemetry beacons in Dark Mode without sacrificing text contrast.
  static Widget ambientBackdrop(
    BuildContext context, {
    required Widget child,
    Color? accent,
    double lightOpacity = 0.44,
    double darkOpacity = 0.08,
  }) {
    final dark = isDark(context);
    final baseColor = canvasOf(context);
    final tint = accent ?? Theme.of(context).colorScheme.primary;
    return Container(
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Opacity(
              opacity: dark ? darkOpacity : lightOpacity,
              child: Image.asset(
                dark
                    ? 'assets/images/route_map_preview.jpg'
                    : 'assets/images/light_transit_bg.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    baseColor.withValues(alpha: dark ? 0.35 : 0.20),
                    baseColor.withValues(alpha: dark ? 0.80 : 0.68),
                    tint.withValues(alpha: dark ? 0.05 : 0.04),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }

  static LinearGradient heroGradient(Color brand) {
    final hsl = HSLColor.fromColor(brand);
    final deeper = hsl
        .withLightness((hsl.lightness - 0.16).clamp(0.16, 0.52))
        .withSaturation((hsl.saturation + 0.08).clamp(0.0, 1.0))
        .toColor();
    final brighter = hsl
        .withLightness((hsl.lightness + 0.05).clamp(0.25, 0.68))
        .toColor();
    return LinearGradient(
      colors: [deeper, brand, brighter],
      stops: const [0.0, 0.58, 1.0],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  static BoxDecoration obsidianHeroDecoration({
    Color accent = const Color(0xFF4F46E5),
    BorderRadius? borderRadius,
  }) {
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [
          obsidian,
          obsidianMid,
          Color.lerp(obsidianLight, accent, 0.22)!,
        ],
        stops: const [0.0, 0.54, 1.0],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.08),
        width: 1.0,
      ),
      borderRadius: borderRadius ?? const BorderRadius.vertical(bottom: Radius.circular(36)),
      boxShadow: [
        BoxShadow(
          color: obsidian.withValues(alpha: 0.28),
          blurRadius: 32,
          offset: const Offset(0, 14),
        ),
        BoxShadow(
          color: accent.withValues(alpha: 0.14),
          blurRadius: 24,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  static BoxDecoration cardDecoration({
    Color color = surface,
    Color? borderColor,
    double radius = 22,
    Color? shadowColor,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? border, width: 1.1),
      boxShadow: [
        BoxShadow(
          color: (shadowColor ?? ink).withValues(alpha: 0.05),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
        BoxShadow(
          color: ink.withValues(alpha: 0.025),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    );
  }

  /// Brightness-aware card decoration adapting seamlessly between Pearl Light and Obsidian Dark.
  static BoxDecoration cardDecorationOf(
    BuildContext context, {
    Color? color,
    Color? borderColor,
    double radius = 22,
    Color? shadowColor,
  }) {
    final dark = isDark(context);
    return BoxDecoration(
      color: color ?? (dark ? darkSurface : surface),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ??
            (dark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFDCE4F2)),
        width: 1.05,
      ),
      boxShadow: [
        BoxShadow(
          color: (shadowColor ?? (dark ? Colors.black : ink))
              .withValues(alpha: dark ? 0.42 : 0.06),
          blurRadius: dark ? 30 : 26,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.24 : 0.025),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  static BoxDecoration glassLightDecoration({
    double radius = 22,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? Colors.white.withValues(alpha: 0.8), width: 1.2),
      boxShadow: [
        BoxShadow(
          color: ink.withValues(alpha: 0.08),
          blurRadius: 26,
          offset: const Offset(0, 10),
        ),
      ],
    );
  }

  static BoxDecoration darkGlassDecoration({
    Color? borderColor,
    double radius = 22,
  }) {
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [
          const Color(0xFF0A1020).withValues(alpha: 0.94),
          const Color(0xFF131D33).withValues(alpha: 0.90),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? Colors.white.withValues(alpha: 0.16),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.34),
          blurRadius: 28,
          offset: const Offset(0, 12),
        ),
      ],
    );
  }

  /// Luminous radar-pulsing beacon for Live GPS and online fleet indicators.
  /// Automatically stays calm in Flutter widget test bindings so `pumpAndSettle`
  /// completes deterministically while animating live in production apps.
  static Widget liveDot({Color color = emerald, double size = 8}) {
    return _PulsingLiveDot(color: color, size: size);
  }

  /// Crisp editorial page route with vertical glide, subtle zoom, and fade.
  static PageRoute<T> slideFadeRoute<T>(WidgetBuilder builder) {
    return PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) => builder(context),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return slideFadeTransition(animation, child);
      },
    );
  }

  /// Shared slide + scale + fade transition builder used across routes and tabs.
  static Widget slideFadeTransition(
    Animation<double> animation,
    Widget child, {
    Offset beginOffset = const Offset(0, 0.045),
    double beginScale = 0.985,
  }) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: beginOffset,
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: beginScale, end: 1.0).animate(curved),
          child: child,
        ),
      ),
    );
  }

  /// Decorative ambient radial glow orb for obsidian hero backdrops.
  static Widget ambientOrb({required Color color, double size = 180}) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.32),
              color.withValues(alpha: 0.08),
              Colors.transparent,
            ],
            stops: const [0.0, 0.52, 1.0],
          ),
        ),
      ),
    );
  }

  /// Compact pill badge used across portals, dashboards, and status headers.
  static Widget statusBadge({
    required String label,
    required Color color,
    IconData? icon,
    Color? backgroundColor,
    bool showDot = false,
  }) {
    return Builder(
      builder: (context) {
        final dark = isDark(context);
        final fg = dark ? lightenForDark(color, minLightness: 0.74) : color;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: backgroundColor ?? fg.withValues(alpha: dark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: fg.withValues(alpha: dark ? 0.36 : 0.24),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDot) ...[
                liveDot(color: fg, size: 6.5),
                const SizedBox(width: 6),
              ] else if (icon != null) ...[
                Icon(icon, size: 13, color: fg),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.35,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Soft circular/rounded icon avatar with gradient-tinted container.
  static Widget iconBadge({
    required IconData icon,
    required Color color,
    double size = 46,
    double iconSize = 23,
    double radius = 14,
  }) {
    return Builder(
      builder: (context) {
        final dark = isDark(context);
        final fg = dark ? lightenForDark(color, minLightness: 0.74) : color;
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                fg.withValues(alpha: dark ? 0.24 : 0.18),
                fg.withValues(alpha: dark ? 0.10 : 0.06),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: fg.withValues(alpha: dark ? 0.34 : 0.22),
            ),
          ),
          child: Icon(icon, color: fg, size: iconSize),
        );
      },
    );
  }

  /// Signature solid gradient icon tile with colored drop glow.
  static Widget glowingIconBox({
    required IconData icon,
    required Color color,
    double size = 48,
    double iconSize = 24,
    double radius = 15,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: heroGradient(color),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
  }

  /// High-contrast gradient call-to-action button for primary workflows.
  static Widget primaryButton({
    required String label,
    required Color color,
    required VoidCallback? onPressed,
    IconData? icon,
    bool loading = false,
    double height = 52,
  }) {
    final isInteractive = onPressed != null && !loading;
    final keepBrandSurface = loading || onPressed != null;

    final inner = Builder(
      builder: (context) {
        final dark = isDark(context);
        final disabledBg = dark ? darkSurfaceSubtle : const Color(0xFFD5DEE9);
        final disabledFg = dark ? darkInkMuted : const Color(0xFF475569);
        final labelColor = keepBrandSurface ? Colors.white : disabledFg;

        return AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: loading ? 0.90 : 1.0,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              gradient: keepBrandSurface ? heroGradient(color) : null,
              color: keepBrandSurface ? null : disabledBg,
              borderRadius: BorderRadius.circular(16),
              border: keepBrandSurface
                  ? Border.all(
                      color: Colors.white.withValues(alpha: loading ? 0.28 : 0.22),
                      width: 1.0,
                    )
                  : Border.all(color: borderOf(context), width: 1.0),
              boxShadow: keepBrandSurface
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: loading ? 0.24 : 0.34),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: loading ? null : onPressed,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (loading) ...[
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.3,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ] else if (icon != null) ...[
                          Icon(icon, color: labelColor, size: 19),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: labelColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!isInteractive) return inner;
    return TactilePress(pressedScale: 0.975, child: inner);
  }

  /// Renders the official Yatra Pulse launcher logo artwork with crisp rounded corners
  /// and safe icon fallback for headless/test environments.
  static Widget brandLogoBadge({
    double size = 40,
    double radius = 12,
    Color accent = const Color(0xFF4F46E5),
    bool showBorder = true,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: showBorder
            ? Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1.2)
            : null,
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: size * 0.3,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(showBorder ? (radius - 1).clamp(2.0, radius) : radius),
        child: Image.asset(
          'assets/images/app_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            decoration: BoxDecoration(
              gradient: heroGradient(accent),
            ),
            child: Icon(
              Icons.directions_bus_rounded,
              color: Colors.white,
              size: size * 0.52,
            ),
          ),
        ),
      ),
    );
  }

  /// Tracked uppercase eyebrow label used above sections & card groups.
  static Widget sectionLabel(
    String text, {
    Widget? trailing,
    BuildContext? context,
  }) {
    final dark = context != null && isDark(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 4,
                height: 13,
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF6366F1) : obsidianLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                text.toUpperCase(),
                style: TextStyle(
                  color: dark ? darkInkMuted : inkMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.25,
                ),
              ),
            ],
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  /// Digital boarding pass dashed perforation separator with side semicircular notches.
  static Widget ticketPerforation({
    Color holeColor = Colors.white,
    Color dashColor = border,
  }) {
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-10, 0),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: holeColor,
                shape: BoxShape.circle,
                border: Border.all(color: dashColor),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (_, constraints) {
                final count = (constraints.maxWidth / 10).floor().clamp(8, 60);
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(
                    count,
                    (_) => Container(width: 5, height: 1.3, color: dashColor),
                  ),
                );
              },
            ),
          ),
          Transform.translate(
            offset: const Offset(10, 0),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: holeColor,
                shape: BoxShape.circle,
                border: Border.all(color: dashColor),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Luxury bold animated page/hero title featuring a smooth metallic sheen sweep.
  static Widget premiumPageTitle(
    BuildContext context,
    String title, {
    Color? accent,
    double fontSize = 24,
    bool onDarkSurface = false,
    bool showAccentBar = true,
    bool maxLinesOne = true,
  }) {
    return PremiumPageTitle(
      title: title,
      accent: accent ?? Theme.of(context).colorScheme.primary,
      fontSize: fontSize,
      onDarkSurface: onDarkSurface,
      showAccentBar: showAccentBar,
      maxLinesOne: maxLinesOne,
    );
  }

  /// Compact, 0-quota in-memory search field styled for light & dark portals.
  static Widget filterSearchField(
    BuildContext context, {
    TextEditingController? controller,
    required String query,
    required String hintText,
    required ValueChanged<String> onChanged,
    Color? accent,
  }) {
    final color = adaptiveAccent(
      context,
      accent ?? Theme.of(context).colorScheme.primary,
    );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: inkOf(context),
      ),
      decoration: InputDecoration(
        isDense: true,
        hintText: hintText,
        hintMaxLines: 1,
        hintStyle: TextStyle(
          fontSize: 12.5,
          color: inkMutedOf(context),
          overflow: TextOverflow.ellipsis,
        ),
        filled: true,
        fillColor: surfaceSubtleOf(context),
        prefixIcon: Icon(Icons.search_rounded, size: 18, color: color),
        prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: inkMutedOf(context),
                ),
                onPressed: () {
                  controller?.clear();
                  onChanged('');
                },
              ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderOf(context)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderOf(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: 1.6),
        ),
      ),
    );
  }

  /// Luxury compact pill toggle chip for client-side multi-criteria filtering.
  static Widget filterChipPill(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? accent,
    int? count,
    IconData? icon,
  }) {
    final dark = isDark(context);
    final rawAccent = accent ?? Theme.of(context).colorScheme.primary;
    final fg = selected ? adaptiveAccent(context, rawAccent) : inkMutedOf(context);
    final bg = selected
        ? fg.withValues(alpha: dark ? 0.22 : 0.12)
        : surfaceSubtleOf(context);
    final bColor = selected
        ? fg.withValues(alpha: dark ? 0.55 : 0.42)
        : borderOf(context);

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: bColor, width: selected ? 1.25 : 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              count == null ? label : '$label ($count)',
              style: TextStyle(
                fontSize: 11.8,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? fg : inkOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulsingLiveDot extends StatefulWidget {
  final Color color;
  final double size;

  const _PulsingLiveDot({required this.color, required this.size});

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  bool get _isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_isTestBinding) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final core = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: widget.color.withValues(alpha: 0.65),
            blurRadius: widget.size * 1.1,
            spreadRadius: 1.2,
          ),
        ],
      ),
    );
    final controller = _controller;
    if (controller == null) return core;

    return SizedBox(
      width: widget.size * 2.2,
      height: widget.size * 2.2,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final t = Curves.easeOut.transform(controller.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 0.75 + (1.35 * t),
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: (1 - t) * 0.45),
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: core,
      ),
    );
  }
}

/// Timer-free staggered fade + upward glide + subtle scale entrance widget.
class FadeSlideEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final Duration delay;
  final double offsetY;
  final double beginScale;

  const FadeSlideEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
    this.delay = Duration.zero,
    this.offsetY = 14,
    this.beginScale = 0.985,
  });

  @override
  Widget build(BuildContext context) {
    final totalMs = (duration + delay).inMilliseconds.clamp(1, 2000);
    final startFrac = (delay.inMilliseconds / totalMs).clamp(0.0, 0.75);
    final curve = Interval(startFrac, 1.0, curve: Curves.easeOutCubic);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: totalMs),
      builder: (context, raw, child) {
        final t = curve.transform(raw);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, offsetY * (1 - t)),
            child: Transform.scale(
              scale: beginScale + ((1.0 - beginScale) * t),
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// Luxury bold animated page/hero title featuring a smooth metallic sheen sweep
/// and glowing brand underline in live apps (stays calm under widget tests).
class PremiumPageTitle extends StatefulWidget {
  final String title;
  final Color accent;
  final double fontSize;
  final bool onDarkSurface;
  final bool showAccentBar;
  final bool maxLinesOne;

  const PremiumPageTitle({
    super.key,
    required this.title,
    required this.accent,
    this.fontSize = 24,
    this.onDarkSurface = false,
    this.showAccentBar = true,
    this.maxLinesOne = true,
  });

  @override
  State<PremiumPageTitle> createState() => _PremiumPageTitleState();
}

class _PremiumPageTitleState extends State<PremiumPageTitle>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmerCtrl;

  bool get _isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_isTestBinding) {
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3400),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _shimmerCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.onDarkSurface || AppDesign.isDark(context);
    final baseColor = isDark ? Colors.white : AppDesign.ink;
    final hasNonAscii = widget.title.codeUnits.any((c) => c > 127);

    final label = Text(
      widget.title,
      maxLines: widget.maxLinesOne ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: widget.fontSize,
        fontWeight: FontWeight.w900,
        color: baseColor,
        height: hasNonAscii ? 1.24 : 1.1,
        letterSpacing: hasNonAscii ? 0.0 : -0.55,
      ),
    );

    final ctrl = _shimmerCtrl;
    final Widget animatedTitle = ctrl == null
        ? label
        : AnimatedBuilder(
            animation: ctrl,
            builder: (context, child) {
              final sweep = (ctrl.value * 2.4) - 0.7;
              final highlight = isDark
                  ? Color.lerp(AppDesign.champagneGold, Colors.white, 0.45)!
                  : Color.lerp(widget.accent, AppDesign.champagneGold, 0.35)!;
              return ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment(-1.0 + sweep, -0.2),
                  end: Alignment(0.2 + sweep, 0.2),
                  colors: [
                    baseColor,
                    highlight,
                    baseColor,
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ).createShader(bounds),
                child: child,
              );
            },
            child: label,
          );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.14),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey('${widget.title}_${widget.fontSize}'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          animatedTitle,
          if (widget.showAccentBar) ...[
            const SizedBox(height: 4),
            Container(
              width: (widget.fontSize * 1.8).clamp(28.0, 56.0),
              height: 3.2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [
                    widget.accent,
                    AppDesign.champagneGold,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.accent.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Non-blocking pointer press scale physics that works cleanly around any
/// inner [InkWell] or [GestureDetector].
class TactilePress extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final Duration duration;

  const TactilePress({
    super.key,
    required this.child,
    this.pressedScale = 0.975,
    this.duration = const Duration(milliseconds: 110),
  });

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
