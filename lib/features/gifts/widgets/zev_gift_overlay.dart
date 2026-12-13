import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/zev_gift_model.dart';

/// Full-screen animated particle explosion overlay for virtual gifts.
/// Renders falling petals, floating hearts, sparkling diamonds, and a luxury VIP toast.
class ZevGiftExplosionOverlay extends StatefulWidget {
  final ZevGiftModel gift;
  final String? loveNote;
  final String senderName;
  final VoidCallback onDismissed;

  const ZevGiftExplosionOverlay({
    super.key,
    required this.gift,
    this.loveNote,
    required this.senderName,
    required this.onDismissed,
  });

  @override
  State<ZevGiftExplosionOverlay> createState() =>
      _ZevGiftExplosionOverlayState();
}

class _ZevGiftExplosionOverlayState extends State<ZevGiftExplosionOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_Particle> _particles = [];
  final math.Random _random = math.Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );

    _initParticles();

    _controller.forward().then((_) {
      if (mounted) {
        widget.onDismissed();
      }
    });
  }

  void _initParticles() {
    final emojiList = _getEmojisForAnimation(widget.gift.animationType);
    final count = widget.gift.coinPrice >= 500 ? 36 : 24;

    for (int i = 0; i < count; i++) {
      _particles.add(
        _Particle(
          x: _random.nextDouble(),
          startY: widget.gift.animationType == 'hearts' ||
                  widget.gift.animationType == 'kiss'
              ? 1.1 + _random.nextDouble() * 0.3
              : -0.2 - _random.nextDouble() * 0.3,
          targetY: widget.gift.animationType == 'hearts' ||
                  widget.gift.animationType == 'kiss'
              ? -0.2 - _random.nextDouble() * 0.3
              : 1.2 + _random.nextDouble() * 0.3,
          emoji: emojiList[_random.nextInt(emojiList.length)],
          size: 22.0 + _random.nextDouble() * 26.0,
          speed: 0.65 + _random.nextDouble() * 0.7,
          rotationSpeed: (_random.nextDouble() - 0.5) * 6,
          swayAmount: 20.0 + _random.nextDouble() * 40.0,
          delay: _random.nextDouble() * 0.35,
        ),
      );
    }
  }

  List<String> _getEmojisForAnimation(String animType) {
    switch (animType) {
      case 'roses':
        return ['🌹', '🥀', '🌸', '✨', '💐'];
      case 'hearts':
        return ['❤️', '💖', '💕', '💓', '✨', '🥰'];
      case 'kiss':
        return ['💋', '😘', '💖', '✨', '💄'];
      case 'diamonds':
        return ['💎', '✨', '💍', '⭐', '🌟'];
      case 'crown':
        return ['👑', '✨', '⭐', '💎', '⚜️'];
      case 'supercar':
        return ['🏎️', '⚡', '🔥', '✨', '💨'];
      case 'fireworks':
        return ['🎆', '🎇', '✨', '🎉', '🌟', '💥'];
      default:
        return ['✨', '💖', widget.gift.iconEmoji, '🌟'];
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return IgnorePointer(
      ignoring: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;
          final bannerOpacity = (progress < 0.15)
              ? (progress / 0.15)
              : (progress > 0.85 ? ((1.0 - progress) / 0.15) : 1.0);

          return Stack(
            children: [
              // 1. Moving Particles
              ..._particles.map((p) {
                final particleProgress =
                    ((progress - p.delay) / (1.0 - p.delay)).clamp(0.0, 1.0);
                if (particleProgress <= 0.0 || particleProgress >= 1.0) {
                  return const SizedBox.shrink();
                }

                final curY = p.startY + (p.targetY - p.startY) * particleProgress;
                final curX = (p.x * screenSize.width) +
                    math.sin(particleProgress * math.pi * 3) * p.swayAmount;
                final angle = particleProgress * p.rotationSpeed;
                final fade = (particleProgress < 0.1)
                    ? particleProgress / 0.1
                    : (particleProgress > 0.85
                        ? (1.0 - particleProgress) / 0.15
                        : 1.0);

                return Positioned(
                  left: curX.clamp(0.0, screenSize.width - p.size),
                  top: (curY * screenSize.height).clamp(-50.0, screenSize.height + 50.0),
                  child: Opacity(
                    opacity: fade.clamp(0.0, 1.0),
                    child: Transform.rotate(
                      angle: angle,
                      child: Text(
                        p.emoji,
                        style: TextStyle(fontSize: p.size),
                      ),
                    ),
                  ),
                );
              }),

              // 2. VIP Center Announcement Banner
              Positioned(
                top: screenSize.height * 0.20,
                left: 24,
                right: 24,
                child: Opacity(
                  opacity: bannerOpacity.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.95 + 0.05 * math.sin(progress * math.pi),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: widget.gift.gradientColors
                                  .map((c) => c.withValues(alpha: 0.88))
                                  .toList(),
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 1.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: widget.gift.gradientColors.first
                                    .withValues(alpha: 0.45),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    widget.gift.iconEmoji,
                                    style: const TextStyle(fontSize: 32),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (widget.senderName.trim() == 'شما' || widget.senderName.trim().isEmpty || widget.senderName.trim().toLowerCase() == 'you')
                                              ? 'You sent a gift!'
                                              : '${widget.senderName} sent a gift!',
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                          ),
                                        ),
                                        Text(
                                          '${widget.gift.name} (${widget.gift.coinPrice} Coins)',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white
                                                .withValues(alpha: 0.92),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (widget.loveNote != null &&
                                  widget.loveNote!.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '"${widget.loveNote}"',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Particle {
  final double x;
  final double startY;
  final double targetY;
  final String emoji;
  final double size;
  final double speed;
  final double rotationSpeed;
  final double swayAmount;
  final double delay;

  _Particle({
    required this.x,
    required this.startY,
    required this.targetY,
    required this.emoji,
    required this.size,
    required this.speed,
    required this.rotationSpeed,
    required this.swayAmount,
    required this.delay,
  });
}
