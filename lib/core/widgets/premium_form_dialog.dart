import 'package:flutter/material.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Shared Ultra-Pro Obsidian Aurora modal container used for all forms across
/// Agency, Admin, and Crew portals. Supports Light & Dark mode and never triggers
/// AlertDialog intrinsic-width assertions.
class PremiumFormDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accentColor;
  final String submitLabel;
  final IconData? submitIcon;
  final String? cancelLabel;
  final bool isSubmitting;
  final String? errorText;
  final VoidCallback? onSubmit;
  final VoidCallback? onCancel;
  final Widget child;
  final double maxWidth;

  const PremiumFormDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.submitLabel,
    this.submitIcon,
    this.cancelLabel,
    this.isSubmitting = false,
    this.errorText,
    required this.onSubmit,
    this.onCancel,
    required this.child,
    this.maxWidth = 480,
  });

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isNarrow = screen.width < 500;
    final dark = AppDesign.isDark(context);
    final surface = AppDesign.surfaceOf(context);
    final border = AppDesign.borderOf(context);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 14 : 28,
        vertical: 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: screen.height * 0.88,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: border, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.55 : 0.22),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Obsidian Aurora Hero Header
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(25)),
                child: Container(
                  decoration: AppDesign.obsidianHeroDecoration(
                    accent: accentColor,
                    borderRadius: BorderRadius.zero,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -24,
                        top: -24,
                        child: AppDesign.ambientOrb(
                          color: accentColor,
                          size: 130,
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          isNarrow ? 16 : 20,
                          16,
                          isNarrow ? 12 : 16,
                          16,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            AppDesign.glowingIconBox(
                              icon: icon,
                              color: accentColor,
                              size: 44,
                              iconSize: 21,
                              radius: 13,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  if (subtitle != null &&
                                      subtitle!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle!,
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.72),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: AppL10n.of(context).close,
                              onPressed: isSubmitting
                                  ? null
                                  : (onCancel ?? () => Navigator.pop(context)),
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.10),
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Scrollable Form Body
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 16 : 20,
                    18,
                    isNarrow ? 16 : 20,
                    16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (errorText != null && errorText!.trim().isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppDesign.coral.withValues(
                              alpha: dark ? 0.18 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppDesign.coral.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppDesign.coral,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  errorText!,
                                  style: const TextStyle(
                                    color: AppDesign.coral,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      child,
                    ],
                  ),
                ),
              ),

              // 3. Pinned Bottom Action Dock
              Container(
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 16 : 20,
                  12,
                  isNarrow ? 16 : 20,
                  14,
                ),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(25)),
                  border: Border(top: BorderSide(color: border)),
                ),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: isSubmitting
                          ? null
                          : (onCancel ?? () => Navigator.pop(context)),
                      style: TextButton.styleFrom(
                        foregroundColor: AppDesign.inkMutedOf(context),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      child: Text(
                        cancelLabel ?? AppL10n.of(context).cancel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppDesign.primaryButton(
                        label: submitLabel,
                        color: accentColor,
                        icon: submitIcon ?? Icons.check_circle_outline_rounded,
                        loading: isSubmitting,
                        height: 46,
                        onPressed: isSubmitting ? null : onSubmit,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grouped subtle form card with tracked eyebrow header for clean field hierarchy.
class PremiumFormSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final List<Widget> children;

  const PremiumFormSection({
    super.key,
    required this.title,
    required this.icon,
    required this.accent,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppDesign.isDark(context);
    final adaptive = AppDesign.adaptiveAccent(context, accent);
    return Container(
      decoration: BoxDecoration(
        color: AppDesign.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark
              ? adaptive.withValues(alpha: 0.22)
              : AppDesign.borderOf(context),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : accent)
                .withValues(alpha: dark ? 0.28 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    adaptive.withValues(alpha: 0.85),
                    adaptive.withValues(alpha: 0.15),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: adaptive.withValues(alpha: dark ? 0.18 : 0.11),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: adaptive.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Icon(icon, size: 15, color: adaptive),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          title.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.05,
                            color: adaptive,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...children,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive tactile pill selector replacing dull dropdowns for 2-3 choice options.
class PremiumSegmentedOption<T> extends StatelessWidget {
  final T value;
  final List<({T value, String label, IconData icon})> options;
  final Color accent;
  final ValueChanged<T> onChanged;

  const PremiumSegmentedOption({
    super.key,
    required this.value,
    required this.options,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppDesign.isDark(context);
    final surface = AppDesign.surfaceSubtleOf(context);
    final border = AppDesign.borderOf(context);
    final inkMuted = AppDesign.inkMutedOf(context);
    final adaptive = AppDesign.adaptiveAccent(context, accent, minDarkLightness: 0.78);

    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onChanged(options[i].value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  gradient: value == options[i].value
                      ? LinearGradient(
                          colors: [
                            accent.withValues(alpha: dark ? 0.36 : 0.16),
                            adaptive.withValues(alpha: dark ? 0.18 : 0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: value == options[i].value ? null : surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: value == options[i].value ? adaptive : border,
                    width: value == options[i].value ? 1.6 : 1.0,
                  ),
                  boxShadow: value == options[i].value
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: dark ? 0.28 : 0.14),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      options[i].icon,
                      size: 17,
                      color: value == options[i].value ? adaptive : inkMuted,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        options[i].label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: value == options[i].value
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: value == options[i].value
                              ? (dark ? Colors.white : adaptive)
                              : AppDesign.inkOf(context),
                        ),
                      ),
                    ),
                    if (value == options[i].value) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.check_circle_rounded, size: 15, color: adaptive),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Consistent modern input decoration with subtle fill and high-contrast prefix icon styling.
/// Pass [label] = null when an external field header is already rendered above the input.
InputDecoration premiumInputDecoration(
  BuildContext context, {
  String? label,
  String? hint,
  required IconData prefixIcon,
  Color? accent,
  FloatingLabelBehavior? floatingLabelBehavior,
}) {
  final rawAccent = accent ?? Theme.of(context).colorScheme.primary;
  final effectiveAccent = AppDesign.adaptiveAccent(context, rawAccent);
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintMaxLines: 1,
    floatingLabelBehavior: label == null
        ? FloatingLabelBehavior.never
        : (floatingLabelBehavior ?? FloatingLabelBehavior.auto),
    filled: true,
    fillColor: AppDesign.surfaceSubtleOf(context),
    prefixIcon: Icon(prefixIcon, size: 19, color: effectiveAccent),
    prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 42),
    labelStyle: TextStyle(
      color: AppDesign.inkMutedOf(context),
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
    floatingLabelStyle: TextStyle(
      color: effectiveAccent,
      fontSize: 12.2,
      fontWeight: FontWeight.w700,
    ),
    hintStyle: TextStyle(
      color: AppDesign.inkMutedOf(context).withValues(alpha: 0.68),
      fontSize: 12.8,
      overflow: TextOverflow.ellipsis,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15.5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: AppDesign.borderOf(context)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: AppDesign.borderOf(context)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: effectiveAccent, width: 1.7),
    ),
  );
}

/// Full-screen Obsidian Aurora form page used across Agency & Admin portals so
/// users never feel cramped inside small popups, especially on mobile.
class PremiumFormScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? badgeLabel;
  final IconData icon;
  final Color accentColor;
  final String submitLabel;
  final IconData? submitIcon;
  final String? cancelLabel;
  final bool isSubmitting;
  final String? errorText;
  final VoidCallback? onSubmit;
  final VoidCallback? onCancel;
  final Widget child;
  final double maxWidth;

  const PremiumFormScreen({
    super.key,
    required this.title,
    this.subtitle,
    this.badgeLabel,
    required this.icon,
    required this.accentColor,
    required this.submitLabel,
    this.submitIcon,
    this.cancelLabel,
    this.isSubmitting = false,
    this.errorText,
    required this.onSubmit,
    this.onCancel,
    required this.child,
    this.maxWidth = 820,
  });

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isWide = screen.width >= 720;
    final dark = AppDesign.isDark(context);
    final surface = AppDesign.surfaceOf(context);
    final border = AppDesign.borderOf(context);
    final handleCancel = onCancel ?? () => Navigator.of(context).pop();

    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Full-Bleed Obsidian Aurora Hero Top Bar
          Container(
            decoration: AppDesign.obsidianHeroDecoration(
              accent: accentColor,
              borderRadius: BorderRadius.zero,
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -28,
                  top: -28,
                  child: AppDesign.ambientOrb(
                    color: accentColor,
                    size: 165,
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth + 48),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          isWide ? 24 : 14,
                          12,
                          isWide ? 24 : 14,
                          16,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: isSubmitting ? null : handleCancel,
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.11),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  color: Colors.white,
                                  size: 17,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            AppDesign.glowingIconBox(
                              icon: icon,
                              color: accentColor,
                              size: 46,
                              iconSize: 22,
                              radius: 14,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppDesign.premiumPageTitle(
                                    context,
                                    title,
                                    accent: accentColor,
                                    fontSize: 19,
                                    onDarkSurface: true,
                                    showAccentBar: false,
                                  ),
                                  if (subtitle != null &&
                                      subtitle!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle!,
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.78),
                                        fontSize: 12.2,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (badgeLabel != null &&
                                badgeLabel!.trim().isNotEmpty &&
                                screen.width >= 480) ...[
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: accentColor.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  badgeLabel!.toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Spacious Scrollable Studio Canvas
          Expanded(
            child: AppDesign.ambientBackdrop(
              context,
              accent: accentColor,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 24 : 14,
                  20,
                  isWide ? 24 : 14,
                  28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: (errorText != null &&
                                  errorText!.trim().isNotEmpty)
                              ? Container(
                                  margin: const EdgeInsets.only(bottom: 16),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppDesign.coral.withValues(
                                      alpha: dark ? 0.18 : 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppDesign.coral
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.error_outline_rounded,
                                        color: AppDesign.coral,
                                        size: 19,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          errorText!,
                                          style: const TextStyle(
                                            color: AppDesign.coral,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        FadeSlideEntrance(
                          duration: const Duration(milliseconds: 280),
                          offsetY: 14,
                          child: child,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Sticky Bottom Action Dock
          Container(
            decoration: BoxDecoration(
              color: surface,
              border: Border(top: BorderSide(color: border)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.35 : 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth + 48),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isWide ? 24 : 16,
                      12,
                      isWide ? 24 : 16,
                      12,
                    ),
                    child: Row(
                      children: [
                        OutlinedButton(
                          onPressed: isSubmitting ? null : handleCancel,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppDesign.inkMutedOf(context),
                            side: BorderSide(color: border, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                          ),
                          child: Text(
                            cancelLabel ?? context.l10n.cancel,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppDesign.primaryButton(
                            label: submitLabel,
                            color: accentColor,
                            icon: submitIcon ??
                                Icons.check_circle_outline_rounded,
                            loading: isSubmitting,
                            height: 48,
                            onPressed: isSubmitting ? null : onSubmit,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
