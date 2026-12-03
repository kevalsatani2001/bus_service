import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';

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

    final label = switch (currentMode) {
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
      ThemeMode.system => 'Auto',
    };

    return PopupMenuButton<ThemeMode>(
      tooltip: 'Switch Light / Dark Mode',
      initialValue: currentMode,
      onSelected: (mode) => bloc?.add(ThemeModeChanged(mode)),
      itemBuilder: (_) => [
        _item(
          ThemeMode.system,
          Icons.brightness_auto_rounded,
          'System (Auto)',
          currentMode,
        ),
        _item(
          ThemeMode.light,
          Icons.light_mode_rounded,
          'Light Mode',
          currentMode,
        ),
        _item(
          ThemeMode.dark,
          Icons.dark_mode_rounded,
          'Dark Mode',
          currentMode,
        ),
      ],
      child: compact
          ? Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(icon, color: fg, size: 22),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: onDarkSurface
                    ? Colors.white.withValues(alpha: 0.12)
                    : fg.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: onDarkSurface
                      ? Colors.white.withValues(alpha: 0.18)
                      : fg.withValues(alpha: 0.15),
                ),
              ),
              child: Row(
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
