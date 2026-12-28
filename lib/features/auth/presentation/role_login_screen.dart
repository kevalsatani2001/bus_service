import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart'
    show premiumInputDecoration;

/// Shared login & registration UI used by Admin, Agency, and Driver portals.
class RoleLoginScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final UserRole expectedRole;
  final String successRoute;
  final List<UserRole>? alsoAllowRoles;

  const RoleLoginScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.expectedRole,
    required this.successRoute,
    this.alsoAllowRoles,
  });

  @override
  State<RoleLoginScreen> createState() => _RoleLoginScreenState();
}

class _RoleLoginScreenState extends State<RoleLoginScreen> {
  // Login Controllers
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();

  // UI state
  bool _loading = false;
  bool _obscurePin = true;
  String? _error;

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final phone = _phoneController.text.trim();
    final pin = _pinController.text.trim();

    if (phone.isEmpty || pin.isEmpty) {
      setState(() => _error = AppL10n.read(context).enterPhoneAndPin);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final bloc = context.read<AuthBloc>();
      final errMsg = await bloc.loginWithCredentials(
        phone: phone,
        pin: pin,
        expectedRole: widget.expectedRole,
        alsoAllowRoles: widget.alsoAllowRoles,
      );

      if (!mounted) return;

      if (errMsg != null) {
        setState(() {
          _loading = false;
          _error = errMsg;
        });
      } else {
        context.go(widget.successRoute);
      }
    } catch (e) {
      setState(() {
        _loading = false;
        _error = AppL10n.read(context).loginFailed(e);
      });
    }
  }



  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= 760;
    final isDesktopSplit = screenW >= 940;
    final eyebrow = switch (widget.expectedRole) {
      UserRole.driver || UserRole.conductor => l10n.crewOperationsUpper,
      UserRole.agent => l10n.agencyWorkspaceUpper,
      UserRole.admin || UserRole.subAdmin => l10n.platformOwnerUpper,
    };
    final showcaseAsset = switch (widget.expectedRole) {
      UserRole.driver || UserRole.conductor =>
        'assets/images/driver_crew_hero.jpg',
      UserRole.agent => 'assets/images/agency_portal_hero.jpg',
      UserRole.admin || UserRole.subAdmin => 'assets/images/route_map_preview.jpg',
    };
    final highlights = switch (widget.expectedRole) {
      UserRole.driver || UserRole.conductor => [
          (Icons.radar_rounded, l10n.trackingActiveTitle),
          (Icons.qr_code_scanner_rounded, l10n.verifyBoardingTicketScan),
          (Icons.list_alt_rounded, l10n.digitalPassengerChart),
        ],
      UserRole.agent => [
          (Icons.airline_seat_flat_rounded, l10n.featureSeatStudioTitle),
          (Icons.picture_as_pdf_outlined, l10n.featureMemoPdfTitle),
          (Icons.radar_rounded, l10n.featureLiveRadarTitle),
        ],
      UserRole.admin || UserRole.subAdmin => [
          (Icons.shield_rounded, l10n.platformControlCenter),
          (Icons.business_center_outlined, l10n.featureMultiAgencyTitle),
          (Icons.radar_rounded, l10n.featureLiveRadarTitle),
        ],
    };

    final isDark = AppDesign.isDark(context);

    Widget buildFormBody() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Colors.red.shade800,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
          ],
          _buildLoginForm(),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppDesign.surfaceSubtleOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppDesign.borderOf(context)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.admin_panel_settings_outlined,
                  size: 14,
                  color: AppDesign.inkMutedOf(context),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    l10n.adminManagedNotice,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppDesign.inkMutedOf(context),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 14,
                color: AppDesign.inkMutedOf(context),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n.securedMultiTenantAccess,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppDesign.inkMutedOf(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final desktopSplitView = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Clean minimalist utility bar separated from the architectural hero
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!AppFlavorConfig.isSingleRole) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => context.go('/'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.arrow_back_rounded,
                                    size: 16,
                                    color: AppDesign.inkOf(context),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    l10n.hubBackBtn,
                                    style: TextStyle(
                                      color: AppDesign.inkOf(context),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            color: AppDesign.borderOf(context),
                          ),
                        ],
                        AppDesign.brandLogoBadge(
                          size: 28,
                          radius: 8,
                          accent: widget.accentColor,
                        ),
                        const SizedBox(width: 9),
                        Text(
                          'Yatra Pulse',
                          style: TextStyle(
                            color: AppDesign.inkOf(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ThemeModeButton(onDarkSurface: isDark, compact: true),
                        const SizedBox(width: 8),
                        LanguageSwitchButton(
                            onDarkSurface: isDark, compact: true),
                      ],
                    ),
                  ],
                ),
              ),
              // Unified architectural split frame
              FadeSlideEntrance(
                offsetY: 12,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceOf(context),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.07),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.48 : 0.08),
                        blurRadius: 42,
                        offset: const Offset(0, 20),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Left 52%: full-bleed architectural visual + calm dark editorial scrim
                          Expanded(
                            flex: 11,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 500),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    showcaseAsset,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      'assets/images/hero_coach.jpg',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        stops: const [0.0, 0.42, 0.74, 1.0],
                                        colors: [
                                          const Color(0xFF060A13)
                                              .withValues(alpha: 0.14),
                                          const Color(0xFF060A13)
                                              .withValues(alpha: 0.36),
                                          const Color(0xFF060A13)
                                              .withValues(alpha: 0.84),
                                          const Color(0xFF060A13)
                                              .withValues(alpha: 0.96),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(34),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            AppDesign.liveDot(
                                              color: AppDesign.emerald,
                                              size: 7,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                eyebrow,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.85),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 1.4,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          widget.title,
                                          style: const TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: -0.6,
                                            height: 1.18,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          widget.subtitle,
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.76),
                                            fontSize: 13.5,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 22),
                                        Container(
                                          height: 1,
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                        ),
                                        const SizedBox(height: 18),
                                        for (final item in highlights)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 10),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  item.$1,
                                                  size: 16,
                                                  color: widget.accentColor,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    item.$2,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                              alpha: 0.90),
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Right 48%: spacious calm form studio
                          Expanded(
                            flex: 10,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppDesign.surfaceOf(context),
                                border: Border(
                                  left: BorderSide(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.06)
                                        : Colors.black.withValues(alpha: 0.05),
                                  ),
                                ),
                              ),
                              padding:
                                  const EdgeInsets.fromLTRB(36, 36, 36, 34),
                              child: Center(child: buildFormBody()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final mobileHeroHeader = ClipRRect(
      borderRadius: isWide ? BorderRadius.circular(24) : BorderRadius.zero,
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              showcaseAsset,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Image.asset(
                'assets/images/hero_coach.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF060A13).withValues(alpha: 0.62),
                    const Color(0xFF060A13).withValues(alpha: 0.84),
                    const Color(0xFF060A13).withValues(alpha: 0.96),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                isWide ? 24 : 18,
                isWide ? 20 : 12,
                isWide ? 24 : 18,
                isWide ? 24 : 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (!AppFlavorConfig.isSingleRole)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => context.go('/'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.arrow_back_rounded,
                                    color: Colors.white, size: 15),
                                const SizedBox(width: 5),
                                Text(
                                  l10n.hubBackBtn,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        AppDesign.brandLogoBadge(
                          size: 28,
                          radius: 8,
                          accent: widget.accentColor,
                        ),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ThemeModeButton(onDarkSurface: true, compact: true),
                          SizedBox(width: 8),
                          LanguageSwitchButton(
                              onDarkSurface: true, compact: true),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      AppDesign.liveDot(color: AppDesign.emerald, size: 6),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          eyebrow,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12.5,
                      height: 1.38,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final mobileFormCard = Container(
      decoration: AppDesign.cardDecorationOf(context, radius: 24),
      padding: const EdgeInsets.all(22),
      child: buildFormBody(),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: AppDesign.ambientBackdrop(
          context,
          accent: widget.accentColor,
          child: isDesktopSplit
              ? desktopSplitView
              : (isWide
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(28),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 500),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FadeSlideEntrance(
                                  offsetY: 10, child: mobileHeroHeader),
                              const SizedBox(height: 18),
                              FadeSlideEntrance(
                                delay: const Duration(milliseconds: 70),
                                offsetY: 18,
                                child: mobileFormCard,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          FadeSlideEntrance(
                              offsetY: 8, child: mobileHeroHeader),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                            child: FadeSlideEntrance(
                              delay: const Duration(milliseconds: 70),
                              offsetY: 18,
                              child: mobileFormCard,
                            ),
                          ),
                        ],
                      ),
                    )),
        ),
      ),
    );
  }

  Widget _buildLoginForm() {
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark ? const Color(0xFF94A3B8) : AppDesign.inkMuted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.mobileNumberUpper,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: mutedColor,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: premiumInputDecoration(
            context,
            label: l10n.mobileNumberLabel,
            prefixIcon: Icons.phone_outlined,
            accent: widget.accentColor,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.pinPasswordUpper,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: mutedColor,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _pinController,
          obscureText: _obscurePin,
          keyboardType: TextInputType.visiblePassword,
          onSubmitted: (_) => _login(),
          decoration: premiumInputDecoration(
            context,
            label: l10n.pinPassword6PlusLabel,
            prefixIcon: Icons.lock_outline_rounded,
            accent: widget.accentColor,
          ).copyWith(
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 24),
        AppDesign.primaryButton(
          label: _loading ? l10n.signingIn : l10n.signInSecurely,
          color: widget.accentColor,
          icon: Icons.arrow_forward_rounded,
          loading: _loading,
          onPressed: _login,
        ),
      ],
    );
  }
}
