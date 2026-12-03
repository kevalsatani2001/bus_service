import 'package:flutter/material.dart';
import '../../../core/widgets/premium_form_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';
import 'package:bus_service/features/auth/presentation/role_login_screen.dart';

class AdminLoginScreen extends StatelessWidget {
  const AdminLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleLoginScreen(
      title: 'Super Admin Login',
      subtitle: 'App owner panel — agencies, staff ane system manage karo',
      icon: Icons.admin_panel_settings_outlined,
      accentColor: Colors.deepPurple,
      expectedRole: UserRole.admin,
      successRoute: '/admin/dashboard',
    );
  }
}

class AgencyLoginScreen extends StatelessWidget {
  const AgencyLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleLoginScreen(
      title: 'Agency Login',
      subtitle: 'Booking office — ticket book karo, QR generate karo, trips manage karo',
      icon: Icons.storefront_outlined,
      accentColor: Colors.teal,
      expectedRole: UserRole.agent,
      successRoute: '/agency/dashboard',
      alsoAllowRoles: [UserRole.admin],
    );
  }
}

class DriverLoginScreen extends StatelessWidget {
  const DriverLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleLoginScreen(
      title: 'Driver / Conductor Login',
      subtitle: 'GPS tracking, passenger chart ane boarding verification',
      icon: Icons.directions_bus_filled_rounded,
      accentColor: Color(0xFFEA580C),
      expectedRole: UserRole.driver,
      successRoute: '/driver/home',
      alsoAllowRoles: [UserRole.conductor],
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
        const SnackBar(content: Text('એજન્સી મંજૂર કરવામાં આવી છે! (Agency Approved)')),
      );
    }
  }

  Future<void> _blockAgency(String tenantId) async {
    setState(() => _loading = true);
    await FirestoreService.instance.updateTenantStatus(tenantId, 'blocked');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('એજન્સી બ્લોક કરવામાં આવી છે! (Agency Blocked)')),
      );
    }
  }

  Future<void> _unblockAgency(String tenantId) async {
    setState(() => _loading = true);
    await FirestoreService.instance.updateTenantStatus(tenantId, 'approved');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('એજન્સી અનબ્લોક કરવામાં આવી છે! (Agency Unblocked)')),
      );
    }
  }

  Future<void> _deleteAgency(String tenantId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Agency?'),
        content: const Text('Are you sure you want to delete this agency? All associated staff will also be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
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
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User?'),
        content: const Text('Are you sure you want to delete this driver/staff?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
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
            return PremiumFormScreen(
              title: 'નવી Agency ઉમેરો (Add Agency)',
              subtitle: 'Agency + booking office agent ek sathe create thase.',
              badgeLabel: 'New Agency',
              icon: Icons.storefront_rounded,
            accentColor: accent,
            submitLabel: 'Create Agency',
            submitIcon: Icons.add_business_rounded,
            isSubmitting: saving,
            errorText: dialogError,
            onCancel: () => Navigator.pop(ctx),
            onSubmit: () async {
              if (nameCtrl.text.trim().isEmpty ||
                  ownerCtrl.text.trim().isEmpty ||
                  phoneCtrl.text.trim().isEmpty ||
                  licenseCtrl.text.trim().isEmpty) {
                setDialogState(() => dialogError = 'Please fill all required (*) fields');
                return;
              }
              if (passwordCtrl.text.trim().length < 6) {
                setDialogState(() => dialogError = 'Password must be at least 6 characters');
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
                  title: 'Agency & Owner',
                  icon: Icons.business_outlined,
                  accent: accent,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Agency Name *',
                        prefixIcon: Icons.storefront_outlined,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ownerCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Owner Name *',
                        prefixIcon: Icons.person_outline,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: licenseCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Business License No. *',
                        prefixIcon: Icons.badge_outlined,
                        accent: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: 'Login & Contact',
                  icon: Icons.lock_outline_rounded,
                  accent: accent,
                  children: [
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Email Address',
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
                        label: 'Phone/Login Number *',
                        prefixIcon: Icons.phone_outlined,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passwordCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'PIN/Password (6+ chars) *',
                        prefixIcon: Icons.key_outlined,
                        accent: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: 'Branding & Approval',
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
                        title: const Text(
                          'Auto-Approve Agency',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text('Directly activate agency', style: TextStyle(fontSize: 11.5)),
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
            return PremiumFormScreen(
              title: 'નવો ડ્રાઇવર / સ્ટાફ ઉમેરો (Add Driver/Staff)',
              subtitle: 'Assign crew or booking agent directly to an agency',
              badgeLabel: 'New Crew',
              icon: Icons.group_add_rounded,
            accentColor: staffAccent,
            submitLabel: 'Save Staff',
            submitIcon: Icons.person_add_alt_1_rounded,
            isSubmitting: saving,
            errorText: dialogError,
            onCancel: () => Navigator.pop(ctx),
            onSubmit: () async {
              if (tenantId == null || phoneCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) {
                setDialogState(() => dialogError = 'Please fill all required (*) fields');
                return;
              }
              if (role == UserRole.driver && (licenseCtrl.text.trim().isEmpty || vehicleCtrl.text.trim().isEmpty)) {
                setDialogState(() => dialogError = 'License and Vehicle Number are required for drivers');
                return;
              }
              if (pinCtrl.text.trim().length < 6) {
                setDialogState(() => dialogError = 'Password must be at least 6 characters');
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
                  title: 'Agency & Role',
                  icon: Icons.apartment_rounded,
                  accent: staffAccent,
                  children: [
                    DropdownButtonFormField<String>(
                      value: tenantId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Agency',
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
                      options: const [
                        (value: UserRole.driver, label: 'Driver', icon: Icons.drive_eta_outlined),
                        (value: UserRole.conductor, label: 'Conductor', icon: Icons.confirmation_num_outlined),
                        (value: UserRole.agent, label: 'Agent', icon: Icons.support_agent_outlined),
                      ],
                      onChanged: (v) => setDialogState(() => role = v),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PremiumFormSection(
                  title: 'Staff Identity & Access',
                  icon: Icons.badge_outlined,
                  accent: staffAccent,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: premiumInputDecoration(
                        ctx,
                        label: 'Name *',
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
                        label: 'Mobile *',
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
                        label: 'Email Address',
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
                          label: 'License Number *',
                          prefixIcon: Icons.card_membership_outlined,
                          accent: staffAccent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: vehicleCtrl,
                        decoration: premiumInputDecoration(
                          ctx,
                          label: 'Vehicle Number *',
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
                        label: 'PIN/Password (6+ chars) *',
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
        title: const Text('Super Admin Panel', overflow: TextOverflow.ellipsis),
        backgroundColor: AppDesign.obsidian,
        foregroundColor: Colors.white,
        actions: [
          const ThemeModeButton(onDarkSurface: true, compact: true),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _load(forceRefresh: true),
            tooltip: 'Refresh',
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
          IconButton(icon: const Icon(Icons.logout_rounded), onPressed: _logout, tooltip: 'Logout'),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : isMobile
              ? _buildTab()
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
                      destinations: const [
                        NavigationRailDestination(icon: Icon(Icons.dashboard_rounded), label: Text('Overview')),
                        NavigationRailDestination(icon: Icon(Icons.business_rounded), label: Text('Agencies')),
                        NavigationRailDestination(icon: Icon(Icons.people_rounded), label: Text('Drivers')),
                      ],
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1240),
                          child: _buildTab(),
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
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'Overview'),
                  NavigationDestination(icon: Icon(Icons.business_rounded), label: 'Agencies'),
                  NavigationDestination(icon: Icon(Icons.people_rounded), label: 'Drivers'),
                ],
              ),
            )
          : null,
      floatingActionButton: _tabIndex == 1
          ? FloatingActionButton.extended(
              onPressed: _showAddAgencyDialog,
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('Add Agency'),
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
            )
          : _tabIndex == 2
              ? FloatingActionButton.extended(
                  onPressed: _showAddStaffDialog,
                  icon: const Icon(Icons.person_add_rounded),
                  label: const Text('Add Staff/Driver'),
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
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _overviewTab() {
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
            child: Stack(
              children: [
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
                        label: 'PLATFORM CONTROL CENTER',
                        color: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                        icon: Icons.shield_rounded,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Platform Overview',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.6),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tamari app no malik panel — ahiya thi badhi agencies ane staff manage karo.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              ],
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
                  _statCard('Total Agencies', '${_tenants.length}', Icons.business_rounded, Colors.teal, cardWidth),
                  _statCard('Total Drivers', '$totalDrivers', Icons.directions_bus_rounded, Colors.orange, cardWidth),
                  _statCard('Total Bookings', '$_totalTicketCount', Icons.confirmation_number_rounded, Colors.blue, cardWidth),
                  _statCard('Total Revenue', '₹$totalRevenue', Icons.currency_rupee_rounded, Colors.green, cardWidth),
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
                      child: Text('Quick Guide (માલિક માટે)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: AppDesign.inkOf(context))),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _guideRow('1', '"Agencies" tab → pending એજન્સીઓ મંજૂર કરો અથવા નવી એજન્સી ઉમેરો (Mobile + Password)'),
                const SizedBox(height: 8),
                _guideRow('2', '"Drivers" tab → ડ્રાઇવર ની વિગતો જુઓ, એજન્સી દ્વારા ફિલ્ટર કરો'),
                const SizedBox(height: 8),
                _guideRow('3', 'એજન્સી લોગિન કરી ને બસ અને બુકિંગ સેવાઓનું સંચાલન કરી શકે છે'),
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
                AppDesign.statusBadge(label: 'LIVE', color: color),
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
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text('Agencies Management', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ElevatedButton.icon(
                  onPressed: _showAddAgencyDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Agency'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'Pending Approval'),
                Tab(text: 'Approved'),
                Tab(text: 'Blocked'),
              ],
              labelColor: Colors.deepPurple,
              unselectedLabelColor: Colors.grey,
              indicatorColor: Colors.deepPurple,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAgencyList(pendingAgencies, 'No pending approvals'),
                  _buildAgencyList(approvedAgencies, 'No approved agencies'),
                  _buildAgencyList(blockedAgencies, 'No blocked agencies'),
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

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 84),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final t = list[index];
        final agencyStaff = _allStaff.where((s) => s.tenantId == t.id).toList();
        final agent = agencyStaff.where((s) => s.role == UserRole.agent).firstOrNull;

        final tColor = _parseColor(t.themeColorHex);
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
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
            title: Text(t.name, style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context))),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Text('ID: ${t.id}', style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 8),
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
                      Text('Owner Name: ${t.ownerName ?? "N/A"}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('Email: ${t.email ?? "N/A"}'),
                      Text('Phone/Login ID: ${t.phone ?? agent?.phone ?? "N/A"}'),
                      Text('License No: ${t.businessLicenseNo ?? "N/A"}'),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${agencyStaff.length} Staff members'),
                      Text('Created: ${t.createdAt.day}/${t.createdAt.month}/${t.createdAt.year}'),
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
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                      onPressed: () => _deleteAgency(t.id),
                      icon: const Icon(Icons.delete),
                      label: const Text('Reject & Delete'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: () => _approveAgency(t.id),
                      icon: const Icon(Icons.check),
                      label: const Text('Approve'),
                    ),
                  ] else if (t.status == 'approved') ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.orange),
                      onPressed: () => _blockAgency(t.id),
                      icon: const Icon(Icons.block),
                      label: const Text('Block'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => _deleteAgency(t.id),
                      icon: const Icon(Icons.delete),
                      label: const Text('Delete'),
                    ),
                  ] else if (t.status == 'blocked') ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: () => _unblockAgency(t.id),
                      icon: const Icon(Icons.check),
                      label: const Text('Unblock & Approve'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => _deleteAgency(t.id),
                      icon: const Icon(Icons.delete),
                      label: const Text('Delete'),
                    ),
                  ],
                ],
              )
            ],
          ),
        );
      },
    );
  }

  Widget _driverTab() {
    final drivers = _allStaff.where((s) => s.role == UserRole.driver).toList();
    final isMobile = MediaQuery.of(context).size.width < 640;

    // Filter drivers
    final filteredDrivers = drivers.where((d) {
      final matchesAgency = _selectedFilterAgencyId == null || d.tenantId == _selectedFilterAgencyId;
      final matchesSearch = d.name.toLowerCase().contains(_driverSearchQuery.toLowerCase()) || d.phone.contains(_driverSearchQuery);
      return matchesAgency && matchesSearch;
    }).toList();

    final agencyDropdown = DropdownButtonFormField<String?>(
      value: _selectedFilterAgencyId,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Filter by Agency', border: OutlineInputBorder()),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('All Agencies (બધી એજન્સીઓ)', overflow: TextOverflow.ellipsis)),
        ..._tenants.where((t) => t.status == 'approved' || t.isActive).map((t) => DropdownMenuItem<String?>(
              value: t.id,
              child: Text(t.name, overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: (val) => setState(() => _selectedFilterAgencyId = val),
    );

    final searchField = TextField(
      decoration: const InputDecoration(
        labelText: 'Search by Name or Phone',
        prefixIcon: Icon(Icons.search),
        border: OutlineInputBorder(),
      ),
      onChanged: (val) => setState(() => _driverSearchQuery = val),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(isMobile ? 16 : 24, isMobile ? 16 : 24, isMobile ? 16 : 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text('Drivers Management', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                onPressed: _showAddStaffDialog,
                icon: const Icon(Icons.person_add),
                label: const Text('Add Driver'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
              ),
            ],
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
                ? const Center(child: Text('No drivers found matching criteria'))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 84),
                    itemCount: filteredDrivers.length,
                    itemBuilder: (context, index) {
                      final driver = filteredDrivers[index];
                      final agencyName = _tenants.where((t) => t.id == driver.tenantId).map((t) => t.name).firstOrNull ?? driver.tenantId;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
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
                          title: Text(driver.name, style: TextStyle(fontWeight: FontWeight.w800, color: AppDesign.inkOf(context))),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Phone: ${driver.phone} • Agency: $agencyName\nLicense: ${driver.licenseNumber ?? "N/A"} • Vehicle: ${driver.vehicleDetails ?? "N/A"}',
                              style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 12.2, height: 1.35),
                            ),
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                            onPressed: () => _deleteStaff(driver.uid),
                            tooltip: 'Remove Driver',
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
