import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/features/live_tracking/bloc/tracking_bloc.dart';

/// A clean UI overlay wrapper for the Driver Screen.
/// Embellished with status indications and localized Gujarati buttons.
class DriverControlPanel extends StatelessWidget {
  /// The driver home screen content widget.
  final Widget child;

  /// The active trip ID being verified/tracked.
  final String tripId;

  const DriverControlPanel({
    super.key,
    required this.child,
    required this.tripId,
  });

  @override
  Widget build(BuildContext context) {
    return BlocListener<TrackingBloc, TrackingState>(
      listenWhen: (previous, current) => current.errorMessage != null,
      listener: (context, state) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(state.errorMessage!),
            backgroundColor: Colors.red.shade700,
          ),
        );
      },
      child: Scaffold(
        body: Stack(
          children: [
            // Underlying driver control page
            Positioned.fill(
              child: child,
            ),

            // Persistent overlay controls panel at the bottom
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                child: BlocBuilder<TrackingBloc, TrackingState>(
                  builder: (context, state) {
                    final isActive = state.isTrackingActive;
                    return Container(
                      margin: const EdgeInsets.all(16),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B1120),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isActive ? const Color(0xFF22C55E).withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.14),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isActive ? const Color(0xFF22C55E) : Colors.grey.shade500,
                                boxShadow: [
                                  if (isActive)
                                    BoxShadow(
                                      color: const Color(0xFF22C55E).withValues(alpha: 0.65),
                                      blurRadius: 10,
                                      spreadRadius: 2,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isActive ? 'લાઇવ ટ્રેકિંગ ચાલુ છે' : 'ટ્રેકિંગ બંધ છે',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: isActive ? const Color(0xFF4ADE80) : Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'ટ્રિપ (Trip): $tripId',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.65),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),

                            // 3. Control Button
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isActive ? Colors.red.shade600 : Colors.teal.shade600,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                elevation: 2,
                              ),
                              onPressed: () {
                                if (isActive) {
                                  context.read<TrackingBloc>().add(TrackingStopRequested());
                                } else {
                                  context.read<TrackingBloc>().add(TrackingStartRequested(tripId));
                                }
                              },
                              icon: Icon(
                                isActive ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 130),
                                child: Text(
                                  isActive ? 'ટ્રેકિંગ બંધ કરો' : 'ટ્રેકિંગ શરૂ કરો',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ),
          ],
        ),
      ),
    );
  }
}
