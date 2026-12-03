import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Single ash / dust particle simulating physical disintegration.
class ZevDustParticle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  double opacity;
  double decay;
  Color color;
  double angle;
  double spin;

  ZevDustParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.opacity,
    required this.decay,
    required this.color,
    required this.angle,
    required this.spin,
  });
}

/// Canvas painter rendering glowing ash dust particles (Thanos snap / dissolve).
class ZevParticlePainter extends CustomPainter {
  final List<ZevDustParticle> particles;
  final double progress;

  ZevParticlePainter({
    required this.particles,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty) return;

    final paint = Paint()..isAntiAlias = true;

    for (final p in particles) {
      final currentOpacity = (p.opacity * (1.0 - (progress * p.decay)))
          .clamp(0.0, 1.0);
      if (currentOpacity <= 0.01) continue;

      // Calculate position with turbulent wind drift
      final driftX = p.x + (p.vx * progress * 80.0) + (math.sin(progress * 6.0 + p.angle) * 8.0);
      final driftY = p.y + (p.vy * progress * 100.0) - (progress * progress * 25.0);
      final currentSize = (p.size * (1.0 - progress * 0.4)).clamp(0.8, 6.0);

      paint.color = p.color.withValues(alpha: currentOpacity);

      // Core particle
      canvas.drawCircle(Offset(driftX, driftY), currentSize, paint);

      // Shimmer glow around larger particles
      if (p.size > 2.5 && currentOpacity > 0.3) {
        paint.color = p.color.withValues(alpha: currentOpacity * 0.35);
        canvas.drawCircle(Offset(driftX, driftY), currentSize * 2.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant ZevParticlePainter oldDelegate) => true;
}

/// Disintegration wrapper that dissolves any widget into fine ash/dust particles.
/// Mimics the Thanos snap disintegration effect requested by the user.
class ZevDissolveWrapper extends StatefulWidget {
  final Widget child;
  final bool isDissolving;
  final VoidCallback? onDissolved;
  final Duration duration;

  const ZevDissolveWrapper({
    super.key,
    required this.child,
    required this.isDissolving,
    this.onDissolved,
    this.duration = const Duration(milliseconds: 950),
  });

  @override
  State<ZevDissolveWrapper> createState() => _ZevDissolveWrapperState();
}

class _ZevDissolveWrapperState extends State<ZevDissolveWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  final List<ZevDustParticle> _particles = [];
  final math.Random _rnd = math.Random();
  bool _spawned = false;
  Size _childSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _ctrl.addListener(() => setState(() {}));
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDissolved?.call();
      }
    });

    if (widget.isDissolving) {
      _startDissolve();
    }
  }

  @override
  void didUpdateWidget(covariant ZevDissolveWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isDissolving) {
      if (_ctrl.isAnimating || _ctrl.isCompleted) {
        _ctrl.reset();
        _spawned = false;
        _particles.clear();
      }
    } else if (widget.isDissolving && !oldWidget.isDissolving && !_ctrl.isAnimating && !_ctrl.isCompleted) {
      _startDissolve();
    }
  }

  void _startDissolve() {
    HapticFeedback.lightImpact();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _spawnParticles();
      _ctrl.forward(from: 0.0);
    });
  }

  void _spawnParticles() {
    if (_spawned) return;
    _spawned = true;

    final w = _childSize.width > 20 ? _childSize.width : 220.0;
    final h = _childSize.height > 20 ? _childSize.height : 60.0;

    // Generate ~110-150 ash particles across the widget's bounds
    final count = 120;
    _particles.clear();

    final palette = [
      Colors.white,
      const Color(0xFFF1F5F9),
      const Color(0xFFE2E8F0),
      const Color(0xFFCBD5E1),
      const Color(0xFF38BDF8), // Subtle cyan glow
      const Color(0xFFFFD1DC), // Soft pink shimmer
    ];

    for (int i = 0; i < count; i++) {
      // Disintegrate from bottom-right towards top-left like ash in the wind
      final rx = _rnd.nextDouble() * w;
      final ry = _rnd.nextDouble() * h;
      final angle = _rnd.nextDouble() * 2 * math.pi;
      final speed = 0.6 + _rnd.nextDouble() * 1.8;

      // Upward and wind drift
      final vx = (_rnd.nextDouble() - 0.3) * speed * 1.5;
      final vy = -(0.5 + _rnd.nextDouble() * 1.8) * speed;

      _particles.add(
        ZevDustParticle(
          x: rx,
          y: ry,
          vx: vx,
          vy: vy,
          size: 1.2 + _rnd.nextDouble() * 3.2,
          opacity: 0.7 + _rnd.nextDouble() * 0.3,
          decay: 0.8 + _rnd.nextDouble() * 0.4,
          color: palette[_rnd.nextInt(palette.length)],
          angle: angle,
          spin: (_rnd.nextDouble() - 0.5) * 0.2,
        ),
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isDissolving && _ctrl.isCompleted) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // The content that fades out during the first 35% of the dissolve
            NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) => true,
              child: Opacity(
                opacity: widget.isDissolving
                    ? ((1.0 - (_ctrl.value * 2.8)).clamp(0.0, 1.0))
                    : 1.0,
                child: MeasureSize(
                  onChange: (size) => _childSize = size,
                  child: widget.child,
                ),
              ),
            ),

            // Particle cloud
            if (widget.isDissolving && _particles.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: ZevParticlePainter(
                      particles: _particles,
                      progress: _ctrl.value,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Helper widget to measure child dimensions.
class MeasureSize extends StatefulWidget {
  final Widget child;
  final ValueChanged<Size> onChange;

  const MeasureSize({
    super.key,
    required this.child,
    required this.onChange,
  });

  @override
  State<MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<MeasureSize> {
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final renderBox = context.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        widget.onChange(renderBox.size);
      }
    });
    return widget.child;
  }
}
