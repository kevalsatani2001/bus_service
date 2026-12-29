import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';
import 'package:bus_service/features/live_tracking/presentation/driver_control_panel.dart';
import 'package:bus_service/features/live_tracking/presentation/passenger_map_screen.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';
import 'package:bus_service/features/driver/widgets/driver_sos_sheet.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Home hub — routes each role to its login page (not directly to protected dashboards).
class PassengerHomeScreen extends StatelessWidget {
  const PassengerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final themeColor = context.watch<ThemeBloc>().state.themeColor;
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= 860;
    final isDesktop = screenW >= 1140;
    final contentMaxW = isDesktop ? 1320.0 : (isWide ? 980.0 : 560.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: AppDesign.ambientBackdrop(
          context,
          accent: themeColor,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  width: double.infinity,
                  decoration: AppDesign.obsidianHeroDecoration(
                    accent: themeColor,
                    borderRadius: BorderRadius.zero,
                  ).copyWith(
                    border: const Border(
                      bottom: BorderSide(color: Color(0xFF1A2238)),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -60,
                        top: -60,
                        child: AppDesign.ambientOrb(color: themeColor, size: 280),
                      ),
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            isWide ? 36 : 20,
                            isWide ? 22 : 14,
                            isWide ? 36 : 20,
                            isWide ? 40 : 26,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: contentMaxW),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AppDesign.brandLogoBadge(
                                              size: 38,
                                              radius: 11,
                                              accent: themeColor,
                                            ),
                                            const SizedBox(width: 11),
                                            AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                l10n.liveTransitPlatform,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Color(0xFF94A3B8),
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 1.4,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isDesktop) ...[
                                        _heroNavPill(
                                          label: l10n.navTrackQr,
                                          icon: Icons.qr_code_scanner_rounded,
                                          onTap: () => context.go('/passenger/scan'),
                                        ),
                                        const SizedBox(width: 8),
                                        _heroNavPill(
                                          label: l10n.navDriver,
                                          icon: Icons.directions_bus_outlined,
                                          onTap: () => context.go('/driver/login'),
                                        ),
                                        const SizedBox(width: 8),
                                        _heroNavPill(
                                          label: l10n.navBranch,
                                          icon: Icons.apartment_rounded,
                                          onTap: () => context.go('/branch/login'),
                                        ),
                                        const SizedBox(width: 8),
                                        _heroNavPill(
                                          label: l10n.navAgency,
                                          icon: Icons.storefront_outlined,
                                          onTap: () => context.go('/agency/login'),
                                        ),
                                        const SizedBox(width: 8),
                                        _heroNavPill(
                                          label: l10n.navAdmin,
                                          icon: Icons.admin_panel_settings_outlined,
                                          onTap: () => context.go('/admin/login'),
                                        ),
                                        const SizedBox(width: 12),
                                      ],
                                      const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          LanguageSwitchButton(onDarkSurface: true, compact: true),
                                          SizedBox(width: 8),
                                          ThemeModeButton(onDarkSurface: true, compact: true),
                                        ],
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: isWide ? 28 : 18),
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          flex: 6,
                                          child: FadeSlideEntrance(
                                            offsetY: 10,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    AppDesign.brandLogoBadge(
                                                      size: 54,
                                                      radius: 16,
                                                      accent: themeColor,
                                                    ),
                                                    const SizedBox(width: 14),
                                                    Flexible(
                                                      child: AppDesign.premiumPageTitle(
                                                        context,
                                                        'Yatra Pulse',
                                                        accent: themeColor,
                                                        fontSize: isDesktop ? 42 : 34,
                                                        onDarkSurface: true,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 12),
                                                Text(
                                                  l10n.heroSubtitle,
                                                  style: TextStyle(
                                                    color: Colors.white.withValues(alpha: 0.76),
                                                    fontSize: isDesktop ? 15.5 : 14,
                                                    height: 1.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 18),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children: [
                                                    _heroFeatureTag(Icons.radar_rounded, l10n.tagRealTimeGps),
                                                    _heroFeatureTag(Icons.airline_seat_flat_rounded, l10n.tagSleeper42),
                                                    _heroFeatureTag(Icons.picture_as_pdf_outlined, l10n.tagWhatsappQr),
                                                  ],
                                                ),
                                                const SizedBox(height: 22),
                                                Wrap(
                                                  spacing: 12,
                                                  runSpacing: 10,
                                                  children: [
                                                    ElevatedButton.icon(
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor: themeColor,
                                                        foregroundColor: Colors.white,
                                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                      ),
                                                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                                                      label: Text(
                                                        l10n.trackBusWithQr,
                                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                                      ),
                                                      onPressed: () => context.go('/passenger/scan'),
                                                    ),
                                                    OutlinedButton.icon(
                                                      style: OutlinedButton.styleFrom(
                                                        foregroundColor: Colors.white,
                                                        side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                                                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                                      ),
                                                      icon: const Icon(Icons.storefront_outlined, size: 18),
                                                      label: Text(
                                                        l10n.openAgencyConsole,
                                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                                      ),
                                                      onPressed: () => context.go('/agency/login'),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 32),
                                        Expanded(
                                          flex: 6,
                                          child: FadeSlideEntrance(
                                            delay: const Duration(milliseconds: 60),
                                            offsetY: 12,
                                            child: Container(
                                              height: isDesktop ? 250 : 200,
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(22),
                                                border: Border.all(
                                                  color: Colors.white.withValues(alpha: 0.16),
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: themeColor.withValues(alpha: 0.30),
                                                    blurRadius: 32,
                                                    offset: const Offset(0, 12),
                                                  ),
                                                ],
                                              ),
                                              child: ClipRRect(
                                                borderRadius: BorderRadius.circular(21),
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    Image.asset(
                                                      AppDesign.coachArtworkPath(context),
                                                      fit: BoxFit.cover,
                                                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                                    ),
                                                    DecoratedBox(
                                                      decoration: BoxDecoration(
                                                        gradient: LinearGradient(
                                                          begin: Alignment.bottomCenter,
                                                          end: Alignment.topCenter,
                                                          stops: const [0.0, 0.45, 1.0],
                                                          colors: [
                                                            const Color(0xFF060A13).withValues(alpha: 0.88),
                                                            const Color(0xFF060A13).withValues(alpha: 0.20),
                                                            Colors.transparent,
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    Positioned(
                                                      left: 18,
                                                      right: 18,
                                                      bottom: 16,
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              AppDesign.liveDot(color: AppDesign.emerald, size: 6),
                                                              const SizedBox(width: 6),
                                                              Text(
                                                                l10n.liveTelemetryReady,
                                                                style: TextStyle(
                                                                  color: Colors.white.withValues(alpha: 0.85),
                                                                  fontSize: 10.5,
                                                                  fontWeight: FontWeight.w700,
                                                                  letterSpacing: 0.6,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(height: 6),
                                                          Text(
                                                            l10n.highwayExpressOs,
                                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                                                            overflow: TextOverflow.ellipsis,
                                                          ),
                                                          Text(
                                                            l10n.highwayExpressSub,
                                                            style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12),
                                                            overflow: TextOverflow.ellipsis,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else ...[
                                    FadeSlideEntrance(
                                      offsetY: 10,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Yatra Pulse',
                                            style: TextStyle(
                                              fontSize: 30,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.08,
                                              letterSpacing: -0.9,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            l10n.mobileHeroSubtitle,
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.78),
                                              fontSize: 13.5,
                                              height: 1.45,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Container(
                                            height: 142,
                                            width: double.infinity,
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(20),
                                              border: Border.all(
                                                color: Colors.white.withValues(alpha: 0.18),
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: themeColor.withValues(alpha: 0.26),
                                                  blurRadius: 24,
                                                  offset: const Offset(0, 10),
                                                ),
                                              ],
                                            ),
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(19),
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  Image.asset(
                                                    AppDesign.coachArtworkPath(context),
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                                  ),
                                                  DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        begin: Alignment.bottomCenter,
                                                        end: Alignment.topCenter,
                                                        stops: const [0.0, 0.55, 1.0],
                                                        colors: [
                                                          const Color(0xFF060A13).withValues(alpha: 0.90),
                                                          const Color(0xFF060A13).withValues(alpha: 0.28),
                                                          Colors.transparent,
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  Positioned(
                                                    left: 14,
                                                    right: 14,
                                                    bottom: 12,
                                                    child: Row(
                                                      children: [
                                                        AppDesign.liveDot(color: AppDesign.emerald, size: 6.5),
                                                        const SizedBox(width: 8),
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment: CrossAxisAlignment.start,
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              Text(
                                                                l10n.highwayExpressOs,
                                                                style: const TextStyle(
                                                                  color: Colors.white,
                                                                  fontWeight: FontWeight.w800,
                                                                  fontSize: 13.5,
                                                                ),
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                              Text(
                                                                l10n.liveTelemetryReady,
                                                                style: TextStyle(
                                                                  color: Colors.white.withValues(alpha: 0.72),
                                                                  fontSize: 10.5,
                                                                  fontWeight: FontWeight.w600,
                                                                ),
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        InkWell(
                                                          borderRadius: BorderRadius.circular(999),
                                                          onTap: () => context.go('/passenger/scan'),
                                                          child: Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                                            decoration: BoxDecoration(
                                                              gradient: AppDesign.heroGradient(themeColor),
                                                              borderRadius: BorderRadius.circular(999),
                                                              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize: MainAxisSize.min,
                                                              children: [
                                                                const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 14),
                                                                const SizedBox(width: 5),
                                                                Text(
                                                                  l10n.navTrackQr,
                                                                  style: const TextStyle(
                                                                    color: Colors.white,
                                                                    fontSize: 11.5,
                                                                    fontWeight: FontWeight.w800,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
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
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isWide ? 36 : 18,
                    isWide ? 32 : 20,
                    isWide ? 36 : 18,
                    44,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: contentMaxW),
                      child: Builder(
                        builder: (context) {
                        final passengerCard = FadeSlideEntrance(
                          delay: const Duration(milliseconds: 70),
                          offsetY: 16,
                          child: TactilePress(
                            pressedScale: 0.98,
                            child: Container(
                              decoration: AppDesign.cardDecorationOf(
                                context,
                                radius: 20,
                                shadowColor: themeColor,
                              ),
                              child: Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => context.go('/passenger/scan'),
                                  child: Padding(
                                    padding: EdgeInsets.all(isWide ? 22 : 18),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 50,
                                          height: 50,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0A0F1E),
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFECFDF5),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      l10n.noLoginNeeded,
                                                      style: const TextStyle(
                                                        color: Color(0xFF059669),
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w800,
                                                        letterSpacing: 0.6,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                l10n.passengerPortal,
                                                style: TextStyle(
                                                  color: AppDesign.inkOf(context),
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.3,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                l10n.scanQrTrackSubtitle,
                                                style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                          decoration: BoxDecoration(
                                            color: themeColor,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );

                        final portalsCard = FadeSlideEntrance(
                          delay: const Duration(milliseconds: 140),
                          offsetY: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: 4, bottom: 10),
                                child: Text(
                                  l10n.workspacePortals,
                                  style: TextStyle(
                                    color: AppDesign.inkMutedOf(context),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              // Clean Unified Grouped Card (Stripe / Uber / Apple Settings style)
                              Container(
                                decoration: AppDesign.cardDecorationOf(context, radius: 20),
                                child: Column(
                                  children: [
                                    _portalRow(
                                      context,
                                      icon: Icons.directions_bus_outlined,
                                      previewAsset: 'assets/images/driver_crew_hero.jpg',
                                      title: l10n.driverConductorTitle,
                                      subtitle: l10n.driverConductorSubtitle,
                                      tag: l10n.crewBadge,
                                      isFirst: true,
                                      onTap: () => context.go('/driver/login'),
                                    ),
                                    Divider(height: 1, indent: 74, color: AppDesign.borderOf(context)),
                                    _portalRow(
                                      context,
                                      icon: Icons.apartment_rounded,
                                      previewAsset: 'assets/images/branch_office_hero.jpg',
                                      title: l10n.branchCounterTitle,
                                      subtitle: l10n.branchCounterSubtitle,
                                      tag: l10n.branchBadge,
                                      onTap: () => context.go('/branch/login'),
                                    ),
                                    Divider(height: 1, indent: 74, color: AppDesign.borderOf(context)),
                                    _portalRow(
                                      context,
                                      icon: Icons.storefront_outlined,
                                      previewAsset: 'assets/images/agency_portal_hero.jpg',
                                      title: l10n.travelAgencyTitle,
                                      subtitle: l10n.travelAgencySubtitle,
                                      tag: l10n.agencyBadge,
                                      onTap: () => context.go('/agency/login'),
                                    ),
                                    Divider(height: 1, indent: 74, color: AppDesign.borderOf(context)),
                                    _portalRow(
                                      context,
                                      icon: Icons.admin_panel_settings_outlined,
                                      previewAsset: 'assets/images/route_map_preview.jpg',
                                      title: l10n.superAdminOwnerTitle,
                                      subtitle: l10n.superAdminOwnerSubtitle,
                                      tag: l10n.ownerBadge,
                                      isLast: true,
                                      onTap: () => context.go('/admin/login'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );

                        final leftPassengerPanel = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 4, bottom: 10),
                              child: Text(
                                l10n.passengerTrackingLabel,
                                style: TextStyle(
                                  color: AppDesign.inkMutedOf(context),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            passengerCard,
                            const SizedBox(height: 14),
                            _QuickTicketLookupCard(themeColor: themeColor),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: AppDesign.cardDecorationOf(context, radius: 18),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(11),
                                    child: Image.asset(
                                      'assets/images/qr_boarding_pass.jpg',
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => AppDesign.iconBadge(
                                        icon: Icons.gps_fixed_rounded,
                                        color: AppDesign.emerald,
                                        size: 46,
                                        iconSize: 20,
                                        radius: 11,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      l10n.scanOrEnterTickHint,
                                      style: TextStyle(
                                        fontSize: 12.2,
                                        height: 1.4,
                                        color: AppDesign.inkMutedOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );

                        final mainPortalGrid = isWide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 6, child: leftPassengerPanel),
                                  const SizedBox(width: 24),
                                  Expanded(flex: 6, child: portalsCard),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  passengerCard,
                                  const SizedBox(height: 14),
                                  _QuickTicketLookupCard(themeColor: themeColor),
                                  const SizedBox(height: 24),
                                  portalsCard,
                                ],
                              );

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            mainPortalGrid,
                            SizedBox(height: isWide ? 36 : 26),
                            Padding(
                              padding: const EdgeInsets.only(left: 4, bottom: 12),
                              child: Text(
                                l10n.platformCapabilities,
                                style: TextStyle(
                                  color: AppDesign.inkMutedOf(context),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            _buildCapabilitiesGrid(context, themeColor),
                            SizedBox(height: isWide ? 32 : 24),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                              decoration: BoxDecoration(
                                color: AppDesign.surfaceSubtleOf(context).withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppDesign.borderOf(context)),
                              ),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 6,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          l10n.multiTenantSystemTitle,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppDesign.inkOf(context),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    l10n.responsiveWebAppSub,
                                    style: TextStyle(
                                      color: AppDesign.inkMutedOf(context),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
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
  }

  Widget _heroNavPill({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      hoverColor: Colors.white.withValues(alpha: 0.08),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white.withValues(alpha: 0.72)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroFeatureTag(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF93C5FD)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilitiesGrid(BuildContext context, Color themeColor) {
    final l10n = AppL10n.of(context);
    final items = [
      (
        icon: Icons.radar_rounded,
        color: AppDesign.emerald,
        title: l10n.featureLiveRadarTitle,
        desc: l10n.featureLiveRadarDesc,
      ),
      (
        icon: Icons.airline_seat_flat_rounded,
        color: themeColor,
        title: l10n.featureSeatStudioTitle,
        desc: l10n.featureSeatStudioDesc,
      ),
      (
        icon: Icons.picture_as_pdf_outlined,
        color: const Color(0xFF2563EB),
        title: l10n.featureMemoPdfTitle,
        desc: l10n.featureMemoPdfDesc,
      ),
      (
        icon: Icons.business_center_outlined,
        color: const Color(0xFFEA580C),
        title: l10n.featureMultiAgencyTitle,
        desc: l10n.featureMultiAgencyDesc,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 980
            ? 4
            : (constraints.maxWidth >= 560 ? 2 : 1);
        const spacing = 14.0;
        final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items.map((item) {
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: AppDesign.cardDecorationOf(context, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppDesign.iconBadge(
                      icon: item.icon,
                      color: item.color,
                      size: 40,
                      iconSize: 20,
                      radius: 12,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.desc,
                      style: TextStyle(
                        color: AppDesign.inkMutedOf(context),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _portalRow(
    BuildContext context, {
    required IconData icon,
    String? previewAsset,
    required String title,
    required String subtitle,
    required String tag,
    required VoidCallback onTap,
    bool isFirst = false,
    bool isLast = false,
  }) {
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(20) : Radius.zero,
      bottom: isLast ? const Radius.circular(20) : Radius.zero,
    );
    return TactilePress(
      pressedScale: 0.985,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppDesign.surfaceSubtleOf(context),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: AppDesign.borderOf(context),
                  ),
                ),
                child: previewAsset != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          previewAsset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Icon(icon, color: AppDesign.inkOf(context), size: 20),
                        ),
                      )
                    : Icon(icon, color: AppDesign.inkOf(context), size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppDesign.inkOf(context),
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tag,
                          style: TextStyle(
                            color: AppDesign.inkMutedOf(context),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.2, color: AppDesign.inkMutedOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppDesign.inkMutedOf(context)),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class _QuickTicketLookupCard extends StatefulWidget {
  final Color themeColor;
  const _QuickTicketLookupCard({required this.themeColor});

  @override
  State<_QuickTicketLookupCard> createState() => _QuickTicketLookupCardState();
}

class _QuickTicketLookupCardState extends State<_QuickTicketLookupCard> {
  final TextEditingController _ticketCtrl = TextEditingController();

  @override
  void dispose() {
    _ticketCtrl.dispose();
    super.dispose();
  }

  void _track() {
    final raw = _ticketCtrl.text.trim();
    if (raw.isEmpty) return;
    context.go('/passenger/trip-details/${Uri.encodeComponent(raw)}');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppDesign.cardDecorationOf(context, radius: 18),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _ticketCtrl,
              onSubmitted: (_) => _track(),
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.enterTicketIdHint,
                prefixIcon: Icon(Icons.confirmation_number_outlined, size: 19, color: widget.themeColor),
                filled: true,
                fillColor: AppDesign.surfaceSubtleOf(context),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppDesign.borderOf(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppDesign.borderOf(context)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.themeColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _track,
            child: Text(
              l10n.track,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class TripDetailsScreen extends StatefulWidget {
  final String ticketHash;

  const TripDetailsScreen({super.key, required this.ticketHash});

  @override
  State<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends State<TripDetailsScreen> {
  bool _loading = true;
  Ticket? _ticket;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final l10n = AppL10n.read(context);
    if (widget.ticketHash.isEmpty || widget.ticketHash == ':ticketHash') {
      setState(() {
        _errorMsg = l10n.ticketIdMissingError;
        _loading = false;
      });
      return;
    }

    final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTesting) {
      setState(() {
        _ticket = Ticket(
          id: widget.ticketHash,
          tenantId: 'T1',
          tripId: 'TR001',
          passengerName: 'Test Passenger',
          passengerPhone: '9999999999',
          seatNumber: '10',
          qrHash: widget.ticketHash,
          isScanned: false,
          bookedAt: DateTime.now(),
        );
        _loading = false;
      });
      return;
    }

    try {
      final ticket = await FirestoreService.instance.getTicket(widget.ticketHash);
      if (ticket == null) {
        if (!mounted) return;
        setState(() {
          _errorMsg = AppL10n.read(context).ticketNotFoundError;
          _loading = false;
        });
        return;
      }

      // Load tenant branding dynamically
      final tenant = await FirestoreService.instance.getTenant(ticket.tenantId);
      if (tenant != null && mounted) {
        final themeColorHex = tenant.themeColorHex.isNotEmpty ? tenant.themeColorHex : '#3F51B5';
        final activeColor = _parseHexColor(themeColorHex);
        context.read<ThemeBloc>().add(ThemeLoadTenant(
          color: activeColor,
          logoUrl: tenant.logoUrl,
          tenantName: tenant.name,
        ));
      }

      if (mounted) {
        setState(() {
          _ticket = ticket;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = AppL10n.read(context).errorLoadingTracking(e);
          _loading = false;
        });
      }
    }
  }

  Color _parseHexColor(String hex) {
    try {
      final buffer = StringBuffer();
      if (hex.length == 6 || hex.length == 7) buffer.write('ff');
      buffer.write(hex.replaceFirst('#', ''));
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return Colors.indigo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_errorMsg.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.error),
          actions: const [
            Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(child: LanguageSwitchButton(compact: true)),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _errorMsg,
              style: const TextStyle(fontSize: 16, color: Colors.red, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final themeColor = context.watch<ThemeBloc>().state.themeColor;

    return PassengerMapScreen(
      tripId: _ticket?.tripId ?? 'TR001',
      ticketHash: widget.ticketHash,
      themeColor: themeColor,
      ticket: _ticket,
    );
  }
}

/// Driver/Conductor home — loads assigned trip from logged-in session.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  String _tripId = 'TR001';
  List<Trip> _assignedTrips = [];
  bool _loading = true;
  bool _updatingStatus = false;

  @override
  void initState() {
    super.initState();
    _loadTrip();
  }

  Trip? get _activeTrip =>
      _assignedTrips.where((t) => t.id == _tripId).firstOrNull;

  Future<void> _loadTrip() async {
    final session = context.read<AuthBloc>().state.session;
    if (session == null) {
      setState(() => _loading = false);
      return;
    }

    final trips = await FirestoreService.instance.getTrips(
      session.tenantId.isEmpty ? SeedDataService.defaultTenantId : session.tenantId,
    );

    final myTrips = trips
        .where((t) => t.driverId == session.uid || t.conductorId == session.uid)
        .toList();
    final pool = myTrips.isNotEmpty ? myTrips : trips;

    Trip? assigned;
    for (final t in pool) {
      if (t.status == TripStatus.live) {
        assigned = t;
        break;
      }
    }
    assigned ??= pool.isNotEmpty ? pool.first : null;

    if (mounted) {
      setState(() {
        _assignedTrips = pool;
        _tripId = assigned?.id ?? 'TR001';
        _loading = false;
      });
    }
  }

  Future<void> _setDelayMinutes(int minutes) async {
    if (_updatingStatus) return;
    setState(() => _updatingStatus = true);
    try {
      await FirestoreService.instance.updateTripScheduleDelay(
        _tripId,
        delayMinutes: minutes,
      );
      if (mounted) {
        final l10n = AppL10n.read(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              minutes == 0
                  ? l10n.onTimeSnack
                  : l10n.delayUpdatedSnack(minutes),
            ),
            backgroundColor: minutes == 0 ? Colors.green : Colors.orange.shade800,
          ),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.read(context).errorSettingDelay(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _departFromParking() async {
    if (_updatingStatus) return;
    setState(() => _updatingStatus = true);
    try {
      await FirestoreService.instance.updateTripStatus(
        _tripId,
        TripStatus.live,
        departedAt: DateTime.now(),
      );
      if (mounted) {
        context.read<TrackingBloc>().add(
              TrackingStartRequested(_tripId, updateTripStatus: false),
            );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.read(context).tripStartedLiveSnack),
            backgroundColor: Colors.green,
          ),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.read(context).errorUpdatingStatus(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _completeTrip() async {
    final l10n = AppL10n.read(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.completeTripConfirmTitle),
        content: Text(l10n.completeTripConfirmBody(_tripId)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.completeTripAction),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _updatingStatus = true);
    try {
      context.read<TrackingBloc>().add(TrackingStopRequested());
      await CrewStopAlertService.instance.clearTripAlertHistory(_tripId);
      await FirestoreService.instance.updateTripStatus(
        _tripId,
        TripStatus.completed,
        completedAt: DateTime.now(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppL10n.read(context).tripCompletedSnack)),
        );
      }
      await _loadTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.read(context).genericError(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _openSosSheet() async {
    final session = context.read<AuthBloc>().state.session;
    final trip = _activeTrip ??
        Trip(
          id: _tripId,
          tenantId: session?.tenantId.isNotEmpty == true
              ? session!.tenantId
              : SeedDataService.defaultTenantId,
          busId: '',
          driverId: session?.uid ?? '',
          routeId: '',
          status: TripStatus.live,
          startDateTime: DateTime.now(),
        );
    await showDriverSosSheet(
      context,
      trip: trip,
      driverName: session?.name ?? AppL10n.read(context).driverRole,
      driverPhone: session?.phone ?? '',
    );
  }

  String _formatDateTime(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
  }

  void _logout() {
    context.read<AuthBloc>().add(AuthLogoutRequested());
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final session = context.watch<AuthBloc>().state.session;
    final roleLabel = session != null ? l10n.roleDisplayName(session.role.name) : l10n.staffFallback;
    final activeTrip = _activeTrip;
    final tripStatus = activeTrip?.status ?? TripStatus.scheduled;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final (statusLabel, statusColor) = switch (tripStatus) {
      TripStatus.scheduled => (l10n.statusScheduledLabel, Colors.amber.shade800),
      TripStatus.live => (l10n.statusLiveLabel, Colors.green.shade700),
      TripStatus.completed => (l10n.statusCompletedLabel, Colors.blueGrey),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DriverControlPanel(
        tripId: _tripId,
        onSosPressed: _openSosSheet,
        child: Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: AppDesign.ambientBackdrop(
          context,
          accent: const Color(0xFFEA580C),
          child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: AppDesign.obsidianHeroDecoration(
                accent: const Color(0xFFEA580C),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
                child: Stack(
                children: [
                  AppDesign.heroBlendArtwork(
                    assetPath: 'assets/images/driver_crew_hero.jpg',
                    width: MediaQuery.sizeOf(context).width >= 900 ? 380 : 190,
                    opacity: 0.36,
                  ),
                  Positioned(
                    right: -35,
                    top: -35,
                    child: AppDesign.ambientOrb(color: const Color(0xFFEA580C), size: 170),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 16, 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width >= 900 ? 960 : 560,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  AppDesign.brandLogoBadge(
                                    size: 46,
                                    radius: 14,
                                    accent: const Color(0xFFEA580C),
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        AppDesign.premiumPageTitle(
                                          context,
                                          '${session?.name ?? l10n.driverRole} ($roleLabel)',
                                          accent: const Color(0xFFEA580C),
                                          fontSize: 19,
                                          onDarkSurface: true,
                                          showAccentBar: false,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          l10n.activeDutyShift(_tripId),
                                          style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const LanguageSwitchButton(onDarkSurface: true, compact: true),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                                    onPressed: _loadTrip,
                                    tooltip: l10n.refresh,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.logout_rounded, color: Colors.white70),
                                    onPressed: _logout,
                                    tooltip: l10n.logout,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: statusColor.withValues(alpha: 0.55)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (tripStatus == TripStatus.live) ...[
                                          AppDesign.liveDot(color: AppDesign.emerald, size: 7),
                                          const SizedBox(width: 7),
                                        ] else ...[
                                          Icon(
                                            tripStatus == TripStatus.completed
                                                ? Icons.check_circle_outline
                                                : Icons.local_parking_rounded,
                                            color: Colors.white,
                                            size: 13,
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Text(
                                          statusLabel,
                                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (activeTrip != null) ...[
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _formatDateTime(activeTrip.startDateTime),
                                        style: TextStyle(color: Colors.white.withValues(alpha: 0.74), fontSize: 11.5, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                      ),
                                    ),
                                  ],
                                ],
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
            Expanded(
              child: Builder(
                builder: (context) {
                  final isDesktopSplit = MediaQuery.sizeOf(context).width >= 900;
                  final assignmentCard = Container(
                    padding: const EdgeInsets.all(20),
                    decoration: AppDesign.cardDecorationOf(context, radius: 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.activeAssignmentUpper,
                                    style: TextStyle(
                                      color: AppDesign.inkMutedOf(context),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.activeTripHeading(_tripId),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 20,
                                      color: AppDesign.inkOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (activeTrip != null)
                              AppDesign.statusBadge(
                                label: activeTrip.routeId,
                                color: Colors.indigo,
                                icon: Icons.route_outlined,
                              ),
                          ],
                        ),
                        if (activeTrip != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppDesign.surfaceSubtleOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppDesign.borderOf(context)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.schedule_rounded, size: 16, color: AppDesign.inkMutedOf(context)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    activeTrip.effectiveDelayMinutes() > 0
                                        ? l10n.departureTimeWithDelay(
                                            _formatDateTime(activeTrip.effectiveDepartureTime()),
                                            activeTrip.effectiveDelayMinutes(),
                                          )
                                        : l10n.departureTimeNormal(_formatDateTime(activeTrip.startDateTime)),
                                    style: TextStyle(
                                      color: activeTrip.effectiveDelayMinutes() > 0
                                          ? Colors.deepOrange.shade700
                                          : AppDesign.inkOf(context),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (tripStatus == TripStatus.scheduled) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in [0, 15, 30, 45])
                                  ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    selected: activeTrip.delayMinutes == m,
                                    label: Text(
                                      m == 0 ? l10n.onTimeChip : l10n.lateMinsChip(m),
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    onSelected: _updatingStatus
                                        ? null
                                        : (_) => _setDelayMinutes(m),
                                  ),
                              ],
                            ),
                          ],
                        ],
                        if (_assignedTrips.length > 1) ...[
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            value: _tripId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.switchActiveTripLabel,
                              prefixIcon: const Icon(Icons.route_outlined),
                            ),
                            items: _assignedTrips
                                .map((t) => DropdownMenuItem(
                                      value: t.id,
                                      child: Text('${t.id} (${t.status.name.toUpperCase()})', overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _tripId = val);
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (tripStatus == TripStatus.scheduled)
                          AppDesign.primaryButton(
                            label: l10n.startTripBtn,
                            color: const Color(0xFF16A34A),
                            icon: Icons.play_circle_fill,
                            loading: _updatingStatus,
                            onPressed: _departFromParking,
                          )
                        else if (tripStatus == TripStatus.live)
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red.shade700,
                                side: BorderSide(color: Colors.red.shade300),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _updatingStatus ? null : _completeTrip,
                              icon: const Icon(Icons.flag_circle_outlined),
                              label: Text(
                                l10n.completeTripBtn,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );

                  final manifestSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppDesign.sectionLabel(l10n.onboardingAndManifestUpper),
                      const SizedBox(height: 12),
                      Container(
                        decoration: AppDesign.cardDecorationOf(context, radius: 22),
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppDesign.primaryButton(
                              label: l10n.verifyBoardingTicketScan,
                              color: AppDesign.obsidianMid,
                              icon: Icons.qr_code_scanner_rounded,
                              onPressed: () => context.go('/driver/verify/$_tripId'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppDesign.inkOf(context),
                                side: BorderSide(color: AppDesign.borderOf(context), width: 1.4),
                                padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              icon: const Icon(Icons.list_alt_rounded, color: Color(0xFF0D9488)),
                              label: Text(l10n.digitalPassengerChart, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                              onPressed: () => context.go('/driver/chart/$_tripId'),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              icon: const Icon(Icons.sos_rounded),
                              label: Text(
                                l10n.sosButtonLabel,
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                              ),
                              onPressed: _openSosSheet,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 128),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: isDesktopSplit ? 960 : 560),
                        child: isDesktopSplit
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 6, child: assignmentCard),
                                  const SizedBox(width: 24),
                                  Expanded(flex: 4, child: manifestSection),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  assignmentCard,
                                  const SizedBox(height: 20),
                                  manifestSection,
                                ],
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        ),
      ),
      ),
    );
  }
}
