import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/navigation/app_router.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';

/// Premium floating notification banner shown inside the app when a Pickup or Drop
/// stop is approached, or when the Driver/Conductor taps a system notification.
class CrewStopAlertBannerOverlay extends StatelessWidget {
  final Widget child;

  const CrewStopAlertBannerOverlay({
    super.key,
    required this.child,
  });

  Future<void> _callPassenger(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    try {
      await launchUrl(Uri.parse('tel:$cleaned'));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ValueListenableBuilder<CrewStopAlert?>(
          valueListenable: CrewStopAlertService.instance.activeAlertNotifier,
          builder: (context, alert, _) {
            if (alert == null) return const SizedBox.shrink();
            final l10n = AppL10n.of(context);
            final isDrop = alert.kind == StopAlertKind.drop;
            final accent = isDrop ? const Color(0xFFEA580C) : AppDesign.emerald;

            return Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppDesign.obsidian,
                                accent.withValues(alpha: 0.22),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.65),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.42),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isDrop
                                          ? Icons.airline_seat_recline_extra_rounded
                                          : Icons.transfer_within_a_station_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: accent,
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                isDrop ? l10n.nextDropBadge : l10n.nextPickupBadge,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.9,
                                                ),
                                              ),
                                            ),
                                            if (alert.distanceMeters > 0) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                '${(alert.distanceMeters / 1000).toStringAsFixed(1)} km',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          alert.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.dismissBtn,
                                    onPressed: CrewStopAlertService.instance.dismissBanner,
                                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                                  ),
                                ],
                              ),
                              if (alert.targets.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: alert.targets.map((target) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.18),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            target.seat,
                                            style: TextStyle(
                                              color: accent == AppDesign.emerald
                                                  ? const Color(0xFF6EE7B7)
                                                  : const Color(0xFFFDBA74),
                                              fontWeight: FontWeight.w900,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            target.passengerName,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (target.passengerPhone.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            InkWell(
                                              onTap: () => _callPassenger(target.passengerPhone),
                                              child: const Icon(
                                                Icons.call_rounded,
                                                size: 14,
                                                color: Colors.lightGreenAccent,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (alert.targets.isNotEmpty &&
                                      alert.targets.every((t) => t.ticket.id.isNotEmpty))
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor: accent.withValues(alpha: 0.28),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                                      label: Text(
                                        isDrop ? l10n.markDroppedBtn : l10n.markPickedBtn,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                      ),
                                      onPressed: () async {
                                        for (final target in alert.targets) {
                                          if (isDrop) {
                                            await CrewStopAlertService.instance.setSeatDropped(
                                              alert.tripId,
                                              target.ticket.id,
                                              target.seat,
                                            );
                                          } else {
                                            await FirestoreService.instance.markSeatPicked(
                                              target.ticket.id,
                                              target.seat,
                                            );
                                          }
                                        }
                                        CrewStopAlertService.instance.dismissBanner();
                                      },
                                    ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    icon: const Icon(Icons.fact_check_rounded, size: 15),
                                    label: Text(
                                      l10n.openMemoBtn,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                    ),
                                    onPressed: () {
                                      final stopParam = Uri.encodeComponent(alert.stopName);
                                      AppRouter.router.go(
                                        '/driver/chart/${alert.tripId}?tab=${alert.kind.name}&stop=$stopParam',
                                      );
                                      CrewStopAlertService.instance.dismissBanner();
                                    },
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
      ],
    );
  }
}
