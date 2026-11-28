import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Spectacular Particle-Physics Firecracker & Coin Explosion Overlay
/// Triggers celebratory bursts of spinning gold coins, sparkle stars, and celebratory banners
class CoinFirecrackerOverlay {
  static void show(
    BuildContext context, {
    required int coins,
    required String recipientUsername,
  }) {
    HapticFeedback.heavyImpact();
    // Subsequent haptic ripple for real firecracker feel
    Future.delayed(const Duration(milliseconds: 150), () => HapticFeedback.mediumImpact());
    Future.delayed(const Duration(milliseconds: 300), () => HapticFeedback.lightImpact());

    final overlayState = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (ctx) => _CoinFirecrackerWidget(
        coins: coins,
        recipientUsername: recipientUsername,
        onDismiss: () {
          entry.remove();
        },
      ),
    );

    overlayState.insert(entry);
  }
}

class _CoinFirecrackerWidget extends StatefulWidget {
  final int coins;
  final String recipientUsername;
  final VoidCallback onDismiss;

  const _CoinFirecrackerWidget({
    required this.coins,
    required this.recipientUsername,
    required this.onDismiss,
  });

  @override
  State<_CoinFirecrackerWidget> createState() => _CoinFirecrackerWidgetState();
}

class _CoinFirecrackerWidgetState extends State<_CoinFirecrackerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  final List<_Particle> _particles = [];
  final Random _rng = Random();

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _initParticles();

    _ctrl.forward().then((_) {
      if (mounted) widget.onDismiss();
    });
  }

  void _initParticles() {
    // 55 particles: 30 golden coins + 25 firecracker sparklers
    for (int i = 0; i < 55; i++) {
      final isCoin = i < 30;
      final angle = _rng.nextDouble() * 2 * pi;
      // High initial burst velocity outward
      final speed = _rng.nextDouble() * 520 + 280;
      final vx = cos(angle) * speed;
      final vy = sin(angle) * speed - (_rng.nextDouble() * 220 + 100); // upward bias like firecracker
      final size = isCoin ? (_rng.nextDouble() * 14 + 18) : (_rng.nextDouble() * 8 + 6);
      final rotSpeed = (_rng.nextDouble() - 0.5) * 12;
      final color = isCoin
          ? const Color(0xFFFFD700)
          : (_rng.nextBool()
              ? const Color(0xFF00D4FF)
              : (_rng.nextBool() ? const Color(0xFFFF4081) : const Color(0xFFFFA000)));

      _particles.add(
        _Particle(
          vx: vx,
          vy: vy,
          size: size,
          isCoin: isCoin,
          rotSpeed: rotSpeed,
          color: color,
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
    final media = MediaQuery.of(context);
    final cx = media.size.width / 2;
    final cy = media.size.height / 2;

    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            final t = _ctrl.value;

            // Banner Pop & Fade
            final bannerScale = t < 0.2
                ? (t / 0.2) * 1.15
                : (t < 0.35 ? 1.15 - (t - 0.2) / 0.15 * 0.15 : 1.0);
            final bannerAlpha = (t > 0.75 ? (1.0 - (t - 0.75) / 0.25) : 1.0).clamp(0.0, 1.0);

            return Stack(
              children: [
                // Custom Painted Firecracker & Coin Particles
                Positioned.fill(
                  child: CustomPaint(
                    painter: _FirecrackerPainter(
                      particles: _particles,
                      progress: t,
                      centerX: cx,
                      centerY: cy,
                    ),
                  ),
                ),

                // Central Celebratory Banner
                Center(
                  child: Opacity(
                    opacity: bannerAlpha,
                    child: Transform.scale(
                      scale: bannerScale,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        margin: const EdgeInsets.symmetric(horizontal: 32),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF0F172A),
                              Color(0xFF0284C7),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.8),
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                              blurRadius: 30,
                              spreadRadius: 2,
                            ),
                            BoxShadow(
                              color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text("💥", style: TextStyle(fontSize: 24)),
                                const SizedBox(width: 8),
                                Text(
                                  "+${widget.coins} COINS TIPPED!",
                                  style: const TextStyle(
                                    color: Color(0xFFFFD700),
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 10,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text("🎉", style: TextStyle(fontSize: 24)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "Supported @${widget.recipientUsername}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Particle {
  final double vx;
  final double vy;
  final double size;
  final bool isCoin;
  final double rotSpeed;
  final Color color;

  _Particle({
    required this.vx,
    required this.vy,
    required this.size,
    required this.isCoin,
    required this.rotSpeed,
    required this.color,
  });
}

class _FirecrackerPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  final double centerX;
  final double centerY;

  static const double kGravity = 980.0; // gravity accelerates coins downward

  _FirecrackerPainter({
    required this.particles,
    required this.progress,
    required this.centerX,
    required this.centerY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * 1.8; // animation time in seconds
    final alpha = (progress > 0.65 ? (1.0 - (progress - 0.65) / 0.35) : 1.0).clamp(0.0, 1.0);

    for (final p in particles) {
      // Physics positions
      final x = centerX + p.vx * t;
      final y = centerY + p.vy * t + 0.5 * kGravity * t * t;
      final rot = p.rotSpeed * t;

      final paint = Paint()
        ..color = p.color.withValues(alpha: alpha)
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot);

      if (p.isCoin) {
        // Draw 3D Coin with gold border and embossed center
        final radius = p.size / 2;
        // Outer coin
        canvas.drawCircle(Offset.zero, radius, paint);
        // Shiny rim
        final rimPaint = Paint()
          ..color = Colors.white.withValues(alpha: alpha * 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0;
        canvas.drawCircle(Offset.zero, radius - 1.5, rimPaint);
        // Embossed center star
        final centerPaint = Paint()
          ..color = const Color(0xFFB45309).withValues(alpha: alpha * 0.7)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset.zero, radius * 0.42, centerPaint);
      } else {
        // Firecracker sparkling diamond/spark
        final s = p.size;
        final path = Path()
          ..moveTo(0, -s)
          ..lineTo(s * 0.4, -s * 0.2)
          ..lineTo(s, 0)
          ..lineTo(s * 0.4, s * 0.2)
          ..lineTo(0, s)
          ..lineTo(-s * 0.4, s * 0.2)
          ..lineTo(-s, 0)
          ..lineTo(-s * 0.4, -s * 0.2)
          ..close();
        canvas.drawPath(path, paint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _FirecrackerPainter oldDelegate) => true;
}
