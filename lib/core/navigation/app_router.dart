import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bus_service/core/models/user_staff.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'stub_screens.dart';
import 'package:bus_service/features/auth/presentation/admin_screens.dart';
import 'package:bus_service/features/ticket_verification/presentation/passenger_scan_screen.dart';
import 'package:bus_service/features/ticket_verification/presentation/driver_validator_screen.dart';
import 'package:bus_service/features/driver/presentation/passenger_chart_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';
import 'dart:async';

/// A Mock authentication service to manage user roles and authentication state.
/// Exposes login/logout capabilities and integrates with [GoRouter.refreshListenable]
/// to trigger route guard redirects.
class MockAuthService extends ChangeNotifier {
  bool _isAuthenticated = false;
  UserRole? _role;
  AuthUserSession? _session;
  StreamSubscription? _subscription;

  bool get isAuthenticated => _isAuthenticated;
  UserRole? get role => _role;
  AuthUserSession? get session => _session;

  void bindBloc(AuthBloc bloc) {
    _subscription?.cancel();
    _isAuthenticated = bloc.state.isAuthenticated;
    _role = bloc.state.role;
    _session = bloc.state.session;

    _subscription = bloc.stream.listen((state) {
      _isAuthenticated = state.isAuthenticated;
      _role = state.role;
      _session = state.session;
      notifyListeners();
    });
  }

  /// Test helper — logs in with a minimal session for the given role.
  void login(UserRole role, {AuthBloc? bloc}) {
    final session = AuthUserSession(
      uid: 'test-${role.name}',
      name: 'Test ${role.name}',
      phone: '9999999999',
      role: role,
      tenantId: (role == UserRole.admin || role == UserRole.subAdmin) ? '' : 'T1',
    );
    if (bloc != null) {
      bloc.add(AuthLoginRequested(session));
    } else {
      _isAuthenticated = true;
      _role = role;
      _session = session;
      notifyListeners();
    }
  }

  void logout({AuthBloc? bloc}) {
    if (bloc != null) {
      bloc.add(AuthLogoutRequested());
    } else {
      _isAuthenticated = false;
      _role = null;
      _session = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// The AppRouter class manages the go_router configuration, path definitions,
/// and role-based redirection guards for both mobile and web routes.
class AppRouter {
  /// The authentication service that provides state updates to the router.
  static final MockAuthService authService = MockAuthService();

  static Page<void> _motionPage(GoRouterState state, Widget child) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      child: child,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return AppDesign.slideFadeTransition(
          animation,
          child,
          beginOffset: const Offset(0, 0.035),
          beginScale: 0.985,
        );
      },
    );
  }

  /// Router configurations and path matching.
  static final GoRouter router = GoRouter(
    initialLocation: '/',
    refreshListenable: authService,
    redirect: (context, state) => redirectGuard(context, state),
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Text('Error: Route ${state.uri} does not exist.', style: const TextStyle(fontSize: 16, color: Colors.red)),
      ),
    ),
    routes: [
      // 1. Mobile Home Menu Selector (initial route)
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => _motionPage(state, const PassengerHomeScreen()),
      ),

      // 2. Mobile QR Scanner for passengers
      GoRoute(
        path: '/passenger/scan',
        pageBuilder: (context, state) => _motionPage(state, const PassengerScanScreen()),
      ),

      // 3. Mobile Public Trip Details Route (with error boundaries)
      GoRoute(
        path: '/passenger/trip-details',
        pageBuilder: (context, state) => _motionPage(state, const TripDetailsScreen(ticketHash: '')),
      ),
      GoRoute(
        path: '/passenger/trip-details/:ticketHash',
        pageBuilder: (context, state) {
          final ticketHash = state.pathParameters['ticketHash'] ?? '';
          return _motionPage(state, TripDetailsScreen(ticketHash: ticketHash));
        },
      ),

      // Public tracking URL (track.html?ticket=TICK-1042 or /track/TICK-1042)
      GoRoute(
        path: '/track',
        redirect: (context, state) {
          final ticket = state.uri.queryParameters['ticket'] ?? '';
          return ticket.isNotEmpty ? '/passenger/trip-details/$ticket' : '/passenger/scan';
        },
      ),
      GoRoute(
        path: '/track/:ticketHash',
        redirect: (context, state) {
          final hash = state.pathParameters['ticketHash'] ?? '';
          return '/passenger/trip-details/$hash';
        },
      ),

      // 4. Super Admin Web Routes
      GoRoute(
        path: '/admin/login',
        pageBuilder: (context, state) => _motionPage(state, const AdminLoginScreen()),
      ),
      GoRoute(
        path: '/admin/dashboard',
        pageBuilder: (context, state) => _motionPage(state, const AdminDashboardScreen()),
      ),

      // 5. Agency & Sub-Office (Branch) Portal Web Routes
      GoRoute(
        path: '/agency/login',
        pageBuilder: (context, state) => _motionPage(state, const AgencyLoginScreen()),
      ),
      GoRoute(
        path: '/agency/dashboard',
        pageBuilder: (context, state) => _motionPage(state, const AgencyDashboardScreen()),
      ),
      GoRoute(
        path: '/branch/login',
        pageBuilder: (context, state) => _motionPage(state, const BranchLoginScreen()),
      ),
      GoRoute(
        path: '/branch/dashboard',
        pageBuilder: (context, state) => _motionPage(state, const AgencyDashboardScreen()),
      ),

      // 6. Driver Mobile Routes
      GoRoute(
        path: '/driver/login',
        pageBuilder: (context, state) => _motionPage(state, const DriverLoginScreen()),
      ),
      GoRoute(
        path: '/driver/home',
        pageBuilder: (context, state) => _motionPage(state, const DriverHomeScreen()),
      ),

      // 7. Driver verify boarding scanner (with error boundary)
      GoRoute(
        path: '/driver/verify',
        pageBuilder: (context, state) => _motionPage(
          state,
          const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Error: Missing Trip ID argument. Please access verification through the driver portal.',
                  style: TextStyle(fontSize: 16, color: Colors.red, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/driver/verify/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return _motionPage(state, DriverValidatorScreen(tripId: tripId));
        },
      ),
      GoRoute(
        path: '/driver/chart/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          final initialTab = state.uri.queryParameters['tab'] == 'drop' ? 1 : 0;
          final highlightStop = state.uri.queryParameters['stop'] ?? '';
          return _motionPage(
            state,
            PassengerChartScreen(
              tripId: tripId,
              initialTab: initialTab,
              highlightStop: highlightStop,
            ),
          );
        },
      ),
    ],
  );

  /// Performs checks to guard routes and redirect to the correct screen.
  static String? redirectGuard(BuildContext context, GoRouterState state) {
    final path = state.uri.path;

    // 0. Enforce single-role flavor isolation (redirects '/' & disallowed paths to flavor home)
    if (AppFlavorConfig.isSingleRole) {
      if (path == '/' || !AppFlavorConfig.isRouteAllowed(path)) {
        return AppFlavorConfig.homeRoute;
      }
    }

    final isAdminPath = path.startsWith('/admin/dashboard');
    final isAgencyPath = path.startsWith('/agency/dashboard');
    final isBranchPath = path.startsWith('/branch/dashboard');
    final isDriverPath = path.startsWith('/driver/home') ||
        path.startsWith('/driver/verify') ||
        path.startsWith('/driver/chart');

    // 1. Guard Super Admin / Sub-Admin Routes
    if (isAdminPath) {
      if (!authService.isAuthenticated ||
          (authService.role != UserRole.admin && authService.role != UserRole.subAdmin)) {
        return '/admin/login';
      }
    }

    // 2. Guard Agency Portal Routes (Main Agency or Admin only; Branch goes to /branch/dashboard)
    if (isAgencyPath) {
      if (!authService.isAuthenticated) {
        return '/agency/login';
      }
      if (authService.role == UserRole.branch) {
        return '/branch/dashboard';
      }
      if (authService.role != UserRole.agent &&
          authService.role != UserRole.admin &&
          authService.role != UserRole.subAdmin) {
        return '/agency/login';
      }
    }

    // 2b. Guard Branch (Peta Office) Portal Routes
    if (isBranchPath) {
      if (!authService.isAuthenticated ||
          (authService.role != UserRole.branch &&
              authService.role != UserRole.agent &&
              authService.role != UserRole.admin &&
              authService.role != UserRole.subAdmin)) {
        return '/branch/login';
      }
    }

    // 3. Guard Driver Routes
    if (isDriverPath) {
      if (!authService.isAuthenticated ||
          (authService.role != UserRole.driver && authService.role != UserRole.conductor)) {
        return '/driver/login';
      }
    }

    // 4. Auto-redirect from login screen to dashboard if already authenticated with correct role
    if (path == '/admin/login' &&
        authService.isAuthenticated &&
        (authService.role == UserRole.admin || authService.role == UserRole.subAdmin)) {
      return '/admin/dashboard';
    }
    if ((path == '/agency/login' || path == '/branch/login') &&
        authService.isAuthenticated) {
      if (authService.role == UserRole.branch) {
        return '/branch/dashboard';
      }
      if (authService.role == UserRole.agent ||
          authService.role == UserRole.admin ||
          authService.role == UserRole.subAdmin) {
        return '/agency/dashboard';
      }
    }
    if (path == '/driver/login' &&
        authService.isAuthenticated &&
        (authService.role == UserRole.driver || authService.role == UserRole.conductor)) {
      return '/driver/home';
    }

    return null; // Return null to proceed to the target route
  }
}
