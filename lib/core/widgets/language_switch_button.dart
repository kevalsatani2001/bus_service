import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../blocs/theme_bloc.dart';
import '../l10n/app_l10n.dart';

/// Sleek trilingual switcher (`English` / `ગુજરાતી` / `हिन्दी`) that binds to
/// [ThemeBloc] and safely shrinks out when mounted outside a [ThemeBloc] test wrapper.
class LanguageSwitchButton extends StatelessWidget {
  final bool onDarkSurface;
  final bool compact;

  const LanguageSwitchButton({
    super.key,
    this.onDarkSurface = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    ThemeBloc? bloc;
    AppLanguage currentLanguage = AppLanguage.en;
    try {
      bloc = context.read<ThemeBloc>();
      currentLanguage = context.watch<ThemeBloc>().state.language;
    } catch (_) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppL10n(currentLanguage);

    final fg = onDarkSurface
        ? Colors.white
        : (isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A));
    final pillBg = onDarkSurface
        ? Colors.white.withValues(alpha: 0.14)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFF0F172A).withValues(alpha: 0.05));
    final borderCol = onDarkSurface
        ? Colors.white.withValues(alpha: 0.24)
        : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1));

    return Tooltip(
      message: l10n.languageTooltip,
      child: PopupMenuButton<AppLanguage>(
        initialValue: currentLanguage,
        tooltip: '',
        offset: const Offset(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onSelected: (lang) => bloc?.add(ThemeLanguageChanged(lang)),
        itemBuilder: (context) => AppLanguage.values.map((lang) {
          final isSelected = lang == currentLanguage;
          return PopupMenuItem<AppLanguage>(
            value: lang,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.grey.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    lang.shortBadge,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : null,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    lang.nativeName,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
              ],
            ),
          );
        }).toList(),
        child: Container(
          height: compact ? 32 : 40,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(compact ? 10 : 12),
            border: Border.all(color: borderCol),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.translate_rounded, size: compact ? 15 : 17, color: fg),
              SizedBox(width: compact ? 4 : 6),
              Text(
                compact
                    ? currentLanguage.shortBadge
                    : currentLanguage.nativeName,
                style: TextStyle(
                  color: fg,
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 2),
                Icon(Icons.arrow_drop_down_rounded, size: 18, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
