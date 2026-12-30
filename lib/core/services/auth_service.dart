import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/user_staff.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

/// Handles phone + PIN login with pure Firebase Authentication.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  Future<AuthUserSession?> login({
    required String phone,
    required String pin,
    UserRole? expectedRole,
    List<UserRole>? alsoAllowRoles,
  }) async {
    final normalizedPhone = _normalizePhone(phone);
    if (normalizedPhone.isEmpty || pin.isEmpty) return null;

    final allowedRoles = <UserRole>{
      if (expectedRole != null) expectedRole,
      ...?alsoAllowRoles,
    };

    AuthUserSession? session;
    final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    if (isTesting) {
      // 1. Try Firestore staff collection (offline fallback for unit tests)
      final fromDb = await FirestoreService.instance.authenticate(normalizedPhone, pin);
      if (fromDb != null) {
        if (allowedRoles.isNotEmpty && !allowedRoles.contains(fromDb.role)) return null;
        session = fromDb;
      }
    } else {
      // 1. Try Firebase Auth sign in
      final email = '$normalizedPhone@mytravels.com';
      late final UserCredential credential;
      try {
        credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: pin,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'invalid-credential' || e.code == 'wrong-password' || e.code == 'user-disabled') {
          throw AuthException(AppL10n.current.incorrectPhoneOrPassword);
        } else {
          throw AuthException(AppL10n.current.authErrorMsg(e.message ?? e.code));
        }
      } catch (e) {
        throw AuthException(AppL10n.current.authErrorMsg(e));
      }

      if (credential.user != null) {
        final uid = credential.user!.uid;
        final staff = await FirestoreService.instance.getStaffById(uid);
        if (staff != null) {
          if (allowedRoles.isNotEmpty && !allowedRoles.contains(staff.role)) return null;
          session = AuthUserSession(
            uid: staff.uid,
            name: staff.name,
            phone: staff.phone,
            role: staff.role,
            tenantId: staff.tenantId,
            branchName: staff.branchName ?? '',
            branchCity: staff.branchCity ?? '',
            branchCommissionPercent: staff.commissionPercent,
            branchCharterCommissionPercent: staff.charterCommissionPercent,
          );
        } else {
          throw AuthException(AppL10n.current.staffProfileNotFound);
        }
      }
    }

    if (session == null) return null;

    FirestoreService.instance.setSessionTenantId(session.tenantId);

    // Check Tenant activation status
    if (session.role != UserRole.admin &&
        session.role != UserRole.subAdmin &&
        session.tenantId.isNotEmpty) {
      final tenant = await FirestoreService.instance.getTenant(session.tenantId);
      if (tenant != null) {
        if (tenant.status == 'pending' || !tenant.isActive) {
          throw AuthException(AppL10n.current.agencyPendingApprovalErr);
        }
        if (tenant.status == 'blocked') {
          throw AuthException(AppL10n.current.agencyBlockedErr);
        }
      }
    }

    return session;
  }

  /// Restores an existing FirebaseAuth session on web refresh (F5) or app restart
  /// using Smart TTL cached staff/tenant lookups (minimal Firestore cost).
  Future<AuthUserSession?> restoreSession() async {
    final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTesting) return null;
    try {
      var user = FirebaseAuth.instance.currentUser;
      user ??= await FirebaseAuth.instance
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (user == null) return null;

      final staff = await FirestoreService.instance.getStaffById(user.uid);
      if (staff == null) return null;

      if (staff.role != UserRole.admin &&
          staff.role != UserRole.subAdmin &&
          staff.tenantId.isNotEmpty) {
        final tenant = await FirestoreService.instance.getTenant(staff.tenantId);
        if (tenant != null &&
            (tenant.status == 'pending' ||
                !tenant.isActive ||
                tenant.status == 'blocked')) {
          await FirebaseAuth.instance.signOut();
          return null;
        }
      }

      final session = AuthUserSession(
        uid: staff.uid,
        name: staff.name,
        phone: staff.phone,
        role: staff.role,
        tenantId: staff.tenantId,
        branchName: staff.branchName ?? '',
        branchCity: staff.branchCity ?? '',
        branchCommissionPercent: staff.commissionPercent,
        branchCharterCommissionPercent: staff.charterCommissionPercent,
      );
      FirestoreService.instance.setSessionTenantId(session.tenantId);
      return session;
    } catch (_) {
      return null;
    }
  }

  String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }
}
