import 'package:flutter/material.dart';

/// Shared executive transit SaaS design tokens and reusable UI primitives.
class AppDesign {
  AppDesign._();

  static const Color canvas = Color(0xFFF5F7FC);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF8FAFC);
  static const Color ink = Color(0xFF0F172A);
  static const Color inkMuted = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color sidebarDark = Color(0xFF0F172A);
  static const Color sidebarDarkElevated = Color(0xFF1E293B);

  static LinearGradient heroGradient(Color brand) {
    final hsl = HSLColor.fromColor(brand);
    final deeper = hsl
        .withLightness((hsl.lightness - 0.14).clamp(0.18, 0.55))
        .toColor();
    return LinearGradient(
      colors: [deeper, brand],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  static BoxDecoration cardDecoration({
    Color color = surface,
    Color? borderColor,
    double radius = 20,
    Color? shadowColor,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? border),
      boxShadow: [
        BoxShadow(
          color: (shadowColor ?? ink).withValues(alpha: 0.045),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  static BoxDecoration darkGlassDecoration({
    Color? borderColor,
    double radius = 20,
  }) {
    return BoxDecoration(
      color: const Color(0xFF0F172A).withValues(alpha: 0.86),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? Colors.white.withValues(alpha: 0.16),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }

  /// Compact pill badge used across portals, dashboards, and status headers.
  static Widget statusBadge({
    required String label,
    required Color color,
    IconData? icon,
    Color? backgroundColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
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
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.16),
            color.withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}
