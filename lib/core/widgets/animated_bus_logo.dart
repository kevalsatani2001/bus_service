import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Bespoke animated brand lockup for Yatra Pulse.
///
/// Phase 1 (0.00 -> 0.56): Self-draws the obsidian squircle frame, concentric
/// emerald GPS radar arcs, scrolling highway streaks, and pearl-white/indigo
/// luxury sleeper coach silhouette from wireframe particles.
/// Phase 2 (0.52 -> 0.78): Converges the animated vectors into a luminous pulse
/// lock-in that materializes the official `assets/images/app_logo.png` icon.
/// Phase 3 (0.46 -> 0.96): Animates the integrated "Yatra Pulse" wordmark with
/// an active telemetry ECG pulse wave, letter-tracking settle & metallic shimmer.
class AnimatedBusHubLogo extends StatefulWidget {
  final double size;
  final Color accentColor;
  final Animation<double>? progress;
  final Duration duration;
  final bool showWordmark;

  const AnimatedBusHubLogo({
    super.key,
    this.size = 148,
    this.accentColor = const Color(0xFF4F46E5),
    this.progress,
    this.duration = const Duration(milliseconds: 2400),
    this.showWordmark = false,
  });

  @override
  State<AnimatedBusHubLogo> createState() => _AnimatedBusHubLogoState();
}

class _AnimatedBusHubLogoState extends State<AnimatedBusHubLogo>
    with SingleTickerProviderStateMixin {
  AnimationController? _internalController;

  Animation<double> get _animation =>
      widget.progress ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.progress == null) {
      _internalController = AnimationController(
        vsync: this,
        duration: widget.duration,
      )..forward();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedBusHubLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress != null && _internalController != null) {
      _internalController!.dispose();
      _internalController = null;
    } else if (widget.progress == null && _internalController == null) {
      _internalController = AnimationController(
        vsync: this,
        duration: widget.duration,
      )..forward();
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  double _interval(double t, double start, double end, [Curve curve = Curves.easeOutCubic]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final t = _animation.value.clamp(0.0, 1.0);
        final s = widget.size;
        final accent = widget.accentColor;

        // Materialization curve: vectors construct -> cross-morph smoothly into official app_logo.png
        final logoReveal = _interval(t, 0.54, 0.76, Curves.easeInOutCubic);
        final lockPop = _interval(t, 0.58, 0.80, Curves.easeOutBack);
        final scalePunch = 1.0 + 0.045 * math.sin(lockPop * math.pi);

        // Wordmark telemetry & metallic sweep choreography
        final wordAppear = _interval(t, 0.42, 0.74, Curves.easeOutCubic);
        final ecgDraw = _interval(t, 0.44, 0.84, Curves.easeInOutCubic);
        final shimmerSweep = _interval(t, 0.68, 0.98, Curves.easeInOutCubic);

        final iconStack = Transform.scale(
          scale: scalePunch,
          child: SizedBox(
            width: s,
            height: s,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(s * 0.25),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Vector construction engine (draws outline, radar, road, wheels)
                  Opacity(
                    opacity: (1.0 - logoReveal * 0.92).clamp(0.0, 1.0),
                    child: CustomPaint(
                      painter: _AnimatedBusLogoPainter(
                        progress: t,
                        accent: accent,
                      ),
                    ),
                  ),

                  // Official generated App Logo revealed right out of the assembled vectors
                  if (logoReveal > 0.01)
                    Opacity(
                      opacity: logoReveal,
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: s,
                        height: s,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => CustomPaint(
                          painter: _AnimatedBusLogoPainter(
                            progress: 1.0,
                            accent: accent,
                          ),
                        ),
                      ),
                    ),

                  // Foreground rotating aurora rim + diagonal gloss sheen over the formed logo
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _LogoFinishOverlayPainter(
                        progress: t,
                        accent: accent,
                        lockFlash: math.sin(logoReveal * math.pi).clamp(0.0, 1.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        if (!widget.showWordmark) {
          return iconStack;
        }

        final tracking = (1.0 - wordAppear) * 6.5 - 0.8;
        final slideUp = (1.0 - wordAppear) * 16.0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconStack,
            const SizedBox(height: 22),
            Transform.translate(
              offset: Offset(0, slideUp),
              child: Opacity(
                opacity: wordAppear,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Animated Telemetry ECG Pulse Line bridging left -> right above/below name
                    SizedBox(
                      width: math.max(180, s * 1.45),
                      height: 20,
                      child: CustomPaint(
                        painter: _PulseLinePainter(
                          progress: ecgDraw,
                          accent: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Unified Animated Name Lockup with Liquid Shimmer Sweep
                    ShaderMask(
                      blendMode: BlendMode.srcATop,
                      shaderCallback: (bounds) {
                        final shift = -0.6 + shimmerSweep * 2.2;
                        return LinearGradient(
                          begin: Alignment(shift - 0.45, -0.2),
                          end: Alignment(shift + 0.45, 0.2),
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.72),
                            Colors.transparent,
                          ],
                        ).createShader(bounds);
                      },
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Yatra ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                letterSpacing: tracking,
                                height: 1.05,
                              ),
                            ),
                            TextSpan(
                              text: 'Pulse',
                              style: TextStyle(
                                color: AppDesign.emerald,
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                letterSpacing: tracking,
                                height: 1.05,
                                shadows: [
                                  Shadow(
                                    color: AppDesign.emerald.withValues(alpha: 0.55),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AnimatedBusLogoPainter extends CustomPainter {
  final double progress;
  final Color accent;

  const _AnimatedBusLogoPainter({
    required this.progress,
    required this.accent,
  });

  double _interval(double start, double end, [Curve curve = Curves.easeOutCubic]) {
    if (progress <= start) return 0.0;
    if (progress >= end) return 1.0;
    return curve.transform(((progress - start) / (end - start)).clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);

    final badgeAppear = _interval(0.0, 0.28, Curves.easeOutBack);
    final strokeDraw = _interval(0.08, 0.50, Curves.easeInOutCubic);
    final fillReveal = _interval(0.28, 0.56, Curves.easeOutCubic);
    final radarT = _interval(0.18, 0.72, Curves.easeOutCubic);
    final beamT = _interval(0.36, 0.75, Curves.easeInOut);

    final cruiseBob = math.sin(progress * math.pi * 6) * s * 0.012 * (1.0 - fillReveal * 0.4);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(0.76 + 0.24 * badgeAppear);
    canvas.translate(-center.dx, -center.dy);

    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.25));

    // 1. Deep Obsidian Navy backdrop matching official app_logo.png
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.0, -0.20),
          radius: 0.95,
          colors: [
            Color.lerp(const Color(0xFF131D38), accent, 0.22)!,
            const Color(0xFF0A1020),
            const Color(0xFF060913),
          ],
        ).createShader(rect),
    );

    // 2. Emerald Live GPS Radar Arcs ascending behind roof
    final radarCenter = Offset(s * 0.50, s * 0.44);
    for (var i = 0; i < 2; i++) {
      final localT = ((radarT - i * 0.16) / 0.84).clamp(0.0, 1.0);
      if (localT > 0) {
        final radius = s * (0.24 + i * 0.09) * (0.84 + 0.16 * localT);
        canvas.drawArc(
          Rect.fromCircle(center: radarCenter, radius: radius),
          -math.pi * 0.86,
          math.pi * 0.72 * localT,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = s * (i == 0 ? 0.025 : 0.018)
            ..color = AppDesign.emerald.withValues(alpha: (0.90 - i * 0.24) * localT),
        );

        if (i == 0 && localT > 0.18) {
          final angle = -math.pi * 0.82 + math.pi * 0.68 * localT;
          final dotPos = Offset(
            radarCenter.dx + math.cos(angle) * radius,
            radarCenter.dy + math.sin(angle) * radius,
          );
          canvas.drawCircle(
            dotPos,
            s * 0.032,
            Paint()..color = AppDesign.emerald.withValues(alpha: 0.40),
          );
          canvas.drawCircle(
            dotPos,
            s * 0.018,
            Paint()..color = const Color(0xFF6EE7B7),
          );
        }
      }
    }

    // 3. Scrolling Highway Lane Markings beneath coach
    final roadY = s * 0.78;
    final roadPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.016
      ..color = Colors.white.withValues(alpha: 0.25 * badgeAppear);
    final dashPeriod = s * 0.16;
    final dashShift = (progress * s * 0.65) % dashPeriod;
    for (var x = -dashPeriod; x < s + dashPeriod; x += dashPeriod) {
      final dx = x - dashShift;
      canvas.drawLine(
        Offset(dx, roadY),
        Offset(dx + s * 0.08, roadY),
        roadPaint,
      );
    }

    // Electric indigo underglow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.50, s * 0.75),
        width: s * 0.64 * fillReveal,
        height: s * 0.06,
      ),
      Paint()
        ..color = accent.withValues(alpha: 0.45 * fillReveal)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, s * 0.032),
    );

    // 4. Self-drawing Luxury Sleeper Coach matching app_logo.png silhouette
    canvas.save();
    canvas.translate(0, cruiseBob);

    final busBody = Path()
      ..moveTo(s * 0.21, s * 0.64)
      ..lineTo(s * 0.21, s * 0.44)
      ..quadraticBezierTo(s * 0.21, s * 0.35, s * 0.32, s * 0.34)
      ..lineTo(s * 0.66, s * 0.34)
      ..quadraticBezierTo(s * 0.76, s * 0.34, s * 0.78, s * 0.43)
      ..lineTo(s * 0.80, s * 0.60)
      ..quadraticBezierTo(s * 0.80, s * 0.68, s * 0.72, s * 0.68)
      ..lineTo(s * 0.27, s * 0.68)
      ..quadraticBezierTo(s * 0.21, s * 0.68, s * 0.21, s * 0.64)
      ..close();

    if (fillReveal > 0) {
      canvas.drawPath(
        busBody,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: fillReveal),
              const Color(0xFFE2E8F0).withValues(alpha: fillReveal),
            ],
          ).createShader(Rect.fromLTWH(s * 0.20, s * 0.33, s * 0.62, s * 0.36)),
      );
    }

    if (strokeDraw > 0) {
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.020
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.94 * (1.0 - 0.50 * fillReveal));
      for (final metric in busBody.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * strokeDraw), strokePaint);
      }
    }

    if (fillReveal > 0.04) {
      final windowPath = Path()
        ..moveTo(s * 0.25, s * 0.48)
        ..lineTo(s * 0.25, s * 0.42)
        ..quadraticBezierTo(s * 0.25, s * 0.38, s * 0.32, s * 0.38)
        ..lineTo(s * 0.57, s * 0.38)
        ..lineTo(s * 0.57, s * 0.49)
        ..close();
      final frontGlass = Path()
        ..moveTo(s * 0.60, s * 0.38)
        ..lineTo(s * 0.70, s * 0.38)
        ..quadraticBezierTo(s * 0.74, s * 0.38, s * 0.76, s * 0.44)
        ..lineTo(s * 0.77, s * 0.52)
        ..lineTo(s * 0.60, s * 0.52)
        ..close();

      final glassPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0F172A).withValues(alpha: fillReveal),
            const Color(0xFF1E293B).withValues(alpha: fillReveal),
          ],
        ).createShader(Rect.fromLTWH(s * 0.24, s * 0.38, s * 0.54, s * 0.16));
      canvas.drawPath(windowPath, glassPaint);
      canvas.drawPath(frontGlass, glassPaint);

      // Indigo Express Accent Belt
      canvas.drawLine(
        Offset(s * 0.22, s * 0.54),
        Offset(s * 0.78, s * 0.555),
        Paint()
          ..color = accent.withValues(alpha: fillReveal)
          ..strokeWidth = s * 0.022
          ..strokeCap = StrokeCap.round,
      );

      // Glowing Headlight Lens
      final headlightCenter = Offset(s * 0.745, s * 0.615);
      final flareAlpha = (0.45 + 0.55 * math.sin(beamT * math.pi)) * fillReveal;
      canvas.drawCircle(
        headlightCenter,
        s * 0.044,
        Paint()
          ..color = const Color(0xFF60A5FA).withValues(alpha: 0.48 * flareAlpha)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, s * 0.024),
      );
      canvas.drawCircle(
        headlightCenter,
        s * 0.018,
        Paint()..color = const Color(0xFFDBEAFE).withValues(alpha: fillReveal),
      );

      // Spinning Wheels
      for (final wx in [s * 0.34, s * 0.66]) {
        final wheelCenter = Offset(wx, s * 0.695);
        canvas.drawCircle(
          wheelCenter,
          s * 0.056,
          Paint()..color = const Color(0xFF0B1120).withValues(alpha: fillReveal),
        );
        canvas.drawCircle(
          wheelCenter,
          s * 0.032,
          Paint()..color = Colors.white.withValues(alpha: 0.88 * fillReveal),
        );
        final spokeAngle = progress * math.pi * 8;
        canvas.drawLine(
          wheelCenter,
          Offset(
            wheelCenter.dx + math.cos(spokeAngle) * s * 0.024,
            wheelCenter.dy + math.sin(spokeAngle) * s * 0.024,
          ),
          Paint()
            ..color = accent.withValues(alpha: fillReveal)
            ..strokeWidth = s * 0.012
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    canvas.restore(); // coach bob
    canvas.restore(); // badge scale
  }

  @override
  bool shouldRepaint(covariant _AnimatedBusLogoPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}

class _LogoFinishOverlayPainter extends CustomPainter {
  final double progress;
  final Color accent;
  final double lockFlash;

  const _LogoFinishOverlayPainter({
    required this.progress,
    required this.accent,
    required this.lockFlash,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.25));

    // Rotating Conic Aurora Border Ring around both wireframe & formed app_logo.png
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.024
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        transform: GradientRotation(progress * math.pi * 2.8),
        colors: [
          Colors.white.withValues(alpha: 0.08),
          accent.withValues(alpha: 0.90),
          AppDesign.emerald.withValues(alpha: 0.95),
          Colors.white.withValues(alpha: 0.55),
          Colors.white.withValues(alpha: 0.08),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(s * 0.012), ringPaint);

    // Radiant convergence flash when vector coach transforms into app_logo.png
    if (lockFlash > 0.01) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.26 * lockFlash)
          ..blendMode = BlendMode.plus,
      );
    }

    // Final diagonal specular gloss sweep (0.64 -> 0.96)
    final sheenT = ((progress - 0.64) / 0.32).clamp(0.0, 1.0);
    if (sheenT > 0 && sheenT < 1) {
      final sheenX = -s * 0.4 + s * 1.8 * sheenT;
      final sheenPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.26),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(sheenX, 0, s * 0.35, s));
      canvas.save();
      canvas.translate(sheenX, 0);
      canvas.transform(Matrix4.skewX(-0.35).storage);
      canvas.drawRect(Rect.fromLTWH(0, -s * 0.1, s * 0.26, s * 1.2), sheenPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LogoFinishOverlayPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.lockFlash != lockFlash;
}

class _PulseLinePainter extends CustomPainter {
  final double progress;
  final Color accent;

  const _PulseLinePainter({
    required this.progress,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final w = size.width;
    final h = size.height;
    final midY = h * 0.56;

    // Telemetry Pulse ECG waveform that shoots straight through toward "Pulse"
    final pulsePath = Path()
      ..moveTo(0, midY)
      ..lineTo(w * 0.34, midY)
      ..lineTo(w * 0.41, h * 0.78)
      ..lineTo(w * 0.49, h * 0.14)
      ..lineTo(w * 0.57, h * 0.88)
      ..lineTo(w * 0.64, midY)
      ..lineTo(w, midY);

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 4.5
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4)
      ..shader = LinearGradient(
        colors: [
          accent.withValues(alpha: 0.2),
          AppDesign.emerald.withValues(alpha: 0.65),
          AppDesign.emerald.withValues(alpha: 0.2),
        ],
      ).createShader(Offset.zero & size);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.0
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.18),
          accent,
          AppDesign.emerald,
          const Color(0xFF6EE7B7),
          Colors.white.withValues(alpha: 0.18),
        ],
      ).createShader(Offset.zero & size);

    for (final metric in pulsePath.computeMetrics()) {
      final partial = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(partial, glowPaint);
      canvas.drawPath(partial, linePaint);

      final tangent = metric.getTangentForOffset(metric.length * progress);
      if (tangent != null && progress < 0.99) {
        canvas.drawCircle(
          tangent.position,
          3.4,
          Paint()..color = const Color(0xFF6EE7B7),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PulseLinePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}
