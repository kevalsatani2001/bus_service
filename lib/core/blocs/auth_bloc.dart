import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/user_staff.dart';
import 'package:bus_service/core/services/auth_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';
import 'package:bus_service/features/live_tracking/services/driver_tracking_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;

abstract class AuthEvent {}

class AuthLoginRequested extends AuthEvent {
  final AuthUserSession session;
  AuthLoginRequested(this.session);
}

class AuthLogoutRequested extends AuthEvent {}

class AuthState {
  final bool isAuthenticated;
  final AuthUserSession? session;

  const AuthState({required this.isAuthenticated, this.session});

  UserRole? get role => session?.role;
  String? get tenantId => session?.tenantId;
  String? get userId => session?.uid;
  String? get userName => session?.name;

  factory AuthState.initial() => const AuthState(isAuthenticated: false, session: null);
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({AuthUserSession? initialSession})
      : super(
          initialSession != null
              ? AuthState(isAuthenticated: true, session: initialSession)
              : AuthState.initial(),
        ) {
    FirestoreService.instance.setSessionTenantId(initialSession?.tenantId);

    on<AuthLoginRequested>((event, emit) {
      FirestoreService.instance.setSessionTenantId(event.session.tenantId);
      emit(AuthState(isAuthenticated: true, session: event.session));
    });

    on<AuthLogoutRequested>((event, emit) async {
      final previousSession = state.session;
      // Delete FCM token doc + unsubscribe topics BEFORE signing out while auth UID is valid.
      try {
        await SosService.instance.unregisterPushOnLogout(previousSession);
      } catch (_) {}
      NoticeService.instance.stopListening();
      CrewStopAlertService.instance.resetOnLogout();
      try {
        await DriverTrackingService.stopTracking();
      } catch (_) {}

      final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
      if (!isTesting) {
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {}
      }
      FirestoreService.instance.setSessionTenantId(null);
      emit(AuthState.initial());
    });
  }

  /// Convenience for login screens.
  Future<String?> loginWithCredentials({
    required String phone,
    required String pin,
    UserRole? expectedRole,
    List<UserRole>? alsoAllowRoles,
  }) async {
    try {
      final session = await AuthService.instance.login(
        phone: phone,
        pin: pin,
        expectedRole: expectedRole,
        alsoAllowRoles: alsoAllowRoles,
      );
      if (session == null) return AppL10n.current.invalidCredentialsOrRole;
      final allowed = <UserRole>{
        if (expectedRole != null) expectedRole,
        ...?alsoAllowRoles,
      };
      if (allowed.isNotEmpty && !allowed.contains(session.role)) {
        return AppL10n.current.loginNotForRole(_roleLabel(expectedRole ?? session.role));
      }
      add(AuthLoginRequested(session));
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return AppL10n.current.loginFailed(e);
    }
  }

  String _roleLabel(UserRole role) {
    final l10n = AppL10n.current;
    return switch (role) {
      UserRole.admin => l10n.admin,
      UserRole.subAdmin => l10n.subAdminRole,
      UserRole.agent => l10n.agency,
      UserRole.branch => l10n.branchOfficeRole,
      UserRole.driver => l10n.driverRole,
      UserRole.conductor => l10n.conductorRole,
    };
  }
}
