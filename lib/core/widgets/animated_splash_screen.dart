import 'package:flutter/material.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/animated_bus_logo.dart';

/// Premium animated launch splash overlay shown cleanly on app cold start.
/// Drives concentric GPS radar waves, spring-scaled custom app logo, gradient
/// wordmark entrance, highway progress sweep, and cross-fade handoff into app.
class AnimatedSplashOverlay extends StatefulWidget {
  final Widget child;
  final Color accentColor;
  final bool enabled;
  final Duration duration;
  final VoidCallback? onCompleted;

  const AnimatedSplashOverlay({
    super.key,
    required this.child,
    this.accentColor = const Color(0xFF4F46E5),
    this.enabled = true,
    this.duration = const Duration(milliseconds: 2400),
    this.onCompleted,
  });

  @override
  State<AnimatedSplashOverlay> createState() => _AnimatedSplashOverlayState();
}

class _AnimatedSplashOverlayState extends State<AnimatedSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoProgress;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _dismissed = !widget.enabled;
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _logoProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.84, curve: Curves.linear),
    );
    if (widget.enabled) {
      _controller.addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _dismissed = true);
          widget.onCompleted?.call();
        }
      });
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skipSplash() {
    if (_dismissed) return;
    _controller.stop();
    setState(() => _dismissed = true);
    widget.onCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return widget.child;

    final accent = widget.accentColor;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;

            // Fade + slight zoom-out during final 18% (0.82 -> 1.0)
            final exitT = ((t - 0.82) / 0.18).clamp(0.0, 1.0);
            final overlayOpacity = (1.0 - Curves.easeInCubic.transform(exitT)).clamp(0.0, 1.0);
            final overlayScale = 1.0 + 0.04 * Curves.easeOutCubic.transform(exitT);

            // Logo pop-in (0.0 -> 0.36)
            final logoT = (t / 0.36).clamp(0.0, 1.0);
            final logoScale = 0.72 + 0.28 * Curves.easeOutBack.transform(logoT);
            final logoOpacity = Curves.easeOut.transform(logoT).clamp(0.0, 1.0);

            // Radar wave expansion rings (continuous along finite timeline)
            final ring1T = (t / 0.78).clamp(0.0, 1.0);
            final ring2T = ((t - 0.16) / 0.72).clamp(0.0, 1.0);

            // Wordmark rise (0.18 -> 0.52)
            final textT = ((t - 0.18) / 0.34).clamp(0.0, 1.0);
            final textOpacity = Curves.easeOutCubic.transform(textT).clamp(0.0, 1.0);
            final textOffsetY = (1.0 - Curves.easeOutCubic.transform(textT)) * 18.0;

            // Progress bar fill (0.12 -> 0.84)
            final progressT = ((t - 0.12) / 0.72).clamp(0.0, 1.0);
            final progressVal = Curves.easeInOutCubic.transform(progressT);

            return IgnorePointer(
              ignoring: exitT > 0.5,
              child: Opacity(
                opacity: overlayOpacity,
                child: Transform.scale(
                  scale: overlayScale,
                  child: Material(
                    color: AppDesign.obsidian,
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.15),
                          radius: 1.15,
                          colors: [
                            accent.withValues(alpha: 0.24),
                            const Color(0xFF0E162B),
                            AppDesign.obsidian,
                          ],
                          stops: const [0.0, 0.48, 1.0],
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -70,
                            top: -70,
                            child: AppDesign.ambientOrb(color: accent, size: 280),
                          ),
                          Positioned(
                            left: -80,
                            bottom: -80,
                            child: AppDesign.ambientOrb(
                              color: AppDesign.emerald,
                              size: 260,
                            ),
                          ),
                          SafeArea(
                            child: Align(
                              alignment: Alignment.topRight,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white70,
                                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999),
                                      side: BorderSide(
                                        color: Colors.white.withValues(alpha: 0.14),
                                      ),
                                    ),
                                  ),
                                  onPressed: _skipSplash,
                                  icon: const Icon(Icons.fast_forward_rounded, size: 15),
                                  label: Text(
                                    AppL10n.of(context).skip,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Stack(
                                      alignment: Alignment.topCenter,
                                      clipBehavior: Clip.none,
                                      children: [
                                        SizedBox(
                                          width: 224,
                                          height: 184,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              if (ring1T > 0 && ring1T < 1)
                                                _RadarRing(
                                                  progress: ring1T,
                                                  color: AppDesign.emerald,
                                                  maxDiameter: 224,
                                                ),
                                              if (ring2T > 0 && ring2T < 1)
                                                _RadarRing(
                                                  progress: ring2T,
                                                  color: accent,
                                                  maxDiameter: 196,
                                                ),
                                            ],
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(top: 18),
                                          child: Opacity(
                                            opacity: logoOpacity,
                                            child: AnimatedBusHubLogo(
                                              size: 144,
                                              accentColor: accent,
                                              progress: _logoProgress,
                                              showWordmark: true,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Transform.translate(
                                      offset: Offset(0, textOffsetY),
                                      child: Opacity(
                                        opacity: textOpacity,
                                        child: Column(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 11,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(alpha: 0.08),
                                                borderRadius: BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: Colors.white.withValues(alpha: 0.14),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  AppDesign.liveDot(
                                                    color: AppDesign.emerald,
                                                    size: 7,
                                                  ),
                                                  const SizedBox(width: 7),
                                                  Text(
                                                    AppL10n.of(context).liveTransitOs,
                                                    style: const TextStyle(
                                                      color: Color(0xFF94A3B8),
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: 1.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Text(
                                              AppL10n.of(context).splashTagline,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.white.withValues(alpha: 0.72),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 28),
                                            SizedBox(
                                              width: 220,
                                              child: Column(
                                                children: [
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(999),
                                                    child: SizedBox(
                                                      height: 5,
                                                      child: Stack(
                                                        children: [
                                                          Container(
                                                            color: Colors.white.withValues(alpha: 0.10),
                                                          ),
                                                          FractionallySizedBox(
                                                            widthFactor: progressVal.clamp(0.04, 1.0),
                                                            child: Container(
                                                              decoration: BoxDecoration(
                                                                gradient: LinearGradient(
                                                                  colors: [
                                                                    accent,
                                                                    const Color(0xFF38BDF8),
                                                                    AppDesign.emerald,
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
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

class _RadarRing extends StatelessWidget {
  final double progress;
  final Color color;
  final double maxDiameter;

  const _RadarRing({
    required this.progress,
    required this.color,
    required this.maxDiameter,
  });

  @override
  Widget build(BuildContext context) {
    final eased = Curves.easeOutCubic.transform(progress);
    final size = 96.0 + (maxDiameter - 96.0) * eased;
    final opacity = (1.0 - eased) * 0.65;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: opacity),
          width: 2.0,
        ),
      ),
    );
  }
}
