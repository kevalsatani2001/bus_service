import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';

/// Compact Light / Dark / System switcher that fails gracefully in widget tests
/// even when mounted outside a [ThemeBloc] provider.
class ThemeModeButton extends StatelessWidget {
  final bool onDarkSurface;
  final bool compact;

  const ThemeModeButton({
    super.key,
    this.onDarkSurface = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    ThemeMode currentMode = ThemeMode.system;
    ThemeBloc? bloc;
    try {
      bloc = context.read<ThemeBloc>();
      currentMode = context.watch<ThemeBloc>().state.themeMode;
    } catch (_) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = onDarkSurface
        ? Colors.white
        : (isDark ? Colors.white : const Color(0xFF0A1020));

    final icon = switch (currentMode) {
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.system =>
        isDark ? Icons.nightlight_round : Icons.wb_sunny_outlined,
    };

    final l10n = AppL10n.of(context);
    final label = switch (currentMode) {
      ThemeMode.dark => l10n.themeDarkShort,
      ThemeMode.light => l10n.themeLightShort,
      ThemeMode.system => l10n.themeAutoShort,
    };

    return PopupMenuButton<ThemeMode>(
      tooltip: l10n.switchThemeTooltip,
      initialValue: currentMode,
      onSelected: (mode) => bloc?.add(ThemeModeChanged(mode)),
      itemBuilder: (_) => [
        _item(
          ThemeMode.system,
          Icons.brightness_auto_rounded,
          l10n.systemAuto,
          currentMode,
        ),
        _item(
          ThemeMode.light,
          Icons.light_mode_rounded,
          l10n.lightMode,
          currentMode,
        ),
        _item(
          ThemeMode.dark,
          Icons.dark_mode_rounded,
          l10n.darkMode,
          currentMode,
        ),
      ],
      child: Container(
        height: compact ? 32 : null,
        width: compact ? 32 : null,
        alignment: compact ? Alignment.center : null,
        padding: compact
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: onDarkSurface
              ? Colors.white.withValues(alpha: 0.14)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFF0F172A).withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(compact ? 10 : 12),
          border: Border.all(
            color: onDarkSurface
                ? Colors.white.withValues(alpha: 0.24)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
          ),
        ),
        child: compact
            ? Icon(icon, color: fg, size: 16)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: fg, size: 16),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  PopupMenuItem<ThemeMode> _item(
    ThemeMode value,
    IconData icon,
    String title,
    ThemeMode selected,
  ) {
    final active = value == selected;
    return PopupMenuItem<ThemeMode>(
      value: value,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: active ? const Color(0xFF6366F1) : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          if (active)
            const Icon(Icons.check_rounded, size: 16, color: Color(0xFF6366F1)),
        ],
      ),
    );
  }
}
