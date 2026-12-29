import 'package:flutter/material.dart';
import '../../../core/widgets/premium_form_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/notices_panel.dart';
import 'package:bus_service/core/widgets/translated_text.dart';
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
      alsoAllowRoles: const [UserRole.branch, UserRole.admin, UserRole.subAdmin],
    );
  }
}

class BranchLoginScreen extends StatelessWidget {
  const BranchLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return RoleLoginScreen(
      title: l10n.branchLoginTitle,
      subtitle: l10n.branchLoginSubtitle,
      icon: Icons.apartment_rounded,
      accentColor: const Color(0xFF0EA5E9),
      expectedRole: UserRole.branch,
      successRoute: '/branch/dashboard',
      alsoAllowRoles: const [UserRole.agent, UserRole.admin, UserRole.subAdmin],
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
  bool _isSidebarCollapsed = false;
  List<Tenant> _tenants = [];
  List<UserStaff> _allStaff = [];
  List<SubscriptionPlan> _plans = [];
  int _totalTicketCount = 0;
  bool _loading = true;

  // 0-Quota in-memory filter states across Admin tabs
  String _agencySearchQuery = '';
  String _agencyPlanFilter = 'all'; // 'all' | 'active' | 'expiring'
  final _agencySearchCtrl = TextEditingController();

  String? _selectedFilterAgencyId; // null = 'All Agencies'
  String _driverSearchQuery = '';
  final _driverSearchCtrl = TextEditingController();
  UserRole? _driverRoleFilter;
  bool _driverLicenseAlertOnly = false;

  String _subAdminSearchQuery = '';
  final _subAdminSearchCtrl = TextEditingController();

  String _planSearchQuery = '';
  String _planStatusFilter = 'all'; // 'all' | 'active' | 'inactive'
  final _planSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _agencySearchCtrl.dispose();
    _driverSearchCtrl.dispose();
    _subAdminSearchCtrl.dispose();
    _planSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    final fs = FirestoreService.instance;
    final results = await Future.wait([
      fs.getTenants(forceRefresh: forceRefresh),
      fs.getAllStaff(forceRefresh: forceRefresh),
      fs.getTicketCount(forceRefresh: forceRefresh),
      fs.getSubscriptionPlans(forceRefresh: forceRefresh),
    ]);
    if (mounted) {
      setState(() {
        _tenants = results[0] as List<Tenant>;
        _allStaff = results[1] as List<UserStaff>;
        _totalTicketCount = results[2] as int;
        _plans = results[3] as List<SubscriptionPlan>;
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

  Future<void> _showAgencyRetentionDialog(Tenant t) async {
    final dataDaysCtrl = TextEditingController(text: '${t.dataRetentionDays}');
    final noticeDaysCtrl = TextEditingController(text: '${t.noticeRetentionDays}');
    var working = false;
    String? dialogError;

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = AppL10n.of(ctx);
            const accent = Colors.deepPurple;
            int parseDays(TextEditingController c, int fallback) {
              return (int.tryParse(c.text.trim()) ?? fallback).clamp(1, 365);
            }

            Future<void> handleSave({required bool purgeNow}) async {
              final dDays = parseDays(dataDaysCtrl, t.dataRetentionDays);
              final nDays = parseDays(noticeDaysCtrl, t.noticeRetentionDays);
              setDialogState(() {
                working = true;
                dialogError = null;
              });
              try {
                await FirestoreService.instance.updateAgencyRetention(
                  t.id,
                  dataRetentionDays: dDays,
                  noticeRetentionDays: nDays,
                );
                if (purgeNow) {
                  final res = await FirestoreService.instance
                      .purgeAgencyOldOperationalData(
                    t.id,
                    dataRetentionDays: dDays,
                    noticeRetentionDays: nDays,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppDesign.emerald,
                        content: Text(
                          l10n.retentionPurgeResultSnack(
                            t.name,
                            trips: res.trips,
                            tickets: res.tickets,
                            notices: res.notices,
                            requests: res.requests,
                            alerts: res.alerts,
                          ),
                        ),
                      ),
                    );
                  }
                } else {
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppDesign.emerald,
                        content: Text(
                          l10n.retentionSavedSnack(t.name, dDays, nDays),
                        ),
                      ),
                    );
                  }
                }
                _load();
              } catch (e) {
                setDialogState(() {
                  working = false;
                  dialogError = e.toString();
                });
              }
            }

            return PremiumFormScreen(
              title: l10n.retentionDialogTitle(t.name),
              subtitle: l10n.retentionDialogSub,
              badgeLabel: 'TTL AUTO-CLEANUP',
              icon: Icons.auto_delete_outlined,
              accentColor: accent,
              submitLabel: l10n.saveRetentionOnlyBtn,
              submitIcon: Icons.save_rounded,
              isSubmitting: working,
              errorText: dialogError,
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () => handleSave(purgeNow: false),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PremiumFormSection(
                    title: l10n.tripsTicketsDaysLabel,
                    icon: Icons.confirmation_number_outlined,
                    accent: accent,
                    children: [
                      TextField(
                        controller: dataDaysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.tripsTicketsDaysLabel,
                          prefixIcon: Icons.calendar_today_outlined,
                          accent: accent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [15, 30, 45, 90, 180].map((d) {
                          return ActionChip(
                            label: Text('$d d'),
                            onPressed: () =>
                                setDialogState(() => dataDaysCtrl.text = '$d'),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PremiumFormSection(
                    title: l10n.noticesAlertsDaysLabel,
                    icon: Icons.notifications_active_outlined,
                    accent: Colors.indigo,
                    children: [
                      TextField(
                        controller: noticeDaysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: l10n.noticesAlertsDaysLabel,
                          prefixIcon: Icons.history_toggle_off_rounded,
                          accent: Colors.indigo,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [7, 15, 30, 60].map((d) {
                          return ActionChip(
                            label: Text('$d d'),
                            onPressed: () =>
                                setDialogState(() => noticeDaysCtrl.text = '$d'),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: BorderSide(
                        color: Colors.redAccent.withValues(alpha: 0.55),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: working ? null : () => handleSave(purgeNow: true),
                    icon: const Icon(Icons.cleaning_services_rounded, size: 19),
                    label: Text(
                      l10n.saveAndCleanNowBtn,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    dataDaysCtrl.dispose();
    noticeDaysCtrl.dispose();
  }

  Future<void> _showAddAgencyDialog() async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final licenseCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: '123456');
    final activePlans = _plans.where((p) => p.isActive).toList();
    String selectedPlanId = activePlans.any((p) => p.id == 'starter')
        ? 'starter'
        : (activePlans.isNotEmpty ? activePlans.first.id : 'custom');
    final initialPlan = activePlans.where((p) => p.id == selectedPlanId).firstOrNull;
    final customPlanNameCtrl = TextEditingController(text: initialPlan?.name ?? 'Custom Plan');
    final customMaxBusesCtrl = TextEditingController(text: '${initialPlan?.maxBuses ?? 3}');
    final customPriceCtrl = TextEditingController(text: '${initialPlan?.monthlyPriceInr ?? 999}');
    final validityDaysCtrl = TextEditingController(text: '${initialPlan?.durationDays ?? 30}');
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
                final validityDays = int.tryParse(validityDaysCtrl.text.trim()) ?? 0;
                final maxBusesVal = int.tryParse(customMaxBusesCtrl.text.trim()) ?? 0;
                final priceVal = int.tryParse(customPriceCtrl.text.trim()) ?? 0;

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
                  planId: selectedPlanId,
                  planName: customPlanNameCtrl.text.trim().isEmpty
                      ? l10n.customPlanLabel
                      : customPlanNameCtrl.text.trim(),
                  maxBuses: maxBusesVal < 0 ? 0 : maxBusesVal,
                  planPriceInr: priceVal < 0 ? 0 : priceVal,
                  planExpiresAt: validityDays > 0
                      ? DateTime.now().add(Duration(days: validityDays))
                      : null,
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
                const SizedBox(height: 14),
                _buildAgencyPlanSelectorSection(
                  ctx,
                  accent: accent,
                  plans: activePlans,
                  selectedPlanId: selectedPlanId,
                  nameCtrl: customPlanNameCtrl,
                  maxBusesCtrl: customMaxBusesCtrl,
                  priceCtrl: customPriceCtrl,
                  validityDaysCtrl: validityDaysCtrl,
                  onPlanSelected: (newId) {
                    setDialogState(() {
                      selectedPlanId = newId;
                      if (newId == 'custom') {
                        customPlanNameCtrl.text = l10n.customPlanLabel;
                      } else {
                        final p = activePlans.where((item) => item.id == newId).firstOrNull;
                        if (p != null) {
                          customPlanNameCtrl.text = p.name;
                          customMaxBusesCtrl.text = '${p.maxBuses}';
                          customPriceCtrl.text = '${p.monthlyPriceInr}';
                          validityDaysCtrl.text = '${p.durationDays}';
                        }
                      }
                    });
                  },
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
              maxWidth: 860,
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
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final paired = constraints.maxWidth >= 560;
                  final nameField = TextField(
                    controller: nameCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.nameReq,
                      prefixIcon: Icons.person_outline,
                      accent: staffAccent,
                    ),
                  );
                  final phoneField = TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.mobileReq,
                      prefixIcon: Icons.phone_outlined,
                      accent: staffAccent,
                    ),
                  );
                  final emailField = TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.emailLabel,
                      prefixIcon: Icons.email_outlined,
                      accent: staffAccent,
                    ),
                  );
                  final licenseField = TextField(
                    controller: licenseCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.licenseNumberReq,
                      prefixIcon: Icons.card_membership_outlined,
                      accent: staffAccent,
                    ),
                  );
                  final vehicleField = TextField(
                    controller: vehicleCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.vehicleNumberReq,
                      prefixIcon: Icons.directions_bus_outlined,
                      accent: staffAccent,
                    ),
                  );
                  final pinField = TextField(
                    controller: pinCtrl,
                    decoration: premiumInputDecoration(
                      ctx,
                      label: l10n.passwordReq6,
                      prefixIcon: Icons.lock_outline_rounded,
                      accent: staffAccent,
                    ),
                  );

                  return Column(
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
                                .map((t) => DropdownMenuItem(value: t.id, child: Text(_agencyDisplayLabel(t), overflow: TextOverflow.ellipsis)))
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
                      const SizedBox(height: 16),
                      PremiumFormSection(
                        title: l10n.staffIdentityAccessSection,
                        icon: Icons.badge_outlined,
                        accent: staffAccent,
                        children: [
                          if (paired) ...[
                            Row(
                              children: [
                                Expanded(child: nameField),
                                const SizedBox(width: 12),
                                Expanded(child: phoneField),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (role == UserRole.driver) ...[
                              Row(
                                children: [
                                  Expanded(child: emailField),
                                  const SizedBox(width: 12),
                                  Expanded(child: licenseField),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: vehicleField),
                                  const SizedBox(width: 12),
                                  Expanded(child: pinField),
                                ],
                              ),
                            ] else
                              Row(
                                children: [
                                  Expanded(child: emailField),
                                  const SizedBox(width: 12),
                                  Expanded(child: pinField),
                                ],
                              ),
                          ] else ...[
                            nameField,
                            const SizedBox(height: 12),
                            phoneField,
                            const SizedBox(height: 12),
                            emailField,
                            if (role == UserRole.driver) ...[
                              const SizedBox(height: 12),
                              licenseField,
                              const SizedBox(height: 12),
                              vehicleField,
                            ],
                            const SizedBox(height: 12),
                            pinField,
                          ],
                        ],
                      ),
                    ],
                  );
                },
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

    final isMobile = MediaQuery.of(context).size.width < 820;

    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      drawer: isMobile ? _buildAdminDrawer(context, userName) : null,
      appBar: isMobile
          ? AppBar(
              titleSpacing: 0,
              flexibleSpace: Container(
                decoration: AppDesign.obsidianHeroDecoration(
                  accent: Colors.deepPurple,
                  borderRadius: BorderRadius.zero,
                ),
              ),
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AppDesign.premiumPageTitle(
                        context,
                        AppL10n.of(context).superAdminPanel,
                        accent: Colors.deepPurpleAccent,
                        fontSize: 16.5,
                        onDarkSurface: true,
                        showAccentBar: false,
                      ),
                    ),
                  ),
                ],
              ),
              backgroundColor: AppDesign.obsidian,
              foregroundColor: Colors.white,
              actions: [
                ValueListenableBuilder<int>(
                  valueListenable: NoticeService.instance.unreadCountNotifier,
                  builder: (context, unread, _) {
                    final noticesIndex = _isOwnerAdmin ? 5 : 3;
                    return IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      tooltip: AppL10n.of(context).noticesTabLabel,
                      onPressed: () => setState(() => _tabIndex = noticesIndex),
                      icon: Badge(
                        isLabelVisible: unread > 0,
                        label: Text('$unread'),
                        child: const Icon(Icons.notifications_none_rounded, size: 20),
                      ),
                    );
                  },
                ),
                const ThemeModeButton(onDarkSurface: true, compact: true),
                const SizedBox(width: 4),
                const LanguageSwitchButton(onDarkSurface: true, compact: true),
                const SizedBox(width: 6),
              ],
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : isMobile
              ? AppDesign.ambientBackdrop(
                  context,
                  accent: Colors.deepPurple,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) =>
                        AppDesign.slideFadeTransition(anim, child),
                    child: KeyedSubtree(
                      key: ValueKey('admin_tab_m_$_tabIndex'),
                      child: _buildTab(),
                    ),
                  ),
                )
              : Row(
                  children: [
                    _buildAdminDesktopSidebar(context, userName),
                    Expanded(
                      child: AppDesign.ambientBackdrop(
                        context,
                        accent: Colors.deepPurple,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1600),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildAdminDesktopHeader(context, userName),
                                  const SizedBox(height: 16),
                                  Expanded(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 260),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, anim) =>
                                          AppDesign.slideFadeTransition(anim, child),
                                      child: KeyedSubtree(
                                        key: ValueKey('admin_tab_d_$_tabIndex'),
                                        child: _buildTab(),
                                      ),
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
      bottomNavigationBar: isMobile ? _buildMobileBottomDock(context) : null,
    );
  }

  Widget _buildAdminDesktopSidebar(BuildContext context, String userName) {
    final l10n = AppL10n.of(context);
    final items = _adminNavItems(l10n);
    final compactDesktop = MediaQuery.sizeOf(context).width < 1180;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: _isSidebarCollapsed ? 78 : (compactDesktop ? 218 : 252),
      decoration: const BoxDecoration(
        color: AppDesign.sidebarDark,
        border: Border(right: BorderSide(color: Color(0xFF1A2236), width: 1)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Row(
              children: [
                AppDesign.brandLogoBadge(
                  size: 38,
                  radius: 11,
                  accent: Colors.deepPurple,
                ),
                if (!_isSidebarCollapsed) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      l10n.superAdminPanel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              children: items.map((item) {
                final selected = _tabIndex == item.index;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: selected
                          ? AppDesign.heroGradient(Colors.deepPurple)
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: Colors.deepPurple.withValues(alpha: 0.32),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _tabIndex = item.index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          mainAxisAlignment: _isSidebarCollapsed
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: [
                            Icon(
                              item.icon,
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.62),
                              size: 20,
                            ),
                            if (!_isSidebarCollapsed) ...[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.72),
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  setState(() => _isSidebarCollapsed = !_isSidebarCollapsed),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisAlignment: _isSidebarCollapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(
                      _isSidebarCollapsed
                          ? Icons.keyboard_double_arrow_right
                          : Icons.keyboard_double_arrow_left,
                      color: Colors.white54,
                      size: 18,
                    ),
                    if (!_isSidebarCollapsed) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          l10n.collapseSidebar,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminDesktopHeader(BuildContext context, String userName) {
    final l10n = AppL10n.of(context);
    final items = _adminNavItems(l10n);
    final currentLabel =
        items.where((e) => e.index == _tabIndex).firstOrNull?.label ??
            l10n.overviewTab;
    final compactControls = MediaQuery.sizeOf(context).width < 1200;
    final noticesIndex = _isOwnerAdmin ? 5 : 3;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 18,
        shadowColor: Colors.deepPurple,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppDesign.premiumPageTitle(
                      context,
                      l10n.platformControlCenter,
                      accent: Colors.deepPurple,
                      fontSize: 22,
                    ),
                    AppDesign.statusBadge(
                      label: currentLabel.toUpperCase(),
                      color: Colors.deepPurple,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  l10n.adminOverviewSubtitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppDesign.inkMutedOf(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                ValueListenableBuilder<int>(
                  valueListenable: NoticeService.instance.unreadCountNotifier,
                  builder: (context, unread, _) => IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: l10n.noticesTabLabel,
                    onPressed: () => setState(() => _tabIndex = noticesIndex),
                    icon: Badge(
                      isLabelVisible: unread > 0,
                      label: Text('$unread'),
                      child: Icon(
                        Icons.notifications_none_rounded,
                        size: 20,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: SosService.instance.nightWatchEnabledNotifier,
                  builder: (context, enabled, _) {
                    AuthUserSession? session;
                    try {
                      session = context.read<AuthBloc>().state.session;
                    } catch (_) {}
                    return InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: session == null
                          ? null
                          : () async {
                              final activeSession = session!;
                              final next = !enabled;
                              await SosService.instance.setNightWatchEnabled(
                                activeSession,
                                enabled: next,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      next
                                          ? l10n.nightWatchOnSnack
                                          : l10n.nightWatchOffSnack,
                                    ),
                                    backgroundColor:
                                        next ? Colors.red.shade700 : null,
                                  ),
                                );
                              }
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: (enabled ? AppDesign.coral : AppDesign.inkMutedOf(context))
                              .withValues(alpha: enabled ? 0.16 : 0.08),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: (enabled ? AppDesign.coral : AppDesign.borderOf(context))
                                .withValues(alpha: enabled ? 0.45 : 1.0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              enabled
                                  ? Icons.sos_rounded
                                  : Icons.nights_stay_outlined,
                              size: 16,
                              color: enabled
                                  ? AppDesign.coral
                                  : AppDesign.inkMutedOf(context),
                            ),
                            if (!compactControls) ...[
                              const SizedBox(width: 6),
                              Text(
                                l10n.nightWatchToggleLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: enabled
                                      ? AppDesign.coral
                                      : AppDesign.inkOf(context),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                ThemeModeButton(compact: compactControls),
                LanguageSwitchButton(compact: compactControls),
                if (!compactControls)
                  AppDesign.statusBadge(
                    label: userName,
                    color: Colors.deepPurple,
                    icon: Icons.verified_user_outlined,
                  ),
                IconButton(
                  tooltip: l10n.refresh,
                  onPressed: () => _load(forceRefresh: true),
                  icon: Icon(Icons.refresh_rounded, color: AppDesign.inkOf(context)),
                ),
                IconButton(
                  tooltip: l10n.logout,
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_rounded, color: AppDesign.coral),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<({int index, IconData icon, String label})> _adminNavItems(AppL10n l10n) {
    final noticesIndex = _isOwnerAdmin ? 5 : 3;
    return [
      (index: 0, icon: Icons.dashboard_rounded, label: l10n.overviewTab),
      (index: 1, icon: Icons.business_rounded, label: l10n.agenciesTab),
      (index: 2, icon: Icons.people_rounded, label: l10n.driversTab),
      if (_isOwnerAdmin) ...[
        (index: 3, icon: Icons.admin_panel_settings_rounded, label: l10n.subAdminsTab),
        (index: 4, icon: Icons.workspace_premium_rounded, label: l10n.plansTab),
      ],
      (index: noticesIndex, icon: Icons.campaign_rounded, label: l10n.noticesTabLabel),
    ];
  }

  Widget _buildAdminDrawer(BuildContext context, String userName) {
    final l10n = AppL10n.of(context);
    final items = _adminNavItems(l10n);
    final noticesIndex = _isOwnerAdmin ? 5 : 3;

    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 46, 20, 20),
            decoration: AppDesign.obsidianHeroDecoration(
              accent: Colors.deepPurple,
              borderRadius: BorderRadius.zero,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppDesign.brandLogoBadge(
                  size: 46,
                  radius: 14,
                  accent: Colors.deepPurple,
                ),
                const SizedBox(height: 12),
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                AppDesign.statusBadge(
                  label: _isOwnerAdmin ? l10n.adminOwnerRoleLabel : l10n.subAdminRoleLabel,
                  color: Colors.white,
                  backgroundColor: Colors.deepPurple.withValues(alpha: 0.45),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              children: [
                ...items.map((item) {
                  final selected = _tabIndex == item.index;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected
                          ? Colors.deepPurple.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: Icon(
                          item.icon,
                          size: 20,
                          color: selected
                              ? Colors.deepPurple
                              : AppDesign.inkMutedOf(context),
                        ),
                        title: Text(
                          item.label,
                          style: TextStyle(
                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                            fontSize: 13.5,
                            color: selected
                                ? Colors.deepPurple
                                : AppDesign.inkOf(context),
                          ),
                        ),
                        trailing: item.index == noticesIndex
                            ? ValueListenableBuilder<int>(
                                valueListenable: NoticeService.instance.unreadCountNotifier,
                                builder: (_, unread, __) => unread > 0
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.deepPurple,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '$unread',
                                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              )
                            : null,
                        onTap: () {
                          setState(() => _tabIndex = item.index);
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                  );
                }),
                const Divider(height: 22),
                ValueListenableBuilder<bool>(
                  valueListenable: SosService.instance.nightWatchEnabledNotifier,
                  builder: (ctx, enabled, _) {
                    AuthUserSession? session;
                    try {
                      session = ctx.read<AuthBloc>().state.session;
                    } catch (_) {}
                    return ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      leading: Icon(
                        enabled ? Icons.sos_rounded : Icons.nights_stay_outlined,
                        size: 20,
                        color: enabled ? Colors.redAccent : AppDesign.inkMutedOf(ctx),
                      ),
                      title: Text(
                        l10n.nightWatchToggleLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      trailing: Transform.scale(
                        scale: 0.82,
                        child: Switch.adaptive(
                          value: enabled,
                          onChanged: session == null
                              ? null
                              : (val) async {
                                  await SosService.instance.setNightWatchEnabled(session!, enabled: val);
                                },
                        ),
                      ),
                      onTap: session == null
                          ? null
                          : () async {
                              await SosService.instance.setNightWatchEnabled(session!, enabled: !enabled);
                            },
                    );
                  },
                ),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: const Icon(Icons.refresh_rounded),
                  title: Text(l10n.refresh, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.of(context).pop();
                    _load(forceRefresh: true);
                  },
                ),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                  title: Text(
                    l10n.logout,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.of(context).pop();
                    _logout();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBottomDock(BuildContext context) {
    final l10n = AppL10n.of(context);
    final isMoreActive = _tabIndex >= 3;
    final dark = AppDesign.isDark(context);

    Widget dockTab({
      required IconData icon,
      required String label,
      required bool active,
      required VoidCallback onTap,
      int badgeCount = 0,
    }) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            decoration: BoxDecoration(
              gradient: active ? AppDesign.heroGradient(Colors.deepPurple) : null,
              borderRadius: BorderRadius.circular(16),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.deepPurple.withValues(alpha: 0.34),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: badgeCount > 0,
                  label: Text('$badgeCount'),
                  child: Icon(
                    icon,
                    size: 20,
                    color: active
                        ? Colors.white
                        : (dark ? Colors.white60 : AppDesign.inkMuted),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active
                        ? Colors.white
                        : (dark ? Colors.white70 : AppDesign.inkMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF131B2E) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: AppDesign.borderOf(context).withValues(alpha: dark ? 0.8 : 1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.42 : 0.12),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            dockTab(
              icon: Icons.dashboard_rounded,
              label: l10n.overviewTab,
              active: _tabIndex == 0,
              onTap: () => setState(() => _tabIndex = 0),
            ),
            const SizedBox(width: 4),
            dockTab(
              icon: Icons.business_rounded,
              label: l10n.agenciesTab,
              active: _tabIndex == 1,
              onTap: () => setState(() => _tabIndex = 1),
            ),
            const SizedBox(width: 4),
            dockTab(
              icon: Icons.people_rounded,
              label: l10n.driversTab,
              active: _tabIndex == 2,
              onTap: () => setState(() => _tabIndex = 2),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder<int>(
              valueListenable: NoticeService.instance.unreadCountNotifier,
              builder: (_, unread, __) => dockTab(
                icon: Icons.grid_view_rounded,
                label: l10n.moreTabLabel,
                active: isMoreActive,
                badgeCount: unread,
                onTap: () => _showMobileMoreSheet(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMobileMoreSheet(BuildContext context) {
    final l10n = AppL10n.read(context);
    final noticesIndex = _isOwnerAdmin ? 5 : 3;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          decoration: BoxDecoration(
            color: AppDesign.surfaceOf(ctx),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppDesign.borderOf(ctx)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 24,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppDesign.borderOf(ctx),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.quickMenuTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppDesign.inkOf(ctx),
                ),
              ),
              const SizedBox(height: 12),
              if (_isOwnerAdmin) ...[
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: AppDesign.iconBadge(icon: Icons.admin_panel_settings_rounded, color: Colors.deepPurple, size: 38, iconSize: 19),
                  title: Text(l10n.subAdminsTab, style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: _tabIndex == 3,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _tabIndex = 3);
                  },
                ),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: AppDesign.iconBadge(icon: Icons.workspace_premium_rounded, color: Colors.amber.shade700, size: 38, iconSize: 19),
                  title: Text(l10n.plansTab, style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: _tabIndex == 4,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _tabIndex = 4);
                  },
                ),
              ],
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: AppDesign.iconBadge(icon: Icons.campaign_rounded, color: Colors.indigo, size: 38, iconSize: 19),
                title: Text(l10n.noticesTabLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                selected: _tabIndex == noticesIndex,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _tabIndex = noticesIndex);
                },
              ),
              const Divider(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _load(forceRefresh: true);
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(l10n.refresh),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _logout();
                      },
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(l10n.logout),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
        return _isOwnerAdmin ? _subAdminsTab() : _noticesTab();
      case 4:
        return _isOwnerAdmin ? _plansTab() : _overviewTab();
      case 5:
        return _isOwnerAdmin ? _noticesTab() : _overviewTab();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _noticesTab() {
    return PlatformNoticesPanel(
      isAdminMode: true,
      accentColor: Colors.deepPurple,
      agencies: _tenants,
    );
  }

  Widget _overviewTab() {
    final l10n = AppL10n.of(context);
    final totalDrivers = _allStaff.where((s) => s.role == UserRole.driver).length;
    final totalRevenue = _totalTicketCount * 350;
    final isMobile = MediaQuery.of(context).size.width < 600;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 14 : 24,
        isMobile ? 14 : 24,
        isMobile ? 14 : 24,
        isMobile ? 96 : 28,
      ),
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
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 4
                  : (constraints.maxWidth >= 320 ? 2 : 1);
              final spacing = isMobile ? 12.0 : 16.0;
              final cardWidth =
                  (constraints.maxWidth - (spacing * (cols - 1))) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  _statCard(l10n.totalAgencies, '${_tenants.length}', Icons.business_rounded, Colors.teal, cardWidth, compact: isMobile),
                  _statCard(l10n.totalDrivers, '$totalDrivers', Icons.directions_bus_rounded, Colors.orange, cardWidth, compact: isMobile),
                  _statCard(l10n.totalBookings, '$_totalTicketCount', Icons.confirmation_number_rounded, Colors.blue, cardWidth, compact: isMobile),
                  _statCard(l10n.totalRevenue, '₹$totalRevenue', Icons.currency_rupee_rounded, Colors.green, cardWidth, compact: isMobile),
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

  Widget _statCard(
    String title,
    String value,
    IconData icon,
    Color color,
    double width, {
    bool compact = false,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        decoration: AppDesign.cardDecorationOf(
          context,
          radius: compact ? 18 : 22,
          borderColor: color.withValues(alpha: 0.22),
          shadowColor: color,
        ),
        padding: EdgeInsets.all(compact ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppDesign.glowingIconBox(
                  icon: icon,
                  color: color,
                  size: compact ? 36 : 44,
                  iconSize: compact ? 18 : 21,
                  radius: compact ? 11 : 14,
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 7 : 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppDesign.liveDot(color: color, size: 5.5),
                      if (!compact) ...[
                        const SizedBox(width: 5),
                        Text(
                          AppL10n.of(context).liveBadge,
                          style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 12 : 16),
            Text(
              value,
              style: TextStyle(
                fontSize: compact ? 22 : 27,
                fontWeight: FontWeight.w900,
                color: AppDesign.inkOf(context),
                letterSpacing: -0.6,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: TextStyle(
                color: AppDesign.inkMutedOf(context),
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _agenciesTab() {
    final l10n = AppL10n.of(context);
    final q = _agencySearchQuery.trim().toLowerCase();

    List<Tenant> applyAgencyFilters(List<Tenant> source) {
      return source.where((t) {
        if (q.isNotEmpty) {
          final hay = [
            t.name,
            t.id,
            t.ownerName ?? '',
            t.phone ?? '',
            t.email ?? '',
            t.planName,
          ].join(' ').toLowerCase();
          if (!hay.contains(q)) return false;
        }
        if (_agencyPlanFilter == 'active') {
          return !t.isPlanExpired && !t.isPlanExpiringSoon();
        }
        if (_agencyPlanFilter == 'expiring') {
          return t.isPlanExpired || t.isPlanExpiringSoon();
        }
        return true;
      }).toList();
    }

    final pendingAgencies = applyAgencyFilters(
      _tenants.where((t) => t.status == 'pending').toList(),
    );
    final approvedAgencies = applyAgencyFilters(
      _tenants.where((t) => t.status == 'approved' || t.isActive).toList(),
    );
    final blockedAgencies = applyAgencyFilters(
      _tenants.where((t) => t.status == 'blocked').toList(),
    );
    final isMobile = MediaQuery.of(context).size.width < 600;
    final hasActiveFilter = q.isNotEmpty || _agencyPlanFilter != 'all';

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
                  Text(l10n.agenciesManagement, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  ElevatedButton.icon(
                    onPressed: _showAddAgencyDialog,
                    icon: const Icon(Icons.add),
                    label: Text(l10n.addAgency),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppDesign.filterSearchField(
              context,
              controller: _agencySearchCtrl,
              query: _agencySearchQuery,
              hintText: l10n.searchAgenciesHint,
              accent: Colors.deepPurple,
              onChanged: (v) => setState(() => _agencySearchQuery = v),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterAll,
                    selected: _agencyPlanFilter == 'all',
                    accent: Colors.deepPurple,
                    onTap: () => setState(() => _agencyPlanFilter = 'all'),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterActivePlanChip,
                    selected: _agencyPlanFilter == 'active',
                    accent: AppDesign.emerald,
                    onTap: () => setState(() => _agencyPlanFilter = 'active'),
                  ),
                  const SizedBox(width: 8),
                  AppDesign.filterChipPill(
                    context,
                    label: l10n.filterExpiringPlanChip,
                    selected: _agencyPlanFilter == 'expiring',
                    accent: AppDesign.amber,
                    onTap: () => setState(() => _agencyPlanFilter = 'expiring'),
                  ),
                  if (hasActiveFilter) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                      label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        _agencySearchCtrl.clear();
                        setState(() {
                          _agencySearchQuery = '';
                          _agencyPlanFilter = 'all';
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: '${l10n.pendingApprovalTab} (${pendingAgencies.length})'),
                Tab(text: '${l10n.approvedTab} (${approvedAgencies.length})'),
                Tab(text: '${l10n.blockedTab} (${blockedAgencies.length})'),
              ],
              labelColor: AppDesign.adaptiveAccent(context, Colors.deepPurple),
              unselectedLabelColor: AppDesign.inkMutedOf(context),
              indicatorColor: AppDesign.adaptiveAccent(context, Colors.deepPurple),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAgencyList(
                    pendingAgencies,
                    hasActiveFilter ? l10n.noItemsMatchFilter : l10n.noPendingApprovals,
                  ),
                  _buildAgencyList(
                    approvedAgencies,
                    hasActiveFilter ? l10n.noItemsMatchFilter : l10n.noApprovedAgencies,
                  ),
                  _buildAgencyList(
                    blockedAgencies,
                    hasActiveFilter ? l10n.noItemsMatchFilter : l10n.noBlockedAgencies,
                  ),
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
          padding: const EdgeInsets.only(bottom: 98),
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
                          Text('ID: ${t.id}${(t.phone ?? "").isNotEmpty ? " • ${t.phone}" : ""}', style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12, fontWeight: FontWeight.w600)),
                          AppDesign.statusBadge(
                            label: t.status.toUpperCase(),
                            color: t.status == 'approved'
                                ? Colors.green.shade700
                                : (t.status == 'blocked' ? Colors.red.shade700 : Colors.orange.shade800),
                          ),
                          if (t.planName.isNotEmpty || t.hasBusLimit || t.isPlanExpired)
                            AppDesign.statusBadge(
                              label: t.isPlanExpired
                                  ? '${t.planName} • ${AppL10n.of(context).planExpiredBadge}'
                                  : '${t.planName.isNotEmpty ? t.planName : AppL10n.of(context).customPlanLabel} • ${AppL10n.of(context).maxBusesCount(t.maxBuses)}',
                              color: t.isPlanExpired ? Colors.red.shade700 : Colors.deepPurple,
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
                      Text(
                        '${t.planName.isNotEmpty ? t.planName : "Standard"} • ${AppL10n.of(context).maxBusesCount(t.maxBuses)}${t.planPriceInr > 0 ? " (₹${t.planPriceInr}/mo)" : ""}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (t.planExpiresAt != null)
                        Text(
                          'Valid till: ${t.planExpiresAt!.day}/${t.planExpiresAt!.month}/${t.planExpiresAt!.year}',
                          style: TextStyle(
                            color: t.isPlanExpired ? Colors.red : AppDesign.inkMutedOf(context),
                            fontWeight: t.isPlanExpired ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Text(
                        AppL10n.of(context).retentionSummaryChip(
                          t.dataRetentionDays,
                          t.noticeRetentionDays,
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.deepPurple.shade400,
                        ),
                      ),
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
                  OutlinedButton.icon(
                    onPressed: () => _showEditAgencyPlanDialog(t),
                    icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                    label: Text(AppL10n.of(context).changePlanBtn),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showAgencyRetentionDialog(t),
                    icon: const Icon(Icons.auto_delete_outlined, size: 18),
                    label: Text(AppL10n.of(context).dataRetentionBtn),
                  ),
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
    final q = _driverSearchQuery.trim().toLowerCase();

    // Multi-criteria 0-quota in-memory filtering
    final filteredDrivers = drivers.where((d) {
      final matchesAgency =
          _selectedFilterAgencyId == null || d.tenantId == _selectedFilterAgencyId;
      final matchesRole = _driverRoleFilter == null || d.role == _driverRoleFilter;
      final matchesLicense =
          !_driverLicenseAlertOnly || d.isLicenseExpiringSoon(withinDays: 15);
      final matchesSearch = q.isEmpty ||
          d.name.toLowerCase().contains(q) ||
          d.phone.toLowerCase().contains(q) ||
          (d.vehicleDetails ?? '').toLowerCase().contains(q) ||
          (d.licenseNumber ?? '').toLowerCase().contains(q);
      return matchesAgency && matchesRole && matchesLicense && matchesSearch;
    }).toList();

    final l10n = AppL10n.of(context);
    final driverCount = drivers.where((d) => d.role == UserRole.driver).length;
    final conductorCount = drivers.where((d) => d.role == UserRole.conductor).length;
    final licenseAlertCount =
        drivers.where((d) => d.isLicenseExpiringSoon(withinDays: 15)).length;

    final agencyDropdown = DropdownButtonFormField<String?>(
      value: _selectedFilterAgencyId,
      isExpanded: true,
      decoration: premiumInputDecoration(
        context,
        label: l10n.filterByAgency,
        prefixIcon: Icons.storefront_outlined,
        accent: Colors.deepPurple,
      ),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text(l10n.allAgencies, overflow: TextOverflow.ellipsis)),
        ..._tenants.where((t) => t.status == 'approved' || t.isActive).map((t) => DropdownMenuItem<String?>(
              value: t.id,
              child: Text(_agencyDisplayLabel(t), overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: (val) => setState(() => _selectedFilterAgencyId = val),
    );

    final searchField = AppDesign.filterSearchField(
      context,
      controller: _driverSearchCtrl,
      query: _driverSearchQuery,
      hintText: l10n.searchDriversCrewHint,
      accent: Colors.deepPurple,
      onChanged: (val) => setState(() => _driverSearchQuery = val),
    );

    final hasCrewFilter = _selectedFilterAgencyId != null ||
        q.isNotEmpty ||
        _driverRoleFilter != null ||
        _driverLicenseAlertOnly;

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
          const SizedBox(height: 14),
          if (isMobile) ...[
            agencyDropdown,
            const SizedBox(height: 10),
            searchField,
          ] else
            Row(
              children: [
                Expanded(flex: 2, child: agencyDropdown),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: searchField),
              ],
            ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AppDesign.filterChipPill(
                  context,
                  label: l10n.filterAll,
                  count: drivers.length,
                  selected: _driverRoleFilter == null && !_driverLicenseAlertOnly,
                  accent: Colors.deepPurple,
                  onTap: () => setState(() {
                    _driverRoleFilter = null;
                    _driverLicenseAlertOnly = false;
                  }),
                ),
                const SizedBox(width: 8),
                AppDesign.filterChipPill(
                  context,
                  label: l10n.driversChip(driverCount),
                  selected: _driverRoleFilter == UserRole.driver,
                  accent: Colors.deepOrange,
                  onTap: () => setState(() => _driverRoleFilter =
                      _driverRoleFilter == UserRole.driver ? null : UserRole.driver),
                ),
                const SizedBox(width: 8),
                AppDesign.filterChipPill(
                  context,
                  label: l10n.conductorsChip(conductorCount),
                  selected: _driverRoleFilter == UserRole.conductor,
                  accent: Colors.indigo,
                  onTap: () => setState(() => _driverRoleFilter =
                      _driverRoleFilter == UserRole.conductor ? null : UserRole.conductor),
                ),
                const SizedBox(width: 8),
                AppDesign.filterChipPill(
                  context,
                  label: l10n.filterLicenseIssueChip,
                  count: licenseAlertCount,
                  selected: _driverLicenseAlertOnly,
                  accent: AppDesign.coral,
                  icon: Icons.warning_amber_rounded,
                  onTap: () => setState(
                      () => _driverLicenseAlertOnly = !_driverLicenseAlertOnly),
                ),
                if (hasCrewFilter) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 15),
                    label: Text(l10n.clearFiltersBtn, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () {
                      _driverSearchCtrl.clear();
                      setState(() {
                        _selectedFilterAgencyId = null;
                        _driverSearchQuery = '';
                        _driverRoleFilter = null;
                        _driverLicenseAlertOnly = false;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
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
                                    .map(_agencyDisplayLabel)
                                    .firstOrNull ??
                                driver.tenantId;

                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: AppDesign.cardDecorationOf(context, radius: 20, shadowColor: Colors.deepOrange),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        AppDesign.glowingIconBox(
                                          icon: driver.role == UserRole.conductor
                                              ? Icons.confirmation_number_rounded
                                              : Icons.directions_bus_rounded,
                                          color: driver.role == UserRole.conductor
                                              ? Colors.indigo
                                              : Colors.deepOrange,
                                          size: 42,
                                          iconSize: 20,
                                          radius: 13,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                driver.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15.5,
                                                  color: AppDesign.inkOf(context),
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              AppDesign.statusBadge(
                                                label: driver.role == UserRole.conductor
                                                    ? l10n.conductorUpper
                                                    : l10n.driverUpper,
                                                color: driver.role == UserRole.conductor
                                                    ? Colors.indigo
                                                    : Colors.deepOrange,
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                                          onPressed: () => _deleteStaff(driver.uid),
                                          tooltip: l10n.removeDriverTooltip,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: AppDesign.surfaceSubtleOf(context),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: AppDesign.borderOf(context)),
                                      ),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.phone_outlined, size: 14, color: AppDesign.inkMutedOf(context)),
                                              const SizedBox(width: 5),
                                              Text(driver.phone, style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: AppDesign.inkOf(context))),
                                            ],
                                          ),
                                          if ((driver.vehicleDetails ?? '').isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.directions_bus_outlined, size: 14, color: AppDesign.inkMutedOf(context)),
                                                const SizedBox(width: 5),
                                                Text(driver.vehicleDetails!, style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: AppDesign.inkOf(context))),
                                              ],
                                            ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.storefront_outlined, size: 14, color: AppDesign.inkMutedOf(context)),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  agencyName,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppDesign.inkMutedOf(context)),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if ((driver.licenseNumber ?? '').isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.badge_outlined, size: 14, color: AppDesign.inkMutedOf(context)),
                                                const SizedBox(width: 5),
                                                Text(driver.licenseNumber!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppDesign.inkMutedOf(context))),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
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
    final allSubAdmins =
        _allStaff.where((s) => s.role == UserRole.subAdmin).toList();
    final q = _subAdminSearchQuery.trim().toLowerCase();
    final subAdmins = q.isEmpty
        ? allSubAdmins
        : allSubAdmins.where((sa) {
            return sa.name.toLowerCase().contains(q) ||
                sa.phone.toLowerCase().contains(q) ||
                (sa.email ?? '').toLowerCase().contains(q);
          }).toList();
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
                  '${l10n.subAdminsManagement} (${subAdmins.length})',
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
          const SizedBox(height: 12),
          AppDesign.filterSearchField(
            context,
            controller: _subAdminSearchCtrl,
            query: _subAdminSearchQuery,
            hintText: l10n.searchSubAdminsHint,
            accent: Colors.deepPurple,
            onChanged: (v) => setState(() => _subAdminSearchQuery = v),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: subAdmins.isEmpty
                ? Center(
                    child: Text(
                      allSubAdmins.isNotEmpty && q.isNotEmpty
                          ? l10n.noItemsMatchFilter
                          : l10n.noSubAdminsFound,
                    ),
                  )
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

  Widget _buildAgencyPlanSelectorSection(
    BuildContext ctx, {
    required Color accent,
    required List<SubscriptionPlan> plans,
    required String selectedPlanId,
    required TextEditingController nameCtrl,
    required TextEditingController maxBusesCtrl,
    required TextEditingController priceCtrl,
    required TextEditingController validityDaysCtrl,
    required ValueChanged<String> onPlanSelected,
  }) {
    final l10n = AppL10n.of(ctx);
    final isCustom = selectedPlanId == 'custom';
    final dropdownItems = <DropdownMenuItem<String>>[
      ...plans.map(
        (p) => DropdownMenuItem<String>(
          value: p.id,
          child: Text(
            '${p.name} (₹${p.monthlyPriceInr}/mo • ${l10n.maxBusesCount(p.maxBuses)})',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      DropdownMenuItem<String>(
        value: 'custom',
        child: Text(l10n.customPlanLabel, overflow: TextOverflow.ellipsis),
      ),
    ];
    final validSelected = dropdownItems.any((e) => e.value == selectedPlanId)
        ? selectedPlanId
        : 'custom';

    return PremiumFormSection(
      title: l10n.assignSubscriptionPlanSection,
      icon: Icons.workspace_premium_outlined,
      accent: accent,
      children: [
        DropdownButtonFormField<String>(
          value: validSelected,
          isExpanded: true,
          decoration: premiumInputDecoration(
            ctx,
            label: 'Plan',
            prefixIcon: Icons.workspace_premium_rounded,
            accent: accent,
          ),
          items: dropdownItems,
          onChanged: (val) {
            if (val != null) onPlanSelected(val);
          },
        ),
        const SizedBox(height: 12),
        if (isCustom) ...[
          TextField(
            controller: nameCtrl,
            decoration: premiumInputDecoration(
              ctx,
              label: 'Custom Plan Name',
              prefixIcon: Icons.label_outline,
              accent: accent,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: maxBusesCtrl,
                keyboardType: TextInputType.number,
                decoration: premiumInputDecoration(
                  ctx,
                  label: 'Max Buses (0 = Unlimited)',
                  prefixIcon: Icons.directions_bus_outlined,
                  accent: accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: premiumInputDecoration(
                  ctx,
                  label: 'Price (₹ / month)',
                  prefixIcon: Icons.currency_rupee_rounded,
                  accent: accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: validityDaysCtrl,
          keyboardType: TextInputType.number,
          decoration: premiumInputDecoration(
            ctx,
            label: 'Validity Days (0 = No Expiry)',
            prefixIcon: Icons.event_available_outlined,
            accent: accent,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '✓ ${l10n.unlimitedCrew}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppDesign.emerald,
          ),
        ),
      ],
    );
  }

  Future<void> _showEditAgencyPlanDialog(Tenant tenant) async {
    final activePlans = _plans.where((p) => p.isActive).toList();
    String selectedPlanId = activePlans.any((p) => p.id == tenant.planId)
        ? tenant.planId
        : 'custom';
    final nameCtrl = TextEditingController(
      text: tenant.planName.isNotEmpty ? tenant.planName : 'Custom Plan',
    );
    final maxBusesCtrl = TextEditingController(text: '${tenant.maxBuses}');
    final priceCtrl = TextEditingController(text: '${tenant.planPriceInr}');
    final remainingDays = tenant.daysRemaining;
    final validityDaysCtrl = TextEditingController(
      text: remainingDays == null ? '0' : '${remainingDays < 0 ? 0 : remainingDays}',
    );
    var saving = false;
    String? dialogError;
    final accent = _parseColor(tenant.themeColorHex);

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = AppL10n.of(ctx);
            return PremiumFormScreen(
              title: '${tenant.name} — Plan',
              subtitle: 'Assign a preset SaaS tier or Custom Plan & Bus Limit',
              badgeLabel: l10n.plansTab,
              icon: Icons.workspace_premium_rounded,
              accentColor: accent,
              submitLabel: l10n.saveChangesBtn,
              submitIcon: Icons.check_circle_outline,
              isSubmitting: saving,
              errorText: dialogError,
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () async {
                setDialogState(() {
                  saving = true;
                  dialogError = null;
                });
                try {
                  final maxBuses = (int.tryParse(maxBusesCtrl.text.trim()) ?? 0)
                      .clamp(0, 10000);
                  final price = (int.tryParse(priceCtrl.text.trim()) ?? 0)
                      .clamp(0, 1000000);
                  final days = int.tryParse(validityDaysCtrl.text.trim()) ?? 0;
                  final planName = nameCtrl.text.trim().isEmpty
                      ? l10n.customPlanLabel
                      : nameCtrl.text.trim();
                  await FirestoreService.instance.updateTenantPlan(
                    tenant.id,
                    planId: selectedPlanId,
                    planName: planName,
                    maxBuses: maxBuses,
                    planPriceInr: price,
                    planExpiresAt: days > 0 ? DateTime.now().add(Duration(days: days)) : null,
                    clearPlanExpiresAt: days <= 0,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  setDialogState(() {
                    saving = false;
                    dialogError = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: _buildAgencyPlanSelectorSection(
                ctx,
                accent: accent,
                plans: activePlans,
                selectedPlanId: selectedPlanId,
                nameCtrl: nameCtrl,
                maxBusesCtrl: maxBusesCtrl,
                priceCtrl: priceCtrl,
                validityDaysCtrl: validityDaysCtrl,
                onPlanSelected: (newId) {
                  setDialogState(() {
                    selectedPlanId = newId;
                    if (newId == 'custom') {
                      nameCtrl.text = l10n.customPlanLabel;
                    } else {
                      final p = activePlans.where((item) => item.id == newId).firstOrNull;
                      if (p != null) {
                        nameCtrl.text = p.name;
                        maxBusesCtrl.text = '${p.maxBuses}';
                        priceCtrl.text = '${p.monthlyPriceInr}';
                        validityDaysCtrl.text = '${p.durationDays}';
                      }
                    }
                  });
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _plansTab() {
    final l10n = AppL10n.of(context);
    final isMobile = MediaQuery.of(context).size.width < 640;
    final q = _planSearchQuery.trim().toLowerCase();
    final filteredPlans = _plans.where((p) {
      if (_planStatusFilter == 'active' && !p.isActive) return false;
      if (_planStatusFilter == 'inactive' && p.isActive) return false;
      if (q.isNotEmpty) {
        final hay = '${p.name} ${p.badge} ${p.id}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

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
                  l10n.plansManagement,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                ElevatedButton.icon(
                  onPressed: () => _showPlanFormDialog(),
                  icon: const Icon(Icons.add_card_rounded),
                  label: Text(l10n.addPlan),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: AppDesign.filterSearchField(
                  context,
                  controller: _planSearchCtrl,
                  query: _planSearchQuery,
                  hintText: l10n.searchPlansHint,
                  accent: Colors.deepPurple,
                  onChanged: (v) => setState(() => _planSearchQuery = v),
                ),
              ),
              AppDesign.filterChipPill(
                context,
                label: l10n.filterAll,
                count: _plans.length,
                selected: _planStatusFilter == 'all',
                accent: Colors.deepPurple,
                onTap: () => setState(() => _planStatusFilter = 'all'),
              ),
              AppDesign.filterChipPill(
                context,
                label: l10n.filterActiveChip,
                count: _plans.where((p) => p.isActive).length,
                selected: _planStatusFilter == 'active',
                accent: AppDesign.emerald,
                onTap: () => setState(() => _planStatusFilter = 'active'),
              ),
              AppDesign.filterChipPill(
                context,
                label: l10n.filterInactiveChip,
                count: _plans.where((p) => !p.isActive).length,
                selected: _planStatusFilter == 'inactive',
                accent: AppDesign.amber,
                onTap: () => setState(() => _planStatusFilter = 'inactive'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: filteredPlans.isEmpty
                ? Center(
                    child: Text(
                      _plans.isEmpty ? l10n.noPlansFound : l10n.noItemsMatchFilter,
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 960
                          ? 3
                          : (constraints.maxWidth >= 620 ? 2 : 1);
                      const spacing = 14.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 104),
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: filteredPlans.map((plan) {
                            final cardColor = plan.isActive ? Colors.deepPurple : Colors.grey;
                            return SizedBox(
                              width: cardWidth,
                              child: Container(
                                decoration: AppDesign.cardDecorationOf(
                                  context,
                                  radius: 22,
                                  borderColor: cardColor.withValues(alpha: 0.24),
                                  shadowColor: cardColor,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(21),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          gradient: AppDesign.heroGradient(cardColor),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(18),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: TranslatedText(
                                                    plan.name,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 18,
                                                      fontWeight: FontWeight.w900,
                                                      color: AppDesign.inkOf(context),
                                                    ),
                                                  ),
                                                ),
                                                if (plan.badge.isNotEmpty)
                                                  AppDesign.statusBadge(
                                                    label: AutoTranslateService.instance
                                                            .getCachedOrLocal(
                                                          plan.badge,
                                                          l10n.language,
                                                        ) ??
                                                        plan.badge,
                                                    color: Colors.deepPurple,
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: Colors.deepPurple.withValues(alpha: 0.08),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                plan.monthlyPriceInr <= 0
                                                    ? '₹0 • ${plan.durationDays} Days Trial'
                                                    : '₹${plan.monthlyPriceInr}/mo${plan.yearlyPriceInr > 0 ? "  •  ₹${plan.yearlyPriceInr}/yr" : ""}',
                                                style: const TextStyle(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w900,
                                                  color: Colors.deepPurple,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                Icon(Icons.check_circle_rounded, size: 16, color: Colors.teal.shade600),
                                                const SizedBox(width: 7),
                                                Text(
                                                  l10n.maxBusesCount(plan.maxBuses),
                                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppDesign.inkOf(context)),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                const Icon(Icons.check_circle_rounded, size: 16, color: AppDesign.emerald),
                                                const SizedBox(width: 7),
                                                Expanded(
                                                  child: Text(
                                                    l10n.unlimitedCrew,
                                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppDesign.inkOf(context)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (!plan.isActive) ...[
                                              const SizedBox(height: 8),
                                              AppDesign.statusBadge(label: 'HIDDEN', color: Colors.redAccent),
                                            ],
                                            if (plan.description.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              TranslatedText(
                                                plan.description,
                                                style: TextStyle(
                                                  fontSize: 12.2,
                                                  color: AppDesign.inkMutedOf(context),
                                                  height: 1.4,
                                                ),
                                              ),
                                            ],
                                            const Divider(height: 22),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    onPressed: () => _showPlanFormDialog(initialPlan: plan),
                                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                                    label: Text(l10n.editPlan, overflow: TextOverflow.ellipsis),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                OutlinedButton.icon(
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: Colors.redAccent,
                                                    side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.35)),
                                                  ),
                                                  onPressed: () => _deletePlan(plan.id),
                                                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                                  label: Text(l10n.delete),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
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

  Future<void> _showPlanFormDialog({SubscriptionPlan? initialPlan}) async {
    final isEdit = initialPlan != null;
    final nameCtrl = TextEditingController(text: initialPlan?.name ?? '');
    final monthlyCtrl = TextEditingController(text: '${initialPlan?.monthlyPriceInr ?? 999}');
    final yearlyCtrl = TextEditingController(text: '${initialPlan?.yearlyPriceInr ?? 9999}');
    final maxBusesCtrl = TextEditingController(text: '${initialPlan?.maxBuses ?? 3}');
    final durationCtrl = TextEditingController(text: '${initialPlan?.durationDays ?? 30}');
    final badgeCtrl = TextEditingController(text: initialPlan?.badge ?? '');
    final descCtrl = TextEditingController(text: initialPlan?.description ?? '');
    final sortCtrl = TextEditingController(text: '${initialPlan?.sortOrder ?? _plans.length}');
    var isActive = initialPlan?.isActive ?? true;
    var saving = false;
    String? dialogError;

    await Navigator.of(context).push(
      AppDesign.slideFadeRoute(
        (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            const accent = Colors.deepPurple;
            final l10n = AppL10n.of(ctx);
            return PremiumFormScreen(
              title: isEdit ? l10n.editPlanTitle : l10n.createPlanTitle,
              subtitle: 'Drivers & Conductors remain unlimited on every plan',
              badgeLabel: l10n.plansTab,
              icon: Icons.workspace_premium_rounded,
              accentColor: accent,
              submitLabel: l10n.saveChangesBtn,
              submitIcon: Icons.save_rounded,
              isSubmitting: saving,
              errorText: dialogError,
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () async {
                if (nameCtrl.text.trim().isEmpty) {
                  setDialogState(() => dialogError = l10n.requiredFieldsError);
                  return;
                }
                setDialogState(() {
                  saving = true;
                  dialogError = null;
                });
                try {
                  final slug = nameCtrl.text
                      .trim()
                      .toLowerCase()
                      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                      .replaceAll(RegExp(r'^_+|_+$'), '');
                  final plan = SubscriptionPlan(
                    id: initialPlan?.id ??
                        '${slug.isEmpty ? "plan" : slug}_${DateTime.now().millisecondsSinceEpoch % 10000}',
                    name: nameCtrl.text.trim(),
                    monthlyPriceInr: (int.tryParse(monthlyCtrl.text.trim()) ?? 0).clamp(0, 1000000),
                    yearlyPriceInr: (int.tryParse(yearlyCtrl.text.trim()) ?? 0).clamp(0, 10000000),
                    maxBuses: (int.tryParse(maxBusesCtrl.text.trim()) ?? 0).clamp(0, 10000),
                    unlimitedStaff: true,
                    durationDays: (int.tryParse(durationCtrl.text.trim()) ?? 30).clamp(1, 3650),
                    badge: badgeCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    isActive: isActive,
                    sortOrder: int.tryParse(sortCtrl.text.trim()) ?? 0,
                  );
                  await FirestoreService.instance.saveSubscriptionPlan(plan);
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
                    title: 'PLAN PRICING & QUOTA',
                    icon: Icons.currency_rupee_rounded,
                    accent: accent,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: 'Plan Name *',
                          prefixIcon: Icons.label_outline,
                          accent: accent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: monthlyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Monthly ₹',
                                prefixIcon: Icons.currency_rupee_rounded,
                                accent: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: yearlyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Yearly ₹',
                                prefixIcon: Icons.calendar_today_outlined,
                                accent: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: maxBusesCtrl,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Max Buses (0 = Unlimited)',
                                prefixIcon: Icons.directions_bus_outlined,
                                accent: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: durationCtrl,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Duration (Days)',
                                prefixIcon: Icons.timelapse_rounded,
                                accent: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: badgeCtrl,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Badge Tag',
                                prefixIcon: Icons.auto_awesome_outlined,
                                accent: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: sortCtrl,
                              keyboardType: TextInputType.number,
                              decoration: premiumInputDecoration(
                                ctx,
                                label: 'Sort Order',
                                prefixIcon: Icons.sort_rounded,
                                accent: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descCtrl,
                        maxLines: 2,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: 'Features / Summary',
                          prefixIcon: Icons.notes_rounded,
                          accent: accent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          dense: true,
                          title: const Text(
                            'Active Plan (Visible in Agency Picker)',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          value: isActive,
                          onChanged: (v) => setDialogState(() => isActive = v),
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

  Future<void> _deletePlan(String planId) async {
    final l10n = AppL10n.read(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.delete),
        content: const Text('Remove this subscription plan? Existing agencies keep their saved limit.'),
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
      await FirestoreService.instance.deleteSubscriptionPlan(planId);
      await _load();
    }
  }

  String _agencyDisplayLabel(Tenant t) {
    final phone = (t.phone ?? '').trim();
    final owner = (t.ownerName ?? '').trim();
    final qualifier = phone.isNotEmpty ? phone : owner;
    return qualifier.isNotEmpty ? '${t.name} (${t.id} • $qualifier)' : '${t.name} (${t.id})';
  }

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', 'FF'), radix: 16));
    } catch (_) {
      return Colors.indigo;
    }
  }
}
