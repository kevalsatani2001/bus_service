import 'package:flutter/material.dart';
import '../../../core/widgets/premium_form_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/features/auth/presentation/role_login_screen.dart';

class AdminLoginScreen extends StatelessWidget {
  const AdminLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return RoleLoginScreen(
      title: l10n.superAdminLoginTitle,
      subtitle: l10n.superAdminLoginSubtitle,
      icon: Icons.admin_panel_settings_outlined,
      accentColor: Colors.deepPurple,
      expectedRole: UserRole.admin,
      successRoute: '/admin/dashboard',
      alsoAllowRoles: const [UserRole.subAdmin],
    );
  }
}

class AgencyLoginScreen extends StatelessWidget {
  const AgencyLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return RoleLoginScreen(
      title: l10n.agencyLoginTitle,
      subtitle: l10n.agencyLoginSubtitle,
      icon: Icons.storefront_outlined,
      accentColor: Colors.teal,
      expectedRole: UserRole.agent,
      successRoute: '/agency/dashboard',
      alsoAllowRoles: const [UserRole.admin, UserRole.subAdmin],
    );
  }
}

class DriverLoginScreen extends StatelessWidget {
  const DriverLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return RoleLoginScreen(
      title: l10n.driverLoginTitle,
      subtitle: l10n.driverLoginSubtitle,
      icon: Icons.directions_bus_filled_rounded,
      accentColor: const Color(0xFFEA580C),
      expectedRole: UserRole.driver,
      successRoute: '/driver/home',
      alsoAllowRoles: const [UserRole.conductor],
    );
  }
}

/// Super Admin dashboard — add agencies, staff, view platform stats.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _tabIndex = 0;
  List<Tenant> _tenants = [];
  List<UserStaff> _allStaff = [];
  int _totalTicketCount = 0;
  bool _loading = true;

  // Filter states for driver management
  String? _selectedFilterAgencyId; // null = 'All Agencies'
  String _driverSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    final fs = FirestoreService.instance;
    final results = await Future.wait([
      fs.getTenants(forceRefresh: forceRefresh),
      fs.getAllStaff(forceRefresh: forceRefresh),
      fs.getTicketCount(forceRefresh: forceRefresh),
    ]);
    if (mounted) {
      setState(() {
        _tenants = results[0] as List<Tenant>;
        _allStaff = results[1] as List<UserStaff>;
        _totalTicketCount = results[2] as int;
        _loading = false;
      });
    }
  }

  void _logout() {
    context.read<AuthBloc>().add(AuthLogoutRequested());
    context.go('/');
  }

  Future<void> _approveAgency(String tenantId) async {
    setState(() => _loading = true);
    await FirestoreService.instance.updateTenantStatus(tenantId, 'approved');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppL10n.read(context).agencyApprovedSnack)),
      );
    }
  }

  Future<void> _blockAgency(String tenantId) async {
    setState(() => _loading = true);
    await FirestoreService.instance.updateTenantStatus(tenantId, 'blocked');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppL10n.read(context).agencyBlockedSnack)),
      );
    }
  }

  Future<void> _unblockAgency(String tenantId) async {
    setState(() => _loading = true);
    await FirestoreService.instance.updateTenantStatus(tenantId, 'approved');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppL10n.read(context).agencyUnblockedSnack)),
      );
    }
  }

  Future<void> _deleteAgency(String tenantId) async {
    final l10n = AppL10n.read(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteAgencyTitle),
        content: Text(l10n.deleteAgencyBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _loading = true);
      await FirestoreService.instance.deleteTenant(tenantId);
      await _load();
    }
  }

  Future<void> _deleteStaff(String uid) async {
    final l10n = AppL10n.read(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteUserTitle),
        content: Text(l10n.deleteUserBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _loading = true);
      await FirestoreService.instance.deleteStaff(uid);
      await _load();
    }
  }

  Future<void> _showAddAgencyDialog() async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final licenseCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: '123456');
    var colorHex = '#3F51B5';
    var autoApprove = true;
    var saving = false;
    String? dialogError;

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            Color parseHex(String hex) {
              final cleaned = hex.replaceAll('#', '').trim();
              if (cleaned.length == 6) {
                return Color(int.tryParse('0xFF$cleaned') ?? 0xFF3F51B5);
              }
              return const Color(0xFF3F51B5);
            }
            final accent = parseHex(colorHex);
            const colorOptions = [
              (hex: '#3F51B5', name: 'Indigo'),
              (hex: '#009688', name: 'Teal'),
              (hex: '#E91E63', name: 'Pink'),
              (hex: '#FF5722', name: 'Orange'),
            ];
            final l10n = AppL10n.of(ctx);
            return PremiumFormScreen(
              title: l10n.addAgencyDialogTitle,
              subtitle: l10n.addAgencyDialogSubtitle,
              badgeLabel: l10n.newAgencyBadge,
              icon: Icons.storefront_rounded,
            accentColor: accent,
            submitLabel: l10n.createAgencyBtn,
            submitIcon: Icons.add_business_rounded,
            isSubmitting: saving,
            errorText: dialogError,
            onCancel: () => Navigator.pop(ctx),
            onSubmit: () async {
              if (nameCtrl.text.trim().isEmpty ||
                  ownerCtrl.text.trim().isEmpty ||
                  phoneCtrl.text.trim().isEmpty ||
                  licenseCtrl.text.trim().isEmpty) {
                setDialogState(() => dialogError = l10n.requiredFieldsError);
                return;
              }
              if (passwordCtrl.text.trim().length < 6) {
                setDialogState(() => dialogError = l10n.passwordMin6Error);
                return;
              }

              setDialogState(() {
                saving = true;
                dialogError = null;
              });

              try {
                final tenantId = 'T${DateTime.now().millisecondsSinceEpoch % 100000}';
                final agentId = 'A${DateTime.now().millisecondsSinceEpoch % 100000}';

                final tenant = Tenant(
                  id: tenantId,
                  name: nameCtrl.text.trim(),
                  ownerName: ownerCtrl.text.trim(),
                  email: emailCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  businessLicenseNo: licenseCtrl.text.trim(),
                  themeColorHex: colorHex,
                  isActive: autoApprove,
                  status: autoApprove ? 'approved' : 'pending',
                  createdAt: DateTime.now(),
                );

                final agent = UserStaff(
                  uid: agentId,
                  name: ownerCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  role: UserRole.agent,
                  tenantId: tenantId,
                  email: emailCtrl.text.trim(),
                );

                await FirestoreService.instance.saveStaffWithPin(agent, passwordCtrl.text.trim());
                await FirestoreService.instance.saveTenant(tenant);

                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                setDialogState(() {
                  saving = false;
                  dialogError = e.toString().replaceFirst('Exception: ', '');
                });
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PremiumFormSection(
                  title: l10n.agencyAndOwnerSection,
                  icon: Icons.business_outlined,
                  accent: accent,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.agencyNameReq,
                        prefixIcon: Icons.storefront_outlined,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ownerCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.ownerNameReq,
                        prefixIcon: Icons.person_outline,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: licenseCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.businessLicenseReq,
                        prefixIcon: Icons.badge_outlined,
                        accent: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: l10n.loginAndContactSection,
                  icon: Icons.lock_outline_rounded,
                  accent: accent,
                  children: [
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.emailLabel,
                        prefixIcon: Icons.email_outlined,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.phoneLoginReq,
                        prefixIcon: Icons.phone_outlined,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passwordCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.passwordReq6,
                        prefixIcon: Icons.key_outlined,
                        accent: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: l10n.brandingAndApprovalSection,
                  icon: Icons.palette_outlined,
                  accent: accent,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: colorOptions.map((c) {
                        final selected = colorHex.toUpperCase() == c.hex;
                        final swatch = parseHex(c.hex);
                        return InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () => setDialogState(() => colorHex = c.hex),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? swatch.withValues(alpha: isDark ? 0.25 : 0.12)
                                  : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: selected ? swatch : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                                width: selected ? 1.6 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(color: swatch, shape: BoxShape.circle),
                                  child: selected
                                      ? const Icon(Icons.check, size: 10, color: Colors.white)
                                      : null,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  c.name,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                    color: selected
                                        ? (isDark ? Colors.white : swatch)
                                        : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: SwitchListTile(
                        dense: true,
                        title: Text(
                          l10n.autoApproveAgency,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(l10n.directlyActivateAgency, style: const TextStyle(fontSize: 11.5)),
                        activeColor: accent,
                        value: autoApprove,
                        onChanged: (v) => setDialogState(() => autoApprove = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
    );
  }

  Future<void> _showAddStaffDialog() async {
    String? tenantId = _tenants.isNotEmpty ? _tenants.first.id : null;
    var role = UserRole.driver;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final licenseCtrl = TextEditingController();
    final vehicleCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '123456');
    var saving = false;
    String? dialogError;

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            const staffAccent = Color(0xFF4F46E5);
            final l10n = AppL10n.of(ctx);
            return PremiumFormScreen(
              title: l10n.addStaffDialogTitle,
              subtitle: l10n.addStaffDialogSubtitle,
              badgeLabel: l10n.newCrewBadge,
              icon: Icons.group_add_rounded,
            accentColor: staffAccent,
            submitLabel: l10n.saveStaffBtn,
            submitIcon: Icons.person_add_alt_1_rounded,
            isSubmitting: saving,
            errorText: dialogError,
            onCancel: () => Navigator.pop(ctx),
            onSubmit: () async {
              if (tenantId == null || phoneCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) {
                setDialogState(() => dialogError = l10n.requiredFieldsError);
                return;
              }
              if (role == UserRole.driver && (licenseCtrl.text.trim().isEmpty || vehicleCtrl.text.trim().isEmpty)) {
                setDialogState(() => dialogError = l10n.licenseVehicleRequiredForDrivers);
                return;
              }
              if (pinCtrl.text.trim().length < 6) {
                setDialogState(() => dialogError = l10n.passwordMin6Error);
                return;
              }

              setDialogState(() {
                saving = true;
                dialogError = null;
              });

              try {
                final staff = UserStaff(
                  uid: 'S${DateTime.now().millisecondsSinceEpoch % 100000}',
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  role: role,
                  tenantId: tenantId!,
                  email: emailCtrl.text.trim(),
                  licenseNumber: role == UserRole.driver ? licenseCtrl.text.trim() : null,
                  vehicleDetails: role == UserRole.driver ? vehicleCtrl.text.trim() : null,
                  status: 'approved',
                );

                await FirestoreService.instance.saveStaffWithPin(staff, pinCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                setDialogState(() {
                  saving = false;
                  dialogError = e.toString().replaceFirst('Exception: ', '');
                });
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PremiumFormSection(
                  title: l10n.agencyAndRoleSection,
                  icon: Icons.apartment_rounded,
                  accent: staffAccent,
                  children: [
                    DropdownButtonFormField<String>(
                      value: tenantId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.agency,
                        prefixIcon: Icons.business_outlined,
                        accent: staffAccent,
                      ),
                      items: _tenants
                          .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) => setDialogState(() => tenantId = v),
                    ),
                    const SizedBox(height: 12),
                    PremiumSegmentedOption<UserRole>(
                      value: role,
                      accent: staffAccent,
                      options: [
                        (value: UserRole.driver, label: l10n.driver, icon: Icons.drive_eta_outlined),
                        (value: UserRole.conductor, label: l10n.conductor, icon: Icons.confirmation_num_outlined),
                        (value: UserRole.agent, label: l10n.agent, icon: Icons.support_agent_outlined),
                      ],
                      onChanged: (v) => setDialogState(() => role = v),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: l10n.staffIdentityAccessSection,
                  icon: Icons.badge_outlined,
                  accent: staffAccent,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.nameReq,
                        prefixIcon: Icons.person_outline,
                        accent: staffAccent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.mobileReq,
                        prefixIcon: Icons.phone_outlined,
                        accent: staffAccent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.emailLabel,
                        prefixIcon: Icons.email_outlined,
                        accent: staffAccent,
                      ),
                    ),
                    if (role == UserRole.driver) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: licenseCtrl,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.licenseNumberReq,
                          prefixIcon: Icons.card_membership_outlined,
                          accent: staffAccent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: vehicleCtrl,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.vehicleNumberReq,
                          prefixIcon: Icons.directions_bus_outlined,
                          accent: staffAccent,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: pinCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: l10n.passwordReq6,
                        prefixIcon: Icons.lock_outline_rounded,
                        accent: staffAccent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
    );
  }

  bool get _isOwnerAdmin {
    try {
      return context.watch<AuthBloc>().state.role != UserRole.subAdmin;
    } catch (_) {
      return true;
    }
  }

  Future<void> _showAddSubAdminDialog() async {
    if (!_isOwnerAdmin) return;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '123456');
    var saving = false;
    String? dialogError;

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            const subAccent = Colors.deepPurple;
            final l10n = AppL10n.of(ctx);
            return PremiumFormScreen(
              title: l10n.subAdminDialogTitle,
              subtitle: l10n.subAdminDialogSubtitle,
              badgeLabel: l10n.subAdminRole.toUpperCase(),
              icon: Icons.admin_panel_settings_rounded,
              accentColor: subAccent,
              submitLabel: l10n.addSubAdmin,
              submitIcon: Icons.shield_rounded,
              isSubmitting: saving,
              errorText: dialogError,
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () async {
                if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                  setDialogState(() => dialogError = l10n.requiredFieldsError);
                  return;
                }
                if (pinCtrl.text.trim().length < 6) {
                  setDialogState(() => dialogError = l10n.passwordMin6Error);
                  return;
                }
                setDialogState(() {
                  saving = true;
                  dialogError = null;
                });
                try {
                  final subAdmin = UserStaff(
                    uid: 'SA${DateTime.now().millisecondsSinceEpoch % 100000}',
                    name: nameCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    role: UserRole.subAdmin,
                    tenantId: '',
                    email: emailCtrl.text.trim(),
                    status: 'approved',
                  );
                  await FirestoreService.instance
                      .saveStaffWithPin(subAdmin, pinCtrl.text.trim());
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.subAdminCreatedSnack)),
                    );
                  }
                  _load();
                } catch (e) {
                  setDialogState(() {
                    saving = false;
                    dialogError = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: PremiumFormSection(
                title: l10n.staffIdentityAccessSection,
                icon: Icons.badge_outlined,
                accent: subAccent,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.nameReq,
                      prefixIcon: Icons.person_outline,
                      accent: subAccent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.mobileReq,
                      prefixIcon: Icons.phone_outlined,
                      accent: subAccent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.emailLabel,
                      prefixIcon: Icons.email_outlined,
                      accent: subAccent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pinCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.passwordReq6,
                      prefixIcon: Icons.lock_outline_rounded,
                      accent: subAccent,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String userName = 'Admin';
    try {
      final name = context.watch<AuthBloc>().state.userName;
      if (name != null) userName = name;
    } catch (_) {}

    final isMobile = MediaQuery.of(context).size.width < 760;

    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: AppDesign.obsidianHeroDecoration(
            accent: Colors.deepPurple,
            borderRadius: BorderRadius.zero,
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppDesign.brandLogoBadge(
              size: 32,
              radius: 9,
              accent: Colors.deepPurple,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(AppL10n.of(context).superAdminPanel, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        backgroundColor: AppDesign.obsidian,
        foregroundColor: Colors.white,
        actions: [
          const ThemeModeButton(onDarkSurface: true, compact: true),
          const SizedBox(width: 6),
          const LanguageSwitchButton(onDarkSurface: true, compact: true),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _load(forceRefresh: true),
            tooltip: AppL10n.of(context).refresh,
          ),
          if (!isMobile)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      userName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(icon: const Icon(Icons.logout_rounded), onPressed: _logout, tooltip: AppL10n.of(context).logout),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : isMobile
              ? AppDesign.ambientBackdrop(
                  context,
                  accent: Colors.deepPurple,
                  child: _buildTab(),
                )
              : Row(
                  children: [
                    NavigationRail(
                      backgroundColor: AppDesign.obsidian,
                      selectedIndex: _tabIndex,
                      onDestinationSelected: (i) => setState(() => _tabIndex = i),
                      labelType: NavigationRailLabelType.all,
                      indicatorColor: Colors.deepPurple.withValues(alpha: 0.35),
                      selectedIconTheme: const IconThemeData(color: Colors.white),
                      unselectedIconTheme: const IconThemeData(color: Color(0xFF94A3B8)),
                      selectedLabelTextStyle: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                      ),
                      unselectedLabelTextStyle: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                      destinations: [
                        NavigationRailDestination(icon: const Icon(Icons.dashboard_rounded), label: Text(AppL10n.of(context).overviewTab)),
                        NavigationRailDestination(icon: const Icon(Icons.business_rounded), label: Text(AppL10n.of(context).agenciesTab)),
                        NavigationRailDestination(icon: const Icon(Icons.people_rounded), label: Text(AppL10n.of(context).driversTab)),
                        if (_isOwnerAdmin)
                          NavigationRailDestination(icon: const Icon(Icons.admin_panel_settings_rounded), label: Text(AppL10n.of(context).subAdminsTab)),
                      ],
                    ),
                    Expanded(
                      child: AppDesign.ambientBackdrop(
                        context,
                        accent: Colors.deepPurple,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1600),
                            child: SizedBox(
                              width: double.infinity,
                              child: _buildTab(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: isMobile
          ? Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppDesign.borderOf(context))),
              ),
              child: NavigationBar(
                selectedIndex: _tabIndex,
                onDestinationSelected: (i) => setState(() => _tabIndex = i),
                destinations: [
                  NavigationDestination(icon: const Icon(Icons.dashboard_rounded), label: AppL10n.of(context).overviewTab),
                  NavigationDestination(icon: const Icon(Icons.business_rounded), label: AppL10n.of(context).agenciesTab),
                  NavigationDestination(icon: const Icon(Icons.people_rounded), label: AppL10n.of(context).driversTab),
                  if (_isOwnerAdmin)
                    NavigationDestination(icon: const Icon(Icons.admin_panel_settings_rounded), label: AppL10n.of(context).subAdminsTab),
                ],
              ),
            )
          : null,
      floatingActionButton: _tabIndex == 1
          ? FloatingActionButton.extended(
              onPressed: _showAddAgencyDialog,
              icon: const Icon(Icons.add_business_rounded),
              label: Text(AppL10n.of(context).addAgency),
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
            )
          : _tabIndex == 2
              ? FloatingActionButton.extended(
                  onPressed: _showAddStaffDialog,
                  icon: const Icon(Icons.person_add_rounded),
                  label: Text(AppL10n.of(context).addStaffDriver),
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                )
              : (_tabIndex == 3 && _isOwnerAdmin)
                  ? FloatingActionButton.extended(
                      onPressed: _showAddSubAdminDialog,
                      icon: const Icon(Icons.shield_rounded),
                      label: Text(AppL10n.of(context).addSubAdmin),
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                    )
                  : null,
    );
  }

  Widget _buildTab() {
    switch (_tabIndex) {
      case 0:
        return _overviewTab();
      case 1:
        return _agenciesTab();
      case 2:
        return _driverTab();
      case 3:
        return _isOwnerAdmin ? _subAdminsTab() : _overviewTab();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _overviewTab() {
    final l10n = AppL10n.of(context);
    final totalDrivers = _allStaff.where((s) => s.role == UserRole.driver).length;
    final totalRevenue = _totalTicketCount * 350;
    final isMobile = MediaQuery.of(context).size.width < 600;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            decoration: AppDesign.obsidianHeroDecoration(
              accent: Colors.deepPurple,
              borderRadius: BorderRadius.circular(26),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Stack(
                children: [
                  AppDesign.heroBlendArtwork(
                    assetPath: 'assets/images/route_map_preview.jpg',
                    width: isMobile ? 190 : 380,
                    opacity: 0.45,
                  ),
                  Positioned(
                    right: -30,
                    top: -30,
                    child: AppDesign.ambientOrb(color: Colors.deepPurple, size: 170),
                  ),
                  Padding(
                    padding: EdgeInsets.all(isMobile ? 20 : 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppDesign.statusBadge(
                          label: l10n.platformControlCenter,
                          color: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          icon: Icons.shield_rounded,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l10n.platformOverview,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.6),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.adminOverviewSubtitle,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 420
                  ? 1
                  : (constraints.maxWidth < 760 ? 2 : 4);
              final cardWidth = (constraints.maxWidth - (16 * (cols - 1))) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _statCard(l10n.totalAgencies, '${_tenants.length}', Icons.business_rounded, Colors.teal, cardWidth),
                  _statCard(l10n.totalDrivers, '$totalDrivers', Icons.directions_bus_rounded, Colors.orange, cardWidth),
                  _statCard(l10n.totalBookings, '$_totalTicketCount', Icons.confirmation_number_rounded, Colors.blue, cardWidth),
                  _statCard(l10n.totalRevenue, '₹$totalRevenue', Icons.currency_rupee_rounded, Colors.green, cardWidth),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            decoration: AppDesign.cardDecorationOf(context, radius: 22, shadowColor: Colors.deepPurple),
            padding: EdgeInsets.all(isMobile ? 18 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppDesign.iconBadge(icon: Icons.auto_awesome_rounded, color: Colors.deepPurple, size: 38, iconSize: 19, radius: 11),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(l10n.quickGuideTitle, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: AppDesign.inkOf(context))),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _guideRow('1', l10n.quickGuide1),
                const SizedBox(height: 8),
                _guideRow('2', l10n.quickGuide2),
                const SizedBox(height: 8),
                _guideRow('3', l10n.quickGuide3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _guideRow(String num, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Colors.deepPurple.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              num,
              style: const TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(color: AppDesign.inkOf(context), fontSize: 13, height: 1.4, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color, double width) {
    return SizedBox(
      width: width,
      child: Container(
        decoration: AppDesign.cardDecorationOf(context, radius: 20, shadowColor: color),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppDesign.iconBadge(icon: icon, color: color, size: 44, iconSize: 22),
                AppDesign.statusBadge(label: AppL10n.of(context).liveBadge, color: color),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              value,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppDesign.inkOf(context), letterSpacing: -0.5),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 13, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _agenciesTab() {
    final pendingAgencies = _tenants.where((t) => t.status == 'pending').toList();
    final approvedAgencies = _tenants.where((t) => t.status == 'approved' || t.isActive).toList();
    final blockedAgencies = _tenants.where((t) => t.status == 'blocked').toList();
    final isMobile = MediaQuery.of(context).size.width < 600;

    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: EdgeInsets.fromLTRB(isMobile ? 16 : 24, isMobile ? 16 : 24, isMobile ? 16 : 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(AppL10n.of(context).agenciesManagement, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  ElevatedButton.icon(
                    onPressed: _showAddAgencyDialog,
                    icon: const Icon(Icons.add),
                    label: Text(AppL10n.of(context).addAgency),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: AppL10n.of(context).pendingApprovalTab),
                Tab(text: AppL10n.of(context).approvedTab),
                Tab(text: AppL10n.of(context).blockedTab),
              ],
              labelColor: Colors.deepPurple,
              unselectedLabelColor: Colors.grey,
              indicatorColor: Colors.deepPurple,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAgencyList(pendingAgencies, AppL10n.of(context).noPendingApprovals),
                  _buildAgencyList(approvedAgencies, AppL10n.of(context).noApprovedAgencies),
                  _buildAgencyList(blockedAgencies, AppL10n.of(context).noBlockedAgencies),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgencyList(List<Tenant> list, String emptyMessage) {
    if (list.isEmpty) {
      return Center(
        child: Text(emptyMessage, style: TextStyle(color: Colors.grey.shade500, fontSize: 15)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 820 ? 2 : 1;
        const spacing = 14.0;
        final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 84),
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: list.map((t) {
              final agencyStaff = _allStaff.where((s) => s.tenantId == t.id).toList();
              final agent = agencyStaff.where((s) => s.role == UserRole.agent).firstOrNull;
              final tColor = _parseColor(t.themeColorHex);

              return SizedBox(
                width: cardWidth,
                child: Container(
                  decoration: AppDesign.cardDecorationOf(context, radius: 20, shadowColor: tColor),
                  child: ExpansionTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    leading: AppDesign.glowingIconBox(
                      icon: Icons.storefront_rounded,
                      color: tColor,
                      size: 44,
                      iconSize: 21,
                      radius: 13,
                    ),
                    title: Text(
                      t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context)),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('ID: ${t.id}', style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12, fontWeight: FontWeight.w600)),
                          AppDesign.statusBadge(
                            label: t.status.toUpperCase(),
                            color: t.status == 'approved'
                                ? Colors.green.shade700
                                : (t.status == 'blocked' ? Colors.red.shade700 : Colors.orange.shade800),
                          ),
                        ],
                      ),
                    ),
                    childrenPadding: const EdgeInsets.all(16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
              Wrap(
                spacing: 16,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppL10n.of(context).ownerNameVal(t.ownerName ?? AppL10n.of(context).naLabel), style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(AppL10n.of(context).emailVal(t.email ?? AppL10n.of(context).naLabel)),
                      Text(AppL10n.of(context).phoneLoginVal(t.phone ?? agent?.phone ?? AppL10n.of(context).naLabel)),
                      Text(AppL10n.of(context).licenseNoVal(t.businessLicenseNo ?? AppL10n.of(context).naLabel)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppL10n.of(context).staffMembersCount(agencyStaff.length)),
                      Text(AppL10n.of(context).createdDateLabel('${t.createdAt.day}/${t.createdAt.month}/${t.createdAt.year}')),
                    ],
                  ),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (t.status == 'pending') ...[
                    if (_isOwnerAdmin)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                        onPressed: () => _deleteAgency(t.id),
                        icon: const Icon(Icons.delete),
                        label: Text(AppL10n.of(context).rejectAndDelete),
                      ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: () => _approveAgency(t.id),
                      icon: const Icon(Icons.check),
                      label: Text(AppL10n.of(context).approve),
                    ),
                  ] else if (t.status == 'approved') ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.orange),
                      onPressed: () => _blockAgency(t.id),
                      icon: const Icon(Icons.block),
                      label: Text(AppL10n.of(context).block),
                    ),
                    if (_isOwnerAdmin)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => _deleteAgency(t.id),
                        icon: const Icon(Icons.delete),
                        label: Text(AppL10n.of(context).delete),
                      ),
                  ] else if (t.status == 'blocked') ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: () => _unblockAgency(t.id),
                      icon: const Icon(Icons.check),
                      label: Text(AppL10n.of(context).unblockAndApprove),
                    ),
                    if (_isOwnerAdmin)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => _deleteAgency(t.id),
                        icon: const Icon(Icons.delete),
                        label: Text(AppL10n.of(context).delete),
                      ),
                  ],
                ],
              )
            ],
          ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _driverTab() {
    final drivers = _allStaff
        .where((s) => s.role == UserRole.driver || s.role == UserRole.conductor)
        .toList();
    final isMobile = MediaQuery.of(context).size.width < 640;

    // Filter drivers
    final filteredDrivers = drivers.where((d) {
      final matchesAgency = _selectedFilterAgencyId == null || d.tenantId == _selectedFilterAgencyId;
      final matchesSearch = d.name.toLowerCase().contains(_driverSearchQuery.toLowerCase()) || d.phone.contains(_driverSearchQuery);
      return matchesAgency && matchesSearch;
    }).toList();

    final l10n = AppL10n.of(context);
    final agencyDropdown = DropdownButtonFormField<String?>(
      value: _selectedFilterAgencyId,
      isExpanded: true,
      decoration: InputDecoration(labelText: l10n.filterByAgency, border: const OutlineInputBorder()),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text(l10n.allAgencies, overflow: TextOverflow.ellipsis)),
        ..._tenants.where((t) => t.status == 'approved' || t.isActive).map((t) => DropdownMenuItem<String?>(
              value: t.id,
              child: Text(t.name, overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: (val) => setState(() => _selectedFilterAgencyId = val),
    );

    final searchField = TextField(
      decoration: InputDecoration(
        labelText: l10n.searchByNameOrPhone,
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
      ),
      onChanged: (val) => setState(() => _driverSearchQuery = val),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(isMobile ? 16 : 24, isMobile ? 16 : 24, isMobile ? 16 : 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(l10n.driversManagement, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ElevatedButton.icon(
                  onPressed: _showAddStaffDialog,
                  icon: const Icon(Icons.person_add),
                  label: Text(l10n.addDriver),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (isMobile) ...[
            agencyDropdown,
            const SizedBox(height: 12),
            searchField,
          ] else
            Row(
              children: [
                Expanded(flex: 2, child: agencyDropdown),
                const SizedBox(width: 16),
                Expanded(flex: 3, child: searchField),
              ],
            ),
          const SizedBox(height: 16),
          Expanded(
            child: filteredDrivers.isEmpty
                ? Center(child: Text(l10n.noDriversFound))
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 900
                          ? 3
                          : (constraints.maxWidth >= 580 ? 2 : 1);
                      const spacing = 14.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 84),
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: filteredDrivers.map((driver) {
                            final agencyName = _tenants
                                    .where((t) => t.id == driver.tenantId)
                                    .map((t) => t.name)
                                    .firstOrNull ??
                                driver.tenantId;

                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                decoration: AppDesign.cardDecorationOf(context, radius: 20, shadowColor: Colors.deepOrange),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  leading: AppDesign.iconBadge(
                                    icon: Icons.directions_bus_rounded,
                                    color: Colors.deepOrange,
                                    size: 46,
                                    iconSize: 22,
                                    radius: 14,
                                  ),
                                  title: Text(
                                    driver.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context)),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      l10n.driverRowSubtitle(
                                        driver.phone,
                                        agencyName,
                                        driver.licenseNumber ?? l10n.naLabel,
                                        driver.vehicleDetails ?? l10n.naLabel,
                                      ),
                                      style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.2, height: 1.35),
                                    ),
                                  ),
                                  isThreeLine: true,
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                    onPressed: () => _deleteStaff(driver.uid),
                                    tooltip: l10n.removeDriverTooltip,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _subAdminsTab() {
    final subAdmins =
        _allStaff.where((s) => s.role == UserRole.subAdmin).toList();
    final l10n = AppL10n.of(context);
    final isMobile = MediaQuery.of(context).size.width < 640;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 16 : 24,
        isMobile ? 16 : 24,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  l10n.subAdminsManagement,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                ElevatedButton.icon(
                  onPressed: _showAddSubAdminDialog,
                  icon: const Icon(Icons.shield_rounded),
                  label: Text(l10n.addSubAdmin),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: subAdmins.isEmpty
                ? Center(child: Text(l10n.noSubAdminsFound))
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 84),
                    itemCount: subAdmins.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final sa = subAdmins[i];
                      return Container(
                        decoration: AppDesign.cardDecorationOf(
                          context,
                          radius: 18,
                          shadowColor: Colors.deepPurple,
                        ),
                        child: ListTile(
                          leading: AppDesign.iconBadge(
                            icon: Icons.admin_panel_settings_rounded,
                            color: Colors.deepPurple,
                            size: 44,
                            iconSize: 22,
                            radius: 12,
                          ),
                          title: Text(
                            sa.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                          subtitle: Text(
                            '${sa.phone}${(sa.email ?? '').isNotEmpty ? " • ${sa.email}" : ""}',
                            style: TextStyle(color: AppDesign.inkMutedOf(context)),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                            onPressed: () => _deleteStaff(sa.uid),
                            tooltip: l10n.delete,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', 'FF'), radix: 16));
    } catch (_) {
      return Colors.indigo;
    }
  }
}
