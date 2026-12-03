import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Type of reaction celebration.
enum ExplosionType {
  fire,
  hearts,
  rocket,
  confetti,
  laugh,
  stars,
  generic,
}

class _ExplosionParticle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  double opacity;
  double rotation;
  double rotationSpeed;
  Color color;
  String? emojiChar;
  double phase;

  _ExplosionParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.opacity,
    required this.rotation,
    required this.rotationSpeed,
    required this.color,
    this.emojiChar,
    required this.phase,
  });
}

/// Canvas painter rendering explosion physics for reactions (Telegram Premium style).
class _ExplosionPainter extends CustomPainter {
  final List<_ExplosionParticle> particles;
  final double progress;
  final ExplosionType type;

  _ExplosionPainter({
    required this.particles,
    required this.progress,
    required this.type,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (particles.isEmpty) return;

    final paint = Paint()..isAntiAlias = true;

    for (final p in particles) {
      final currentOpacity = (p.opacity * (1.0 - math.pow(progress, 1.4)))
          .clamp(0.0, 1.0);
      if (currentOpacity <= 0.01) continue;

      double curX = p.x;
      double curY = p.y;

      switch (type) {
        case ExplosionType.hearts:
          // Floating upwards with swaying wave
          curX = p.x + (p.vx * progress * size.width * 0.4) + (math.sin(progress * 8.0 + p.phase) * 20.0);
          curY = p.y + (p.vy * progress * size.height * 0.85);
          break;
        case ExplosionType.fire:
          // Sparks shooting up and outward
          curX = p.x + (p.vx * progress * 140.0) + (math.sin(progress * 10.0 + p.phase) * 12.0);
          curY = p.y + (p.vy * progress * 220.0) - (progress * progress * 60.0);
          break;
        case ExplosionType.confetti:
          // Gravity falling down
          curX = p.x + (p.vx * progress * 90.0) + (math.sin(progress * 5.0 + p.phase) * 15.0);
          curY = p.y + (p.vy * progress * size.height * 0.9) + (progress * progress * 180.0);
          break;
        case ExplosionType.rocket:
        case ExplosionType.stars:
        case ExplosionType.laugh:
        case ExplosionType.generic:
          // Radial explosive burst with gentle deceleration
          final factor = math.sin(progress * math.pi * 0.5);
          curX = p.x + (p.vx * factor * 160.0);
          curY = p.y + (p.vy * factor * 160.0) + (progress * progress * 40.0);
          break;
      }

      final curSize = (p.size * (1.0 - (progress * 0.3))).clamp(2.0, 28.0);

      if (p.emojiChar != null) {
        // Draw miniature floating emoji
        final textPainter = TextPainter(
          text: TextSpan(
            text: p.emojiChar,
            style: TextStyle(
              fontSize: curSize,
              color: Colors.white.withValues(alpha: currentOpacity),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        textPainter.paint(
          canvas,
          Offset(curX - textPainter.width / 2, curY - textPainter.height / 2),
        );
      } else {
        paint.color = p.color.withValues(alpha: currentOpacity);

        if (type == ExplosionType.confetti) {
          // Draw rotated rectangular confetti flake
          canvas.save();
          canvas.translate(curX, curY);
          canvas.rotate(p.rotation + (p.rotationSpeed * progress * 10.0));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: curSize * 1.5, height: curSize * 0.8),
              const Radius.circular(2),
            ),
            paint,
          );
          canvas.restore();
        } else {
          // Circular particle or star
          canvas.drawCircle(Offset(curX, curY), curSize, paint);
          if (curSize > 3.0 && currentOpacity > 0.4) {
            paint.color = p.color.withValues(alpha: currentOpacity * 0.35);
            canvas.drawCircle(Offset(curX, curY), curSize * 2.0, paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ExplosionPainter oldDelegate) => true;
}

/// Full-screen reaction explosion overlay.
/// When triggered, fills the chat with sparkling, explosive particle fireworks.
class ZevReactionExplosionOverlay extends StatefulWidget {
  final Widget child;

  const ZevReactionExplosionOverlay({
    super.key,
    required this.child,
  });

  static ZevReactionExplosionOverlayState? of(BuildContext context) {
    return context.findAncestorStateOfType<ZevReactionExplosionOverlayState>();
  }

  static void trigger(BuildContext context, String emoji, {Offset? origin}) {
    context.findAncestorStateOfType<ZevReactionExplosionOverlayState>()?.triggerExplosion(emoji, origin: origin);
  }

  @override
  State<ZevReactionExplosionOverlay> createState() =>
      ZevReactionExplosionOverlayState();
}

class ZevReactionExplosionOverlayState extends State<ZevReactionExplosionOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  final List<_ExplosionParticle> _particles = [];
  final math.Random _rnd = math.Random();
  ExplosionType _currentType = ExplosionType.generic;
  String _activeEmoji = '';
  Offset _origin = Offset.zero;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _animCtrl.addListener(() => setState(() {}));
    _animCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() {
          _isPlaying = false;
          _particles.clear();
        });
      }
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  /// Triggers a screen celebration based on the selected emoji.
  void triggerExplosion(String emoji, {Offset? origin}) {
    HapticFeedback.mediumImpact();

    final size = MediaQuery.of(context).size;
    final center = origin ?? Offset(size.width * 0.5, size.height * 0.65);

    ExplosionType type;
    if (emoji == '🔥') {
      type = ExplosionType.fire;
    } else if (emoji == '❤️' || emoji == '💖' || emoji == '😍') {
      type = ExplosionType.hearts;
    } else if (emoji == '🚀') {
      type = ExplosionType.rocket;
    } else if (emoji == '🎉' || emoji == '🥳') {
      type = ExplosionType.confetti;
    } else if (emoji == '😂' || emoji == '🤣') {
      type = ExplosionType.laugh;
    } else if (emoji == '👏' || emoji == '👍' || emoji == '⭐') {
      type = ExplosionType.stars;
    } else {
      type = ExplosionType.generic;
    }

    _spawnParticles(type, emoji, center, size);

    setState(() {
      _currentType = type;
      _activeEmoji = emoji;
      _origin = center;
      _isPlaying = true;
    });

    _animCtrl.forward(from: 0.0);
  }

  void _spawnParticles(
    ExplosionType type,
    String emoji,
    Offset origin,
    Size screenSize,
  ) {
    _particles.clear();
    final count = type == ExplosionType.confetti ? 80 : 55;

    for (int i = 0; i < count; i++) {
      Color color;
      String? particleEmoji;
      double startX = origin.dx;
      double startY = origin.dy;
      double vx;
      double vy;
      double pSize;

      final angle = _rnd.nextDouble() * 2 * math.pi;
      final speed = 0.5 + _rnd.nextDouble() * 2.2;

      switch (type) {
        case ExplosionType.hearts:
          startX = origin.dx + (_rnd.nextDouble() - 0.5) * 120.0;
          startY = origin.dy + (_rnd.nextDouble() - 0.5) * 40.0;
          vx = (_rnd.nextDouble() - 0.5) * 1.8;
          vy = -(0.8 + _rnd.nextDouble() * 1.4);
          pSize = 10.0 + _rnd.nextDouble() * 16.0;
          color = [
            const Color(0xFFFF2A6D),
            const Color(0xFFFF5E7E),
            const Color(0xFFFF1E56),
            const Color(0xFF00D4FF),
            Colors.white,
          ][_rnd.nextInt(5)];
          if (i % 2 == 0) particleEmoji = '❤️';
          break;

        case ExplosionType.fire:
          startX = origin.dx + (_rnd.nextDouble() - 0.5) * 60.0;
          startY = origin.dy + (_rnd.nextDouble() - 0.5) * 30.0;
          vx = (_rnd.nextDouble() - 0.5) * 2.5;
          vy = -(1.0 + _rnd.nextDouble() * 2.6);
          pSize = 3.0 + _rnd.nextDouble() * 8.0;
          color = [
            const Color(0xFFFF4500),
            const Color(0xFFFF8C00),
            const Color(0xFFFFD700),
            const Color(0xFFFF0055),
            Colors.white,
          ][_rnd.nextInt(5)];
          if (i % 5 == 0) particleEmoji = '🔥';
          break;

        case ExplosionType.confetti:
          startX = _rnd.nextDouble() * screenSize.width;
          startY = origin.dy - 120.0 - (_rnd.nextDouble() * 80.0);
          vx = (_rnd.nextDouble() - 0.5) * 2.2;
          vy = 0.8 + _rnd.nextDouble() * 2.0;
          pSize = 6.0 + _rnd.nextDouble() * 8.0;
          color = [
            const Color(0xFF00D4FF),
            const Color(0xFFFF007F),
            const Color(0xFF00E676),
            const Color(0xFFFFD600),
            const Color(0xFF7C4DFF),
          ][_rnd.nextInt(5)];
          break;

        case ExplosionType.rocket:
          startX = origin.dx;
          startY = origin.dy;
          vx = math.cos(angle) * speed * 2.5;
          vy = math.sin(angle) * speed * 2.5;
          pSize = 3.0 + _rnd.nextDouble() * 9.0;
          color = [
            const Color(0xFF00E5FF),
            const Color(0xFF651FFF),
            const Color(0xFFFFD600),
            Colors.white,
          ][_rnd.nextInt(4)];
          if (i % 6 == 0) particleEmoji = '✨';
          break;

        case ExplosionType.laugh:
          startX = origin.dx + (_rnd.nextDouble() - 0.5) * 80.0;
          startY = origin.dy + (_rnd.nextDouble() - 0.5) * 40.0;
          vx = math.cos(angle) * speed * 1.8;
          vy = math.sin(angle) * speed * 1.8;
          pSize = 10.0 + _rnd.nextDouble() * 16.0;
          color = const Color(0xFFFFD600);
          if (i % 2 == 0) particleEmoji = '😂';
          break;

        case ExplosionType.stars:
        case ExplosionType.generic:
          startX = origin.dx;
          startY = origin.dy;
          vx = math.cos(angle) * speed * 2.0;
          vy = math.sin(angle) * speed * 2.0;
          pSize = 3.0 + _rnd.nextDouble() * 7.0;
          color = [
            const Color(0xFFFFD700),
            const Color(0xFF00D4FF),
            Colors.white,
            const Color(0xFFFF80AB),
          ][_rnd.nextInt(4)];
          if (i % 4 == 0) particleEmoji = '⭐';
          break;
      }

      _particles.add(
        _ExplosionParticle(
          x: startX,
          y: startY,
          vx: vx,
          vy: vy,
          size: pSize,
          opacity: 0.85 + _rnd.nextDouble() * 0.15,
          rotation: _rnd.nextDouble() * 2 * math.pi,
          rotationSpeed: (_rnd.nextDouble() - 0.5) * 0.3,
          color: color,
          emojiChar: particleEmoji,
          phase: _rnd.nextDouble() * 2 * math.pi,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,

        // Particle fireworks layer (Non-blocking)
        if (_isPlaying)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ExplosionPainter(
                  particles: _particles,
                  progress: _animCtrl.value,
                  type: _currentType,
                ),
              ),
            ),
          ),

        // Pop-up main hero reaction emoji with bounce
        if (_isPlaying && _activeEmoji.isNotEmpty)
          Positioned(
            left: _origin.dx - 36,
            top: _origin.dy - 36 - (_animCtrl.value * 70.0),
            child: IgnorePointer(
              child: Opacity(
                opacity: (1.0 - math.pow(_animCtrl.value, 1.8)).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: (math.sin(_animCtrl.value * math.pi * 0.8) * 1.5 + 0.3)
                      .clamp(0.2, 1.8),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.25),
                          blurRadius: 24,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: Text(
                      _activeEmoji,
                      style: const TextStyle(fontSize: 42),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
