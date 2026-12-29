import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/translated_text.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';

/// Root-level overlay that:
/// 1) Syncs Night SOS Watch & minimal-quota FCM tokens on Agency/Owner login.
/// 2) Displays an unmistakable Red Emergency Alarm Banner when a live bus SOS arrives.
class SosAlarmBannerOverlay extends StatefulWidget {
  final Widget child;

  const SosAlarmBannerOverlay({
    super.key,
    required this.child,
  });

  @override
  State<SosAlarmBannerOverlay> createState() => _SosAlarmBannerOverlayState();
}

class _SosAlarmBannerOverlayState extends State<SosAlarmBannerOverlay> {
  String? _boundUid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncForAuth(context.read<AuthBloc>().state);
    });
  }

  Future<void> _syncForAuth(AuthState authState) async {
    final session = authState.session;
    if (!authState.isAuthenticated || session == null) {
      if (_boundUid != null) {
        _boundUid = null;
        SosService.instance.stopListening();
        NoticeService.instance.stopListening();
      }
      return;
    }

    if (_boundUid == session.uid) return;
    _boundUid = session.uid;

    // Live Agency suspension watch for Driver, Conductor & Agency users
    SosService.instance.startTenantStatusWatch(
      session,
      onSuspended: () {
        if (mounted) {
          try {
            context.read<TrackingBloc>().add(TrackingStopRequested());
          } catch (_) {}
        }
      },
    );

    // Two-way Owner <-> Agency notice ping listener (0 idle Firestore reads)
    NoticeService.instance.startListening(session);

    final isWatchEligible = session.role == UserRole.agent ||
        session.role == UserRole.admin ||
        session.role == UserRole.subAdmin;
    if (!isWatchEligible) {
      return;
    }

    final nightWatch =
        await SosService.instance.loadNightWatchPreference(session.uid);
    SosService.instance.startListeningForSession(
      session,
      includeOwnerWatch: nightWatch,
    );
    await SosService.instance.registerFcmTokenIfNeeded(session);
  }

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    try {
      await launchUrl(Uri.parse('tel:$cleaned'));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) => _syncForAuth(state),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          ValueListenableBuilder<List<SosAlert>>(
            valueListenable: SosService.instance.activeAlertsNotifier,
            builder: (context, alerts, _) {
              final authState = context.watch<AuthBloc>().state;
              final role = authState.role;
              final canSeeAgencyAlarm = role == UserRole.agent ||
                  ((role == UserRole.admin || role == UserRole.subAdmin) &&
                      SosService.instance.nightWatchEnabledNotifier.value);
              if (!canSeeAgencyAlarm || alerts.isEmpty) {
                return const SizedBox.shrink();
              }

              final alert = alerts.first;
              final l10n = AppL10n.of(context);
              final actorName = authState.userName ?? 'Agency';
              final unack = alert.isUnacknowledged;

              return Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: Material(
                          color: Colors.transparent,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF7F1D1D),
                                  Color(0xFFDC2626),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFDC2626).withValues(alpha: 0.48),
                                  blurRadius: 24,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AppDesign.liveDot(color: Colors.white, size: 10),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${l10n.sosAlarmHeader} • ${alert.busNumber} (${alert.tripId})',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.25),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        unack
                                            ? l10n.sosActiveBadge
                                            : l10n.sosAcknowledgedBadge,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                TranslatedText(
                                  '${l10n.sosTypeLabel(alert.type.name)}${alert.routeName.isNotEmpty ? " • ${alert.routeName}" : ""}${alert.driverName.isNotEmpty ? " • ${alert.driverName}" : ""}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (alert.note.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  TranslatedText(
                                    alert.note,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (alert.googleMapsUrl != null)
                                      _alarmBtn(
                                        icon: Icons.pin_drop_rounded,
                                        label: l10n.sosOpenMapPinBtn,
                                        onTap: () => _openUrl(alert.googleMapsUrl!),
                                      ),
                                    if (alert.driverPhone.isNotEmpty)
                                      _alarmBtn(
                                        icon: Icons.call_rounded,
                                        label: l10n.sosCallDriverBtn,
                                        onTap: () => _callPhone(alert.driverPhone),
                                      ),
                                    if (unack) ...[
                                      _alarmBtn(
                                        icon: Icons.volume_off_rounded,
                                        label: l10n.sosMuteAlarmBtn,
                                        onTap: SosService.instance.muteActiveAlarm,
                                      ),
                                      _alarmBtn(
                                        icon: Icons.verified_rounded,
                                        label: l10n.sosAcknowledgeBtn,
                                        onTap: () => SosService.instance.acknowledgeSos(
                                          alert,
                                          byName: actorName,
                                        ),
                                      ),
                                    ],
                                    _alarmBtn(
                                      icon: Icons.check_circle_outline_rounded,
                                      label: l10n.sosResolveBtn,
                                      onTap: () => SosService.instance.resolveSos(alert),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          ValueListenableBuilder<bool>(
            valueListenable: SosService.instance.tenantSuspendedNotifier,
            builder: (context, isSuspended, _) {
              final authState = context.watch<AuthBloc>().state;
              final role = authState.role;
              final isTenantRole = role == UserRole.agent ||
                  role == UserRole.driver ||
                  role == UserRole.conductor;
              if (!isSuspended || !isTenantRole || !authState.isAuthenticated) {
                return const SizedBox.shrink();
              }
              final l10n = AppL10n.of(context);
              return Positioned.fill(
                child: Material(
                  color: const Color(0xFF0A0F1E).withValues(alpha: 0.96),
                  child: SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: AppDesign.surfaceOf(context),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: Colors.redAccent.withValues(alpha: 0.55),
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent.withValues(alpha: 0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.block_rounded,
                                    color: Colors.redAccent,
                                    size: 40,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  l10n.agencyBlockedLockTitle,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    color: AppDesign.inkOf(context),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.agencyBlockedLockBody,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    color: AppDesign.inkMutedOf(context),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.redAccent,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                  ),
                                  onPressed: () {
                                    context
                                        .read<AuthBloc>()
                                        .add(AuthLogoutRequested());
                                  },
                                  icon: const Icon(Icons.logout_rounded),
                                  label: Text(l10n.logout),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _alarmBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 15),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
