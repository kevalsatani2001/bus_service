import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';

/// Sleek full-bleed SaaS navigation bar rendered on Web, macOS, and Windows
/// desktop portals (replaces awkward floating utility strips above split cards).
class DesktopWebTopBar extends StatelessWidget {
  final Color accentColor;
  final String activeRoute;
  final bool showBackButton;
  final VoidCallback? onBack;

  const DesktopWebTopBar({
    super.key,
    required this.accentColor,
    this.activeRoute = '',
    this.showBackButton = true,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final isDark = AppDesign.isDark(context);
    final adaptive = AppDesign.adaptiveAccent(context, accentColor);
    final width = MediaQuery.sizeOf(context).width;
    final showPortalRail = !AppFlavorConfig.isSingleRole && width >= 1060;
    final canGoHome = !AppFlavorConfig.isSingleRole && showBackButton;

    final navTargets = <({String route, String label, IconData icon})>[
      (route: '/', label: l10n.hubBackBtn, icon: Icons.home_outlined),
      (
        route: '/passenger/scan',
        label: l10n.navTrackQr,
        icon: Icons.qr_code_scanner_rounded,
      ),
      (
        route: '/driver/login',
        label: l10n.navDriver,
        icon: Icons.directions_bus_outlined,
      ),
      (
        route: '/branch/login',
        label: l10n.navBranch,
        icon: Icons.apartment_rounded,
      ),
      (
        route: '/agency/login',
        label: l10n.navAgency,
        icon: Icons.storefront_outlined,
      ),
      (
        route: '/admin/login',
        label: l10n.navAdmin,
        icon: Icons.admin_panel_settings_outlined,
      ),
    ];

    void navigateTo(String route) {
      try {
        context.go(route);
      } catch (_) {}
    }

    return Container(
      height: 62,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: width >= 1200 ? 32 : 20),
      decoration: BoxDecoration(
        color: isDark
            ? AppDesign.obsidianMid.withValues(alpha: 0.90)
            : AppDesign.surfaceOf(context).withValues(alpha: 0.92),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : AppDesign.borderOf(context),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Left: Brand lockup + optional Back pill
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: canGoHome ? (onBack ?? () => navigateTo('/')) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppDesign.brandLogoBadge(
                    size: 32,
                    radius: 9,
                    accent: accentColor,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Yatra Pulse',
                    style: TextStyle(
                      color: AppDesign.inkOf(context),
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.liveDot(color: AppDesign.emerald, size: 6.5),
                ],
              ),
            ),
          ),
          if (canGoHome && !showPortalRail) ...[
            const SizedBox(width: 10),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onBack ?? () => navigateTo('/'),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppDesign.borderOf(context)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded,
                        size: 14, color: AppDesign.inkOf(context)),
                    const SizedBox(width: 5),
                    Text(
                      l10n.hubBackBtn,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const Spacer(),

          // Center: Enterprise Portal Switcher Rail (Multi-role Web/Desktop)
          if (showPortalRail)
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppDesign.borderOf(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: navTargets.map((item) {
                      final active = activeRoute == item.route;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: active ? null : () => navigateTo(item.route),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              gradient: active
                                  ? AppDesign.heroGradient(accentColor)
                                  : null,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 15,
                                  color: active
                                      ? Colors.white
                                      : AppDesign.inkMutedOf(context),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight:
                                        active ? FontWeight.w800 : FontWeight.w600,
                                    color: active
                                        ? Colors.white
                                        : AppDesign.inkOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),

          if (showPortalRail) const Spacer(),

          // Right: Matched Theme + Language glass pill pair
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThemeModeButton(onDarkSurface: isDark, compact: true),
              const SizedBox(width: 8),
              LanguageSwitchButton(onDarkSurface: isDark, compact: true),
              if (AppFlavorConfig.isSingleRole) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: adaptive.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: adaptive.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    AppFlavorConfig.current.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: adaptive,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
