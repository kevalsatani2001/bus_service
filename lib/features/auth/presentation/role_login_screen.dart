import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';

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
      setState(() => _error = 'કૃપા કરીને ફોન નંબર અને પિન દાખલ કરો (Please fill all fields)');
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
        _error = 'લોગિન નિષ્ફળ: ${e.toString()}';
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

    if (agencyName.isEmpty || ownerName.isEmpty || phone.isEmpty || license.isEmpty || password.isEmpty) {
      setState(() => _error = 'કૃપા કરીને બધી જરૂરી વિગતો ભરો (Please fill required fields)');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'મોબાઈલ નંબર ૧૦ અંકનો હોવો જોઈએ (Phone must be 10 digits)');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ (Password min 6 chars)');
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
        const SnackBar(
          content: Text('એજન્સી રજીસ્ટ્રેશન સફળ! સુપર એડમિન મંજૂરી માટે બાકી છે (Agency pending Admin approval)'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 6),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'નોંધણી નિષ્ફળ: ${e.toString()}';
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

    if (name.isEmpty || phone.isEmpty || license.isEmpty || vehicle.isEmpty || password.isEmpty || tenantId == null) {
      setState(() => _error = 'કૃપા કરીને બધી જરૂરી વિગતો ભરો (Please fill required fields)');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'મોબાઈલ નંબર ૧૦ અંકનો હોવો જોઈએ (Phone must be 10 digits)');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ (Password min 6 chars)');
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
        const SnackBar(
          content: Text('ડ્રાઈવર નોંધણી સફળ! હવે તમે લોગિન કરી શકો છો (Driver registered successfully)'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 4),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'નોંધણી નિષ્ફળ: ${e.toString()}';
      });
    }
  }

  Future<void> _registerAdmin() async {
    final name = _adminNameController.text.trim();
    final email = _adminEmailController.text.trim();
    final phone = _adminPhoneController.text.trim();
    final password = _adminPasswordController.text.trim();

    if (name.isEmpty || phone.isEmpty || password.isEmpty) {
      setState(() => _error = 'કૃપા કરીને બધી જરૂરી વિગતો ભરો (Please fill required fields)');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'મોબાઈલ નંબર ૧૦ અંકનો હોવો જોઈએ (Phone must be 10 digits)');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ (Password min 6 chars)');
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
        const SnackBar(
          content: Text('સુપર એડમિન નોંધણી સફળ! (Super Admin registered successfully)'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 4),
        ),
      );
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'નોંધણી નિષ્ફળ: ${e.toString()}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 760;
    final eyebrow = switch (widget.expectedRole) {
      UserRole.driver || UserRole.conductor => 'CREW OPERATIONS',
      UserRole.agent => 'AGENCY WORKSPACE',
      UserRole.admin => 'PLATFORM OWNER',
    };

    final heroHeader = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B1120), Color(0xFF162033)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: isWide
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -30,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.accentColor.withValues(alpha: 0.16),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(22, isWide ? 24 : 12, 22, 28),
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
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.arrow_back_rounded, color: Colors.white, size: 15),
                              SizedBox(width: 6),
                              Text('Hub', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: widget.accentColor.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: widget.accentColor.withValues(alpha: 0.45)),
                        ),
                        child: Text(
                          eyebrow,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: AppDesign.heroGradient(widget.accentColor),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: widget.accentColor.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(widget.icon, color: Colors.white, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isRegister ? 'નવી નોંધણી (Register)' : widget.title,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isRegister
                                  ? 'કૃપા કરીને ખાતું બનાવવા માટે માહિતી ભરો'
                                  : widget.subtitle,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.74),
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final formCard = Container(
      decoration: AppDesign.cardDecoration(radius: 26, shadowColor: AppDesign.ink),
      padding: const EdgeInsets.all(22),
      child: Column(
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
            curve: Curves.easeInOut,
            child: _isRegister ? _buildRegisterForm() : _buildLoginForm(),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.verified_user_outlined, size: 14, color: Colors.grey.shade500),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Secured Multi-Tenant SaaS Access',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppDesign.canvas,
      body: isWide
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      heroHeader,
                      const SizedBox(height: 18),
                      formCard,
                    ],
                  ),
                ),
              ),
            )
          : SingleChildScrollView(
              child: Column(
                children: [
                  heroHeader,
                  Transform.translate(
                    offset: const Offset(0, -14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: formCard,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  Widget _buildToggle() {
    return Container(
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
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
                  color: !_isRegister ? Colors.white : Colors.transparent,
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
                    'Login (લોગિન)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: !_isRegister ? AppDesign.ink : AppDesign.inkMuted,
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
                  color: _isRegister ? Colors.white : Colors.transparent,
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
                    'Register (નોંધણી)',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'MOBILE NUMBER',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: AppDesign.inkMuted,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Mobile Number (મોબાઇલ)',
            prefixIcon: Icon(Icons.phone_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'PIN / PASSWORD',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: AppDesign.inkMuted,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _pinController,
          obscureText: _obscurePin,
          keyboardType: TextInputType.visiblePassword,
          onSubmitted: (_) => _login(),
          decoration: InputDecoration(
            labelText: 'PIN / Password (૬+ અંક)',
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _loading ? null : _login,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : Icon(Icons.arrow_forward_rounded, size: 18, color: widget.accentColor),
            label: Text(
              _loading ? 'Signing in...' : 'Sign In Securely',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _agencyNameController,
          decoration: const InputDecoration(
            labelText: 'Agency Name (એજન્સી નામ) *',
            prefixIcon: Icon(Icons.business_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _agencyOwnerController,
          decoration: const InputDecoration(
            labelText: 'Owner Name (માલિકનું નામ) *',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _agencyEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email Address (ઈમેલ) *',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _agencyPhoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone Number (મોબાઈલ) *',
            prefixIcon: Icon(Icons.phone_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _agencyLicenseController,
          decoration: const InputDecoration(
            labelText: 'Business License No. (લાઈસન્સ) *',
            prefixIcon: Icon(Icons.badge_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _agencyPasswordController,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Password / PIN (૬+ અંક) *',
            prefixIcon: const Icon(Icons.lock_outline),
            border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.accentColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _loading ? null : _registerAgency,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : const Text('Register Agency (નોંધણી કરો)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ],
    );
  }

  Widget _buildDriverRegisterForm() {
    if (_loadingAgencies) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_approvedAgencies.isEmpty) {
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'રજીસ્ટ્રેશન કરવા માટે કોઈ મંજૂર એજન્સી ઉપલબ્ધ નથી. કૃપા કરીને સુપર એડમિનનો સંપર્ક કરો.\n(No approved agencies available. Please contact Super Admin.)',
              style: TextStyle(color: Colors.red, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          ElevatedButton.icon(
            onPressed: _loadAgencies,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry (ફરી પ્રયાસ કરો)'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _driverNameController,
          decoration: const InputDecoration(
            labelText: 'Full Name (આખું નામ) *',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _driverEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email Address (ઈમેલ) *',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _driverPhoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone Number (મોબાઈલ) *',
            prefixIcon: Icon(Icons.phone_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _driverLicenseController,
          decoration: const InputDecoration(
            labelText: 'Driver License Number (લાઈસન્સ) *',
            prefixIcon: Icon(Icons.card_membership_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _driverVehicleController,
          decoration: const InputDecoration(
            labelText: 'Vehicle Number & Details (વાહન વિગત) *',
            prefixIcon: Icon(Icons.directions_bus_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _selectedAgencyId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Select Agency (એજન્સી પસંદ કરો) *',
            prefixIcon: Icon(Icons.business_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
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
          decoration: InputDecoration(
            labelText: 'Password / PIN (૬+ અંક) *',
            prefixIcon: const Icon(Icons.lock_outline),
            border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.accentColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _loading ? null : _registerDriver,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : const Text('Register Driver (નોંધણી કરો)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ],
    );
  }

  Widget _buildAdminRegisterForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _adminNameController,
          decoration: const InputDecoration(
            labelText: 'Full Name (પૂરું નામ) *',
            prefixIcon: Icon(Icons.person_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email Address (ઈમેલ) (વૈકલ્પિક)',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminPhoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone Number (મોબાઈલ) *',
            prefixIcon: Icon(Icons.phone_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminPasswordController,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Password / PIN (૬+ અંક) *',
            prefixIcon: const Icon(Icons.lock_outline),
            border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.accentColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _loading ? null : _registerAdmin,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : const Text('Register Admin (નોંધણી)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ],
    );
  }
}
