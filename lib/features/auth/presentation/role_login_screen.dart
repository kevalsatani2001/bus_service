import 'package:flutter/material.dart';
import '../../../core/widgets/premium_form_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';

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
  
  // Agency Registration Controllers
  final _agencyNameController = TextEditingController();
  final _agencyOwnerController = TextEditingController();
  final _agencyEmailController = TextEditingController();
  final _agencyPhoneController = TextEditingController();
  final _agencyLicenseController = TextEditingController();
  final _agencyPasswordController = TextEditingController();

  // Driver Registration Controllers
  final _driverNameController = TextEditingController();
  final _driverEmailController = TextEditingController();
  final _driverPhoneController = TextEditingController();
  final _driverLicenseController = TextEditingController();
  final _driverVehicleController = TextEditingController();
  final _driverPasswordController = TextEditingController();

  // Admin Registration Controllers
  final _adminNameController = TextEditingController();
  final _adminEmailController = TextEditingController();
  final _adminPhoneController = TextEditingController();
  final _adminPasswordController = TextEditingController();

  // UI state
  bool _isRegister = false;
  bool _loading = false;
  bool _obscurePin = true;
  String? _error;
  
  // Driver agency selection state
  List<Tenant> _approvedAgencies = [];
  bool _loadingAgencies = false;
  String? _selectedAgencyId;

  @override
  void initState() {
    super.initState();
    if (widget.expectedRole == UserRole.driver) {
      _loadAgencies();
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    _agencyNameController.dispose();
    _agencyOwnerController.dispose();
    _agencyEmailController.dispose();
    _agencyPhoneController.dispose();
    _agencyLicenseController.dispose();
    _agencyPasswordController.dispose();
    _driverNameController.dispose();
    _driverEmailController.dispose();
    _driverPhoneController.dispose();
    _driverLicenseController.dispose();
    _driverVehicleController.dispose();
    _driverPasswordController.dispose();
    _adminNameController.dispose();
    _adminEmailController.dispose();
    _adminPhoneController.dispose();
    _adminPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadAgencies() async {
    setState(() => _loadingAgencies = true);
    try {
      final list = await FirestoreService.instance.getTenants();
      if (mounted) {
        setState(() {
          _approvedAgencies = list.where((t) => t.status == 'approved' || t.isActive).toList();
          _loadingAgencies = false;
          if (_approvedAgencies.isNotEmpty) {
            _selectedAgencyId = _approvedAgencies.first.id;
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAgencies = false);
    }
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

  Future<void> _registerAgency() async {
    final agencyName = _agencyNameController.text.trim();
    final ownerName = _agencyOwnerController.text.trim();
    final email = _agencyEmailController.text.trim();
    final phone = _agencyPhoneController.text.trim();
    final license = _agencyLicenseController.text.trim();
    final password = _agencyPasswordController.text.trim();

    final l10n = AppL10n.read(context);
    if (agencyName.isEmpty || ownerName.isEmpty || phone.isEmpty || license.isEmpty || password.isEmpty) {
      setState(() => _error = l10n.requiredFieldsError);
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = l10n.phone10DigitsError);
      return;
    }
    if (password.length < 6) {
      setState(() => _error = l10n.passwordMin6Error);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final tenantId = 'T${DateTime.now().millisecondsSinceEpoch % 100000}';
      final agentId = 'A${DateTime.now().millisecondsSinceEpoch % 100000}';

      final tenant = Tenant(
        id: tenantId,
        name: agencyName,
        ownerName: ownerName,
        email: email,
        phone: phone,
        businessLicenseNo: license,
        themeColorHex: '#3F51B5', // Default Indigo
        isActive: false, // Pending approval
        status: 'pending',
        createdAt: DateTime.now(),
      );

      final agent = UserStaff(
        uid: agentId,
        name: ownerName,
        phone: phone,
        role: UserRole.agent,
        tenantId: tenantId,
        email: email,
      );

      // Create auth user & staff profile first so duplicate phone doesn't leave an orphan pending tenant.
      await FirestoreService.instance.saveStaffWithPin(agent, password);
      await FirestoreService.instance.saveTenant(tenant);

      if (!mounted) return;

      setState(() {
        _loading = false;
        _isRegister = false;
        _phoneController.text = phone;
        _pinController.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppL10n.read(context).agencyRegisterSuccess),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = AppL10n.read(context).registrationFailed(e);
      });
    }
  }

  Future<void> _registerDriver() async {
    final name = _driverNameController.text.trim();
    final email = _driverEmailController.text.trim();
    final phone = _driverPhoneController.text.trim();
    final license = _driverLicenseController.text.trim();
    final vehicle = _driverVehicleController.text.trim();
    final password = _driverPasswordController.text.trim();
    final tenantId = _selectedAgencyId;

    final l10n = AppL10n.read(context);
    if (name.isEmpty || phone.isEmpty || license.isEmpty || vehicle.isEmpty || password.isEmpty || tenantId == null) {
      setState(() => _error = l10n.requiredFieldsError);
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = l10n.phone10DigitsError);
      return;
    }
    if (password.length < 6) {
      setState(() => _error = l10n.passwordMin6Error);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final driverId = 'S${DateTime.now().millisecondsSinceEpoch % 100000}';

      final driver = UserStaff(
        uid: driverId,
        name: name,
        phone: phone,
        role: UserRole.driver,
        tenantId: tenantId,
        email: email,
        licenseNumber: license,
        vehicleDetails: vehicle,
        status: 'approved', // Auto active
      );

      await FirestoreService.instance.saveStaffWithPin(driver, password);

      if (!mounted) return;

      setState(() {
        _loading = false;
        _isRegister = false;
        _phoneController.text = phone;
        _pinController.text = password;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppL10n.read(context).driverRegisterSuccess),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = AppL10n.read(context).registrationFailed(e);
      });
    }
  }

  Future<void> _registerAdmin() async {
    final name = _adminNameController.text.trim();
    final email = _adminEmailController.text.trim();
    final phone = _adminPhoneController.text.trim();
    final password = _adminPasswordController.text.trim();

    final l10n = AppL10n.read(context);
    if (name.isEmpty || phone.isEmpty || password.isEmpty) {
      setState(() => _error = l10n.requiredFieldsError);
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = l10n.phone10DigitsError);
      return;
    }
    if (password.length < 6) {
      setState(() => _error = l10n.passwordMin6Error);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final adminId = 'AD${DateTime.now().millisecondsSinceEpoch % 100000}';

      final adminStaff = UserStaff(
        uid: adminId,
        name: name,
        phone: phone,
        role: UserRole.admin,
        tenantId: '',
        email: email,
        status: 'approved',
      );

      await FirestoreService.instance.saveStaffWithPin(adminStaff, password);

      if (!mounted) return;

      setState(() {
        _loading = false;
        _isRegister = false;
        _phoneController.text = phone;
        _pinController.text = password;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppL10n.read(context).adminRegisterSuccess),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = AppL10n.read(context).registrationFailed(e);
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
      UserRole.admin => l10n.platformOwnerUpper,
    };
    final showcaseAsset = switch (widget.expectedRole) {
      UserRole.driver || UserRole.conductor =>
        'assets/images/driver_crew_hero.jpg',
      UserRole.agent => 'assets/images/agency_portal_hero.jpg',
      UserRole.admin => 'assets/images/route_map_preview.jpg',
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
      UserRole.admin => [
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
          _buildToggle(),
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
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.03),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(_isRegister),
                child: _isRegister ? _buildRegisterForm() : _buildLoginForm(),
              ),
            ),
          ),
          const SizedBox(height: 20),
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
                                          _isRegister
                                              ? l10n.newRegistrationHeading
                                              : widget.title,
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
                                          _isRegister
                                              ? l10n.fillDetailsToCreateAccount
                                              : widget.subtitle,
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
                    _isRegister ? l10n.newRegistrationHeading : widget.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRegister
                        ? l10n.fillDetailsToCreateAccount
                        : widget.subtitle,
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

  Widget _buildToggle() {
    final surface = AppDesign.surfaceOf(context);
    final subtle = AppDesign.surfaceSubtleOf(context);
    final ink = AppDesign.inkOf(context);
    final muted = AppDesign.inkMutedOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: subtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() {
                _isRegister = false;
                _error = null;
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: !_isRegister ? surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: !_isRegister
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    AppL10n.of(context).loginTab,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: !_isRegister ? ink : muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                setState(() {
                  _isRegister = true;
                  _error = null;
                });
                if (widget.expectedRole == UserRole.driver && _approvedAgencies.isEmpty) {
                  _loadAgencies();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _isRegister ? surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: _isRegister
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    AppL10n.of(context).registerTab,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: _isRegister ? AppDesign.ink : AppDesign.inkMuted,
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

  Widget _buildRegisterForm() {
    if (widget.expectedRole == UserRole.agent) {
      return _buildAgencyRegisterForm();
    } else if (widget.expectedRole == UserRole.driver) {
      return _buildDriverRegisterForm();
    } else if (widget.expectedRole == UserRole.admin) {
      return _buildAdminRegisterForm();
    }
    return const SizedBox.shrink();
  }

  Widget _buildAgencyRegisterForm() {
    final l10n = AppL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumFormSection(
          title: l10n.agencyAndOwnerSection,
          icon: Icons.business_rounded,
          accent: widget.accentColor,
          children: [
            TextField(
              controller: _agencyNameController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.agencyNameReq,
                prefixIcon: Icons.business_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _agencyOwnerController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.ownerNameReq,
                prefixIcon: Icons.person_outline,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _agencyLicenseController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.businessLicenseReq,
                prefixIcon: Icons.badge_outlined,
                accent: widget.accentColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        PremiumFormSection(
          title: l10n.accountAndSecuritySection,
          icon: Icons.verified_user_outlined,
          accent: widget.accentColor,
          children: [
            TextField(
              controller: _agencyEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: premiumInputDecoration(
                context,
                label: l10n.emailReq,
                prefixIcon: Icons.email_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _agencyPhoneController,
              keyboardType: TextInputType.phone,
              decoration: premiumInputDecoration(
                context,
                label: l10n.phoneReq,
                prefixIcon: Icons.phone_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _agencyPasswordController,
              obscureText: _obscurePin,
              keyboardType: TextInputType.number,
              decoration: premiumInputDecoration(
                context,
                label: l10n.passwordReq6,
                prefixIcon: Icons.lock_outline_rounded,
                accent: widget.accentColor,
              ).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AppDesign.primaryButton(
          label: l10n.registerAgencyBtn,
          color: widget.accentColor,
          icon: Icons.how_to_reg_rounded,
          loading: _loading,
          onPressed: _registerAgency,
        ),
      ],
    );
  }

  Widget _buildDriverRegisterForm() {
    final l10n = AppL10n.of(context);
    if (_loadingAgencies) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_approvedAgencies.isEmpty) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.noApprovedAgenciesMsg,
              style: const TextStyle(color: Colors.red, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          ElevatedButton.icon(
            onPressed: _loadAgencies,
            icon: const Icon(Icons.refresh),
            label: Text(l10n.retry),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumFormSection(
          title: l10n.crewDetailsSection,
          icon: Icons.badge_outlined,
          accent: widget.accentColor,
          children: [
            TextField(
              controller: _driverNameController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.fullNameReq,
                prefixIcon: Icons.person_outline,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _driverEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: premiumInputDecoration(
                context,
                label: l10n.emailReq,
                prefixIcon: Icons.email_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _driverPhoneController,
              keyboardType: TextInputType.phone,
              decoration: premiumInputDecoration(
                context,
                label: l10n.phoneReq,
                prefixIcon: Icons.phone_outlined,
                accent: widget.accentColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        PremiumFormSection(
          title: l10n.licenseBusLoginSection,
          icon: Icons.directions_bus_outlined,
          accent: widget.accentColor,
          children: [
            TextField(
              controller: _driverLicenseController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.driverLicenseReq,
                prefixIcon: Icons.card_membership_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _driverVehicleController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.vehicleDetailsReq,
                prefixIcon: Icons.directions_bus_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedAgencyId,
              isExpanded: true,
              decoration: premiumInputDecoration(
                context,
                label: l10n.selectAgencyReq,
                prefixIcon: Icons.business_outlined,
                accent: widget.accentColor,
              ),
              items: _approvedAgencies.map((t) {
                return DropdownMenuItem<String>(
                  value: t.id,
                  child: Text(t.name, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _selectedAgencyId = val;
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _driverPasswordController,
              obscureText: _obscurePin,
              keyboardType: TextInputType.number,
              decoration: premiumInputDecoration(
                context,
                label: l10n.passwordReq6,
                prefixIcon: Icons.lock_outline_rounded,
                accent: widget.accentColor,
              ).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AppDesign.primaryButton(
          label: l10n.registerDriverBtn,
          color: widget.accentColor,
          icon: Icons.how_to_reg_rounded,
          loading: _loading,
          onPressed: _registerDriver,
        ),
      ],
    );
  }

  Widget _buildAdminRegisterForm() {
    final l10n = AppL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumFormSection(
          title: l10n.superAdminSetupSection,
          icon: Icons.admin_panel_settings_outlined,
          accent: widget.accentColor,
          children: [
            TextField(
              controller: _adminNameController,
              decoration: premiumInputDecoration(
                context,
                label: l10n.fullNameReq,
                prefixIcon: Icons.person_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _adminEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: premiumInputDecoration(
                context,
                label: l10n.emailOpt,
                prefixIcon: Icons.email_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _adminPhoneController,
              keyboardType: TextInputType.phone,
              decoration: premiumInputDecoration(
                context,
                label: l10n.phoneReq,
                prefixIcon: Icons.phone_outlined,
                accent: widget.accentColor,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _adminPasswordController,
              obscureText: _obscurePin,
              keyboardType: TextInputType.number,
              decoration: premiumInputDecoration(
                context,
                label: l10n.passwordReq6,
                prefixIcon: Icons.lock_outline_rounded,
                accent: widget.accentColor,
              ).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AppDesign.primaryButton(
          label: l10n.registerAdminBtn,
          color: widget.accentColor,
          icon: Icons.shield_outlined,
          loading: _loading,
          onPressed: _registerAdmin,
        ),
      ],
    );
  }
}
