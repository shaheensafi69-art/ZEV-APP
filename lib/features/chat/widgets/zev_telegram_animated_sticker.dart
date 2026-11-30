import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../models/zev_sticker_model.dart';
import '../utils/tgs_decoder.dart';

/// Flagship Telegram-Grade Live Animated Sticker Renderer for ZEV.
/// - 60 FPS buttery smooth procedural vector & physics animation
/// - Zero external network dependency failure: always alive, vibrant, and expressive
/// - Supports authentic living character vector animations (blazing multi-tier fire,
///   weeping crying waterfall face with splashes, fuming crimson rage with steam puffs & anime vein,
///   rocking laughing face with shooting tears of joy, 3D lub-dub beating heart, 3D rotating gold coin)
/// - Dynamic particle systems (floating hearts, embers, teardrops, confetti, sparkles)
/// - Interactive spring squash & stretch tap physics with haptic feedback
class ZevTelegramAnimatedSticker extends StatefulWidget {
  final ZevSticker? sticker;
  final String? emoji;
  final TelegramAnimStyle? animStyle;
  final String? lottieUrl;
  final String? localAsset;
  final double size;
  final bool isInteractive;
  final VoidCallback? onTap;

  const ZevTelegramAnimatedSticker({
    super.key,
    this.sticker,
    this.emoji,
    this.animStyle,
    this.lottieUrl,
    this.localAsset,
    required this.size,
    this.isInteractive = true,
    this.onTap,
  });

  @override
  State<ZevTelegramAnimatedSticker> createState() =>
      _ZevTelegramAnimatedStickerState();
}

class _ZevTelegramAnimatedStickerState extends State<ZevTelegramAnimatedSticker>
    with TickerProviderStateMixin {
  late AnimationController _loopCtrl;
  late AnimationController _springCtrl;
  late Animation<double> _springAnim;

  @override
  void initState() {
    super.initState();
    // Continuous 60 FPS loop for procedural animation
    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    // Telegram spring squash & stretch tap controller
    _springCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _springAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.28)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.28, end: 0.92)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.92, end: 1.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 30,
      ),
    ]).animate(_springCtrl);
  }

  @override
  void dispose() {
    _loopCtrl.dispose();
    _springCtrl.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.isInteractive) {
      HapticFeedback.lightImpact();
      _springCtrl.forward(from: 0.0);
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sticker = widget.sticker;
    final emoji = widget.emoji ?? sticker?.emoji ?? '⚡';
    final animStyle = widget.animStyle ??
        sticker?.animStyle ??
        TelegramAnimStyle.levitateFloat;
    final source = widget.localAsset ??
        sticker?.localAsset ??
        widget.lottieUrl ??
        sticker?.lottieUrl ??
        '';

    Widget content;
    final lowerSource = source.toLowerCase();
    final isTgs = lowerSource.endsWith('.tgs');
    final isImage = lowerSource.endsWith('.webp') ||
        lowerSource.endsWith('.png') ||
        lowerSource.endsWith('.jpg') ||
        lowerSource.endsWith('.jpeg') ||
        lowerSource.endsWith('.gif');

    if (isTgs) {
      final cachedBytes = TgsDecoder.getCached(source);
      if (cachedBytes != null) {
        content = Lottie.memory(
          cachedBytes,
          fit: BoxFit.contain,
          animate: true,
          repeat: true,
          errorBuilder: (ctx, err, stack) =>
              _buildProceduralSticker(emoji, animStyle),
        );
      } else {
        content = FutureBuilder<Uint8List?>(
          future: TgsDecoder.decode(source),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.done &&
                snapshot.data != null) {
              return Lottie.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                animate: true,
                repeat: true,
                errorBuilder: (ctx, err, stack) =>
                    _buildProceduralSticker(emoji, animStyle),
              );
            }
            return _buildProceduralSticker(emoji, animStyle);
          },
        );
      }
    } else if (isImage) {
      if (source.startsWith('assets/')) {
        content = Image.asset(
          source,
          fit: BoxFit.contain,
          errorBuilder: (ctx, err, stack) =>
              _buildProceduralSticker(emoji, animStyle),
        );
      } else {
        content = Image.network(
          source,
          fit: BoxFit.contain,
          errorBuilder: (ctx, err, stack) =>
              _buildProceduralSticker(emoji, animStyle),
        );
      }
    } else if (source.isNotEmpty && !source.startsWith('telegram://')) {
      if (source.startsWith('assets/')) {
        content = Lottie.asset(
          source,
          fit: BoxFit.contain,
          animate: true,
          repeat: true,
          errorBuilder: (ctx, err, stack) =>
              _buildProceduralSticker(emoji, animStyle),
        );
      } else {
        content = Lottie.network(
          source,
          fit: BoxFit.contain,
          animate: true,
          repeat: true,
          errorBuilder: (ctx, err, stack) =>
              _buildProceduralSticker(emoji, animStyle),
        );
      }
    } else {
      content = _buildProceduralSticker(emoji, animStyle);
    }

    final body = AnimatedBuilder(
      animation: _springAnim,
      builder: (context, child) {
        return Transform.scale(
          scale: _springAnim.value,
          child: child,
        );
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: content,
      ),
    );

    // If not interactive and no tap handler, return plain body so parent
    // gesture detectors and InkWells receive pointer events without interference.
    if (!widget.isInteractive && widget.onTap == null) {
      return body;
    }

    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: body,
    );
  }

  Widget _buildProceduralSticker(String emoji, TelegramAnimStyle animStyle) {
    final isLivingCharacter = animStyle == TelegramAnimStyle.flameDance ||
        animStyle == TelegramAnimStyle.cryingStream ||
        animStyle == TelegramAnimStyle.angryFume ||
        animStyle == TelegramAnimStyle.laughWobble ||
        animStyle == TelegramAnimStyle.heartbeat ||
        animStyle == TelegramAnimStyle.coinSpin3D;

    return AnimatedBuilder(
      animation: _loopCtrl,
      builder: (context, child) {
        final t = _loopCtrl.value; // 0.0 to 1.0

        if (isLivingCharacter) {
          return CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _LivingCharacterPainter(
              t: t,
              animStyle: animStyle,
              size: widget.size,
            ),
          );
        }

        return CustomPaint(
          painter: _StickerParticlePainter(
            t: t,
            animStyle: animStyle,
            size: widget.size,
          ),
          child: Center(
            child: _applyPhysicsTransform(
              emoji: emoji,
              animStyle: animStyle,
              t: t,
              size: widget.size,
            ),
          ),
        );
      },
    );
  }

  Widget _applyPhysicsTransform({
    required String emoji,
    required TelegramAnimStyle animStyle,
    required double t,
    required double size,
  }) {
    double scaleX = 1.0;
    double scaleY = 1.0;
    double rotation = 0.0;
    double dy = 0.0;
    double dx = 0.0;

    switch (animStyle) {
      case TelegramAnimStyle.heartbeat:
      case TelegramAnimStyle.flameDance:
      case TelegramAnimStyle.cryingStream:
      case TelegramAnimStyle.laughWobble:
      case TelegramAnimStyle.coinSpin3D:
      case TelegramAnimStyle.angryFume:
        // Handled by _LivingCharacterPainter directly
        break;

      case TelegramAnimStyle.levitateFloat:
        dy = -9 * math.sin(t * 2 * math.pi);
        scaleX = 1.0 + 0.04 * math.cos(t * 2 * math.pi);
        scaleY = 1.0 + 0.04 * math.cos(t * 2 * math.pi);
        break;

      case TelegramAnimStyle.partyBurst:
        scaleX = 1.0 + 0.12 * math.sin(t * 4 * math.pi);
        scaleY = 1.0 + 0.12 * math.sin(t * 4 * math.pi);
        rotation = 0.06 * math.sin(t * 2 * math.pi);
        break;

      case TelegramAnimStyle.shockJitter:
        dx = 2.5 * math.sin(t * 28 * math.pi);
        dy = 2.0 * math.cos(t * 28 * math.pi);
        break;

      case TelegramAnimStyle.coolSway:
        rotation = 0.08 * math.sin(t * 2 * math.pi);
        dy = -4 * (math.cos(t * 2 * math.pi)).abs();
        break;

      case TelegramAnimStyle.animalBounce:
        final hop = (math.sin(t * 4 * math.pi)).abs();
        dy = -10 * hop;
        scaleY = 1.0 + 0.10 * (1.0 - hop);
        scaleX = 1.0 - 0.08 * (1.0 - hop);
        break;

      case TelegramAnimStyle.gemShine:
        rotation = 0.06 * math.sin(t * 2 * math.pi);
        dy = -5 * math.sin(t * 2 * math.pi);
        scaleX = 1.0 + 0.05 * math.cos(t * 2 * math.pi);
        scaleY = 1.0 + 0.05 * math.cos(t * 2 * math.pi);
        break;

      case TelegramAnimStyle.fireworks:
        scaleX = 1.0 + 0.15 * math.sin(t * 2 * math.pi);
        scaleY = 1.0 + 0.15 * math.sin(t * 2 * math.pi);
        break;

      case TelegramAnimStyle.magicSparkle:
        dy = -6 * math.sin(t * 2 * math.pi);
        rotation = 0.05 * math.sin(t * 2 * math.pi);
        break;
    }

    final emojiWidget = Text(
      emoji,
      style: TextStyle(
        fontSize: size * 0.52,
        height: 1.0,
      ),
    );

    return Transform.translate(
      offset: Offset(dx, dy),
      child: Transform.rotate(
        angle: rotation,
        child: Transform.scale(
          scaleX: scaleX,
          scaleY: scaleY,
          child: emojiWidget,
        ),
      ),
    );
  }
}

/// Flagship Living Vector Character Painter for ZEV Animated Stickers.
/// Renders authentic, 60 FPS live character animations (no static Unicode text glyphs):
/// - 🔥 Flame: Multi-tiered undulating fire tongues with floating glowing embers.
/// - 😭 Crying: Trembling weeping face with animated cascading water streams and splash ripples.
/// - 😡 Angry: Pulsing crimson rage face, clenched teeth, throbbing vein (💢) & billowing steam clouds.
/// - 😂 Laugh: Rocking laughing face with bouncing tongue and shooting tears of joy.
/// - ❤️ Heart: 3D lub-dub anatomical double-pulse with shockwaves and glossy specular reflection.
/// - 🪙 Coin: 3D perspective Y-axis spinning gold coin with rim thickness and light sheen sweep.
class _LivingCharacterPainter extends CustomPainter {
  final double t; // 0.0 to 1.0
  final TelegramAnimStyle animStyle;
  final double size;

  _LivingCharacterPainter({
    required this.t,
    required this.animStyle,
    required this.size,
  });

  @override
  void paint(Canvas canvas, Size canvasSize) {
    switch (animStyle) {
      case TelegramAnimStyle.flameDance:
        _paintLivingFlame(canvas, canvasSize);
        break;
      case TelegramAnimStyle.cryingStream:
        _paintLivingCryingFace(canvas, canvasSize);
        break;
      case TelegramAnimStyle.angryFume:
        _paintLivingAngryFume(canvas, canvasSize);
        break;
      case TelegramAnimStyle.laughWobble:
        _paintLivingLaughingFace(canvas, canvasSize);
        break;
      case TelegramAnimStyle.heartbeat:
        _paintLivingHeart(canvas, canvasSize);
        break;
      case TelegramAnimStyle.coinSpin3D:
        _paintLiving3DCoin(canvas, canvasSize);
        break;
      default:
        break;
    }
  }

  // ========================================================
  // 1. 🔥 Living Multi-Layered Flame with Dancing Embers
  // ========================================================
  void _paintLivingFlame(Canvas canvas, Size canvasSize) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height / 2;

    // Ambient radial fire glow
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFF3D00).withValues(alpha: 0.32),
          const Color(0xFFFF9100).withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: size * 0.48));
    canvas.drawCircle(Offset(cx, cy), size * 0.48, glowPaint);

    final baseY = canvasSize.height * 0.88;

    // 1. Outer Flame (Crimson Red / Fiery Orange)
    final outerPath = _generateFlamePath(
      cx: cx,
      baseY: baseY,
      width: size * 0.38,
      height: size * 0.80,
      phase: t * 4 * math.pi,
      sway: math.sin(t * 6 * math.pi) * 8.0,
      tongueScale: 1.0,
    );
    final outerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: const [
          Color(0xFFD50000),
          Color(0xFFFF3D00),
          Color(0xFFFF9100),
        ],
      ).createShader(Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height));
    canvas.drawPath(outerPath, outerPaint);

    // 2. Mid Flame (Vibrant Bright Orange / Golden Yellow)
    final midPath = _generateFlamePath(
      cx: cx,
      baseY: baseY - 2,
      width: size * 0.28,
      height: size * 0.62,
      phase: (t + 0.25) * 4 * math.pi,
      sway: math.sin((t + 0.2) * 6 * math.pi) * 6.0,
      tongueScale: 0.85,
    );
    final midPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: const [
          Color(0xFFFF3D00),
          Color(0xFFFFAB00),
          Color(0xFFFFEA00),
        ],
      ).createShader(Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height));
    canvas.drawPath(midPath, midPaint);

    // 3. Inner White-Hot Core Flame
    final innerPath = _generateFlamePath(
      cx: cx,
      baseY: baseY - 4,
      width: size * 0.16,
      height: size * 0.42,
      phase: (t + 0.5) * 4 * math.pi,
      sway: math.sin((t + 0.4) * 6 * math.pi) * 4.0,
      tongueScale: 0.6,
    );
    final innerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: const [
          Color(0xFFFFEA00),
          Colors.white,
        ],
      ).createShader(Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height));
    canvas.drawPath(innerPath, innerPaint);

    // 4. Rising Glowing Embers & Sparks
    final emberPaint = Paint();
    for (int i = 0; i < 7; i++) {
      final pT = (t + (i * 0.14)) % 1.0;
      final eY = baseY - (pT * size * 0.88);
      final eX = cx + math.sin(pT * 3 * math.pi + i * 1.5) * (size * 0.28);
      final alpha = ((1.0 - pT) * (0.3 + 0.7 * math.sin(pT * math.pi))).clamp(0.0, 1.0);
      if (alpha > 0.05) {
        emberPaint.color = (i.isEven ? const Color(0xFFFFD600) : const Color(0xFFFF3D00))
            .withValues(alpha: alpha);
        canvas.drawCircle(Offset(eX, eY), 2.0 + (i % 3) * 0.8, emberPaint);
      }
    }
  }

  Path _generateFlamePath({
    required double cx,
    required double baseY,
    required double width,
    required double height,
    required double phase,
    required double sway,
    required double tongueScale,
  }) {
    final path = Path();
    final tipY = baseY - height;
    final halfW = width / 2;

    // Start bottom center
    path.moveTo(cx, baseY);

    // Left flank curving up with wavy lick
    final lWave = math.sin(phase) * 5.0 * tongueScale;
    path.cubicTo(
      cx - halfW - lWave,
      baseY - height * 0.35,
      cx - halfW * 0.8 + lWave,
      baseY - height * 0.65,
      cx + sway,
      tipY,
    );

    // Right flank curving down with alternate wavy lick
    final rWave = math.cos(phase) * 5.0 * tongueScale;
    path.cubicTo(
      cx + halfW * 0.8 - rWave,
      baseY - height * 0.65,
      cx + halfW + rWave,
      baseY - height * 0.35,
      cx,
      baseY,
    );

    path.close();
    return path;
  }

  // ========================================================
  // 2. 😭 Living Crying Face with Cascading Waterfall Tears
  // ========================================================
  void _paintLivingCryingFace(Canvas canvas, Size canvasSize) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height * 0.44;
    final r = size * 0.31;

    // Sobbing rhythm: rhythmic squashes and shakes
    final sob = math.sin(t * 10 * math.pi);
    final sobScaleY = 1.0 - 0.05 * sob.abs();
    final sobScaleX = 1.0 + 0.05 * sob.abs();

    // 1. Face Ambient Cyan/Blue Glow
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF00D4FF).withValues(alpha: 0.25),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 1.5));
    canvas.drawCircle(Offset(cx, cy), r * 1.5, glowPaint);

    // 2. Golden Face Sphere
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(sobScaleX, sobScaleY);

    final facePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.3),
        radius: 0.95,
        colors: const [
          Color(0xFFFFF59D),
          Color(0xFFFFD54F),
          Color(0xFFFFA000),
        ],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    canvas.drawCircle(Offset.zero, r, facePaint);

    // Top-left glossy highlight
    final glintPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-r * 0.35, -r * 0.35), width: r * 0.4, height: r * 0.25),
      glintPaint,
    );

    // 3. Eyebrows (Sorrowfully arched slanting down-outward / \)
    final browPaint = Paint()
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final browTremble = sob * 1.5;
    // Left eyebrow
    canvas.drawLine(
      Offset(-r * 0.58, -r * 0.32 + browTremble),
      Offset(-r * 0.16, -r * 0.52 + browTremble),
      browPaint,
    );
    // Right eyebrow
    canvas.drawLine(
      Offset(r * 0.58, -r * 0.32 + browTremble),
      Offset(r * 0.16, -r * 0.52 + browTremble),
      browPaint,
    );

    // 4. Closed Squeezed Weeping Eyelids (Inverted tight U-arcs)
    final eyePaint = Paint()
      ..color = const Color(0xFF3E2723)
      ..strokeWidth = 3.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final leftEyePath = Path()
      ..moveTo(-r * 0.55, -r * 0.12)
      ..quadraticBezierTo(-r * 0.36, -r * 0.22, -r * 0.18, -r * 0.12);
    canvas.drawPath(leftEyePath, eyePaint);

    final rightEyePath = Path()
      ..moveTo(r * 0.18, -r * 0.12)
      ..quadraticBezierTo(r * 0.36, -r * 0.22, r * 0.55, -r * 0.12);
    canvas.drawPath(rightEyePath, eyePaint);

    // 5. Wailing Open Mouth
    final mouthPath = Path();
    final mouthH = (r * 0.45) + (r * 0.12 * sob.abs());
    mouthPath.moveTo(-r * 0.32, r * 0.18);
    mouthPath.cubicTo(
      -r * 0.28,
      r * 0.18 + mouthH,
      r * 0.28,
      r * 0.18 + mouthH,
      r * 0.32,
      r * 0.18,
    );
    mouthPath.quadraticBezierTo(0, r * 0.24, -r * 0.32, r * 0.18);
    mouthPath.close();

    final mouthPaint = Paint()..color = const Color(0xFF3E2723);
    canvas.drawPath(mouthPath, mouthPaint);

    // Tongue quivering inside
    final tonguePaint = Paint()..color = const Color(0xFFFF4081);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, r * 0.18 + mouthH * 0.65),
        width: r * 0.36,
        height: mouthH * 0.55,
      ),
      tonguePaint,
    );

    // Upper white teeth bar
    final teethPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, r * 0.22), width: r * 0.35, height: 4.5),
        const Radius.circular(2),
      ),
      teethPaint,
    );

    canvas.restore();

    // 6. Dual Cascading Animated Waterfall Tears (Left & Right)
    final bottomY = canvasSize.height * 0.94;
    _paintTearWaterfall(
      canvas: canvas,
      originX: cx - r * 0.36,
      originY: cy - r * 0.10,
      bottomY: bottomY,
      phaseOffset: 0.0,
      streamWidth: 10.0,
    );
    _paintTearWaterfall(
      canvas: canvas,
      originX: cx + r * 0.36,
      originY: cy - r * 0.10,
      bottomY: bottomY,
      phaseOffset: 0.5,
      streamWidth: 10.0,
    );
  }

  void _paintTearWaterfall({
    required Canvas canvas,
    required double originX,
    required double originY,
    required double bottomY,
    required double phaseOffset,
    required double streamWidth,
  }) {
    final streamHeight = bottomY - originY;
    final wave = math.sin((t + phaseOffset) * 8 * math.pi);

    // Waterfall Liquid Stream Path
    final path = Path();
    path.moveTo(originX - streamWidth / 2, originY);

    // Left flowing edge
    path.cubicTo(
      originX - streamWidth / 2 + wave * 2.5,
      originY + streamHeight * 0.35,
      originX - streamWidth / 2 - wave * 2.5,
      originY + streamHeight * 0.70,
      originX - streamWidth * 0.8,
      bottomY,
    );

    // Bottom splash width
    path.lineTo(originX + streamWidth * 0.8, bottomY);

    // Right flowing edge
    path.cubicTo(
      originX + streamWidth / 2 - wave * 2.5,
      originY + streamHeight * 0.70,
      originX + streamWidth / 2 + wave * 2.5,
      originY + streamHeight * 0.35,
      originX + streamWidth / 2,
      originY,
    );
    path.close();

    final tearStreamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0xFF80D8FF),
          Color(0xFF00B0FF),
          Color(0xFF0091EA),
        ],
      ).createShader(Rect.fromLTWH(originX - 20, originY, 40, streamHeight));
    canvas.drawPath(path, tearStreamPaint);

    // Inner glossy specular flowing streak
    final streakPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(originX - 1.5, originY + (t * streamHeight * 0.5)),
      Offset(originX - 1.5, originY + (t * streamHeight * 0.5) + 16),
      streakPaint,
    );

    // Bottom Splash Ripples & Shooting Droplets
    for (int rip = 0; rip < 2; rip++) {
      final rT = (t + phaseOffset + (rip * 0.5)) % 1.0;
      final ripAlpha = (1.0 - rT) * 0.85;
      final ripWidth = 8.0 + (rT * 18.0);
      final ripHeight = 3.0 + (rT * 6.0);

      final ripPaint = Paint()
        ..color = const Color(0xFF00B0FF).withValues(alpha: ripAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(originX, bottomY), width: ripWidth, height: ripHeight),
        ripPaint,
      );

      // Droplet flying upwards from splash
      final dropY = bottomY - (rT * 18.0);
      final dropX = originX + (rip == 0 ? -1 : 1) * (rT * 10.0);
      final dropPaint = Paint()
        ..color = const Color(0xFF80D8FF).withValues(alpha: ripAlpha)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(dropX, dropY), 1.8 * (1.0 - rT * 0.5), dropPaint);
    }
  }

  // ========================================================
  // 3. 😡 Living Angry / Rage Face with Steam Clouds & Vein (💢)
  // ========================================================
  void _paintLivingAngryFume(Canvas canvas, Size canvasSize) {
    // High-frequency tremor jitter from explosive fury
    final jitterX = math.sin(t * 32 * math.pi) * 1.5;
    final jitterY = math.cos(t * 32 * math.pi) * 1.0;

    final cx = canvasSize.width / 2 + jitterX;
    final cy = canvasSize.height * 0.52 + jitterY;
    final r = size * 0.32;

    // Ambient furious red glow
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFF1744).withValues(alpha: 0.35),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 1.6));
    canvas.drawCircle(Offset(cx, cy), r * 1.6, glowPaint);

    // Billowing Steam Puffs bursting from ears / sides (Rendered behind or around face)
    _paintSteamBlast(
      canvas: canvas,
      origin: Offset(cx - r * 0.95, cy - 2),
      isLeft: true,
    );
    _paintSteamBlast(
      canvas: canvas,
      origin: Offset(cx + r * 0.95, cy - 2),
      isLeft: false,
    );

    // Crimson Fury Face Sphere
    final facePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, -0.2),
        radius: 0.95,
        colors: const [
          Color(0xFFFF5252),
          Color(0xFFD50000),
          Color(0xFF880E4F),
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(Offset(cx, cy), r, facePaint);

    // Severe Furrowed V-Eyebrows
    final browPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..strokeWidth = 4.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Left Brow (slanted fiercely down to bridge of nose)
    canvas.drawLine(
      Offset(cx - r * 0.62, cy - r * 0.40),
      Offset(cx - r * 0.10, cy - r * 0.16),
      browPaint,
    );
    // Right Brow
    canvas.drawLine(
      Offset(cx + r * 0.62, cy - r * 0.40),
      Offset(cx + r * 0.10, cy - r * 0.16),
      browPaint,
    );

    // Glaring Slit Eyes with glowing white/yellow slit pupils
    final eyePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final eyeBorderPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    // Left eye slit
    final leftEyePath = Path()
      ..moveTo(cx - r * 0.58, cy - r * 0.24)
      ..quadraticBezierTo(cx - r * 0.35, cy - r * 0.08, cx - r * 0.14, cy - r * 0.12)
      ..quadraticBezierTo(cx - r * 0.35, cy - r * 0.22, cx - r * 0.58, cy - r * 0.24);
    canvas.drawPath(leftEyePath, eyePaint);
    canvas.drawPath(leftEyePath, eyeBorderPaint);

    // Left pupil
    canvas.drawCircle(Offset(cx - r * 0.34, cy - r * 0.16), 3.0, Paint()..color = const Color(0xFFFFD600));

    // Right eye slit
    final rightEyePath = Path()
      ..moveTo(cx + r * 0.14, cy - r * 0.12)
      ..quadraticBezierTo(cx + r * 0.35, cy - r * 0.08, cx + r * 0.58, cy - r * 0.24)
      ..quadraticBezierTo(cx + r * 0.35, cy - r * 0.22, cx + r * 0.14, cy - r * 0.12);
    canvas.drawPath(rightEyePath, eyePaint);
    canvas.drawPath(rightEyePath, eyeBorderPaint);

    // Right pupil
    canvas.drawCircle(Offset(cx + r * 0.34, cy - r * 0.16), 3.0, Paint()..color = const Color(0xFFFFD600));

    // Clenched Teeth Gritting Snarl Mouth
    final mouthRect = Rect.fromCenter(
      center: Offset(cx, cy + r * 0.40),
      width: r * 1.15,
      height: r * 0.46,
    );
    final mouthRRect = RRect.fromRectAndRadius(mouthRect, const Radius.circular(8));
    final mouthFill = Paint()..color = const Color(0xFF210505);
    canvas.drawRRect(mouthRRect, mouthFill);

    // Clenched White Teeth inside
    final teethPaint = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + r * 0.40), width: r * 1.08, height: r * 0.38),
        const Radius.circular(6),
      ),
      teethPaint,
    );

    // Teeth division lines
    final linePaint = Paint()
      ..color = const Color(0xFF374151)
      ..strokeWidth = 1.4;
    // Horizontal center divider
    canvas.drawLine(
      Offset(mouthRect.left + 4, mouthRect.top + mouthRect.height / 2),
      Offset(mouthRect.right - 4, mouthRect.top + mouthRect.height / 2),
      linePaint,
    );
    // Vertical teeth segments
    for (int i = 1; i <= 4; i++) {
      final x = mouthRect.left + (mouthRect.width / 5) * i;
      canvas.drawLine(
        Offset(x, mouthRect.top + 3),
        Offset(x, mouthRect.bottom - 3),
        linePaint,
      );
    }

    // Outer mouth stroke
    final mouthStroke = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawRRect(mouthRRect, mouthStroke);

    // Pulsing Anime Rage Vein Mark (💢) on Forehead
    final veinPulse = 1.0 + 0.35 * (math.sin(t * 8 * math.pi)).abs();
    _paintAnimeRageVein(
      canvas: canvas,
      center: Offset(cx + r * 0.50, cy - r * 0.55),
      scale: veinPulse,
    );
  }

  void _paintSteamBlast({
    required Canvas canvas,
    required Offset origin,
    required bool isLeft,
  }) {
    for (int i = 0; i < 4; i++) {
      final pT = (t + (i * 0.25)) % 1.0;
      final dist = 8.0 + (pT * size * 0.24);
      final puffX = origin.dx + (isLeft ? -dist : dist);
      final puffY = origin.dy - (pT * 16.0) + math.sin(pT * 2 * math.pi) * 3.0;
      final puffR = 3.5 + (pT * 11.0);
      final alpha = ((1.0 - pT) * 0.88).clamp(0.0, 1.0);

      if (alpha > 0.05) {
        final steamPaint = Paint()
          ..color = Colors.white.withValues(alpha: alpha)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(puffX, puffY), puffR, steamPaint);

        // Soft steam outline
        final steamBorder = Paint()
          ..color = const Color(0xFFE2E8F0).withValues(alpha: alpha * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;
        canvas.drawCircle(Offset(puffX, puffY), puffR, steamBorder);
      }
    }
  }

  void _paintAnimeRageVein({
    required Canvas canvas,
    required Offset center,
    required double scale,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);

    final veinPaint = Paint()
      ..color = const Color(0xFFFF1744)
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const arm = 9.0;
    // 4 curved branching arms of the anger cross mark
    final p1 = Path()
      ..moveTo(-arm, -2)
      ..quadraticBezierTo(-2, -2, -2, -arm);
    final p2 = Path()
      ..moveTo(2, -arm)
      ..quadraticBezierTo(2, -2, arm, -2);
    final p3 = Path()
      ..moveTo(arm, 2)
      ..quadraticBezierTo(2, 2, 2, arm);
    final p4 = Path()
      ..moveTo(-2, arm)
      ..quadraticBezierTo(-2, 2, -arm, 2);

    canvas.drawPath(p1, veinPaint);
    canvas.drawPath(p2, veinPaint);
    canvas.drawPath(p3, veinPaint);
    canvas.drawPath(p4, veinPaint);

    canvas.restore();
  }

  // ========================================================
  // 4. 😂 Living Laughing Face with Shooting Tears of Joy
  // ========================================================
  void _paintLivingLaughingFace(Canvas canvas, Size canvasSize) {
    // Laughing rhythm: head rocking and bouncing up and down
    final bounce = (math.sin(t * 12 * math.pi)).abs();
    final rock = 0.08 * math.sin(t * 6 * math.pi);

    final cx = canvasSize.width / 2;
    final cy = canvasSize.height * 0.48 - (bounce * 7.0);
    final r = size * 0.32;

    // Ambient joyful gold aura
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFD600).withValues(alpha: 0.28),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 1.5));
    canvas.drawCircle(Offset(cx, cy), r * 1.5, glowPaint);

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rock);

    // Golden Yellow Head Sphere
    final facePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.3),
        radius: 0.95,
        colors: const [
          Color(0xFFFFF9C4),
          Color(0xFFFFD54F),
          Color(0xFFFFA000),
        ],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    canvas.drawCircle(Offset.zero, r, facePaint);

    // Rosy Blushing Cheeks
    final cheekPaint = Paint()
      ..color = const Color(0xFFFF4081).withValues(alpha: 0.42)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(-r * 0.62, r * 0.12), r * 0.22, cheekPaint);
    canvas.drawCircle(Offset(r * 0.62, r * 0.12), r * 0.22, cheekPaint);

    // Joyful Squinting Eyes (Inverted curved wedge arcs ^ ^)
    final eyePaint = Paint()
      ..color = const Color(0xFF3E2723)
      ..strokeWidth = 3.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final leftEye = Path()
      ..moveTo(-r * 0.58, -r * 0.10)
      ..quadraticBezierTo(-r * 0.38, -r * 0.32, -r * 0.16, -r * 0.10);
    canvas.drawPath(leftEye, eyePaint);

    final rightEye = Path()
      ..moveTo(r * 0.16, -r * 0.10)
      ..quadraticBezierTo(r * 0.38, -r * 0.32, r * 0.58, -r * 0.10);
    canvas.drawPath(rightEye, eyePaint);

    // Huge Crescent Laughing Mouth
    final mouthPath = Path();
    mouthPath.moveTo(-r * 0.70, r * 0.02);
    mouthPath.quadraticBezierTo(0, -r * 0.04, r * 0.70, r * 0.02);
    mouthPath.cubicTo(r * 0.60, r * 0.85, -r * 0.60, r * 0.85, -r * 0.70, r * 0.02);
    mouthPath.close();

    final mouthPaint = Paint()..color = const Color(0xFF4A0E17);
    canvas.drawPath(mouthPath, mouthPaint);

    // Top teeth band
    final teethPath = Path()
      ..moveTo(-r * 0.65, r * 0.02)
      ..quadraticBezierTo(0, -r * 0.04, r * 0.65, r * 0.02)
      ..lineTo(r * 0.58, r * 0.20)
      ..quadraticBezierTo(0, r * 0.14, -r * 0.58, r * 0.20)
      ..close();
    canvas.drawPath(teethPath, Paint()..color = Colors.white);

    // Bouncing Pink Tongue
    final tongueY = r * 0.45 - (bounce * 4.0);
    final tonguePaint = Paint()..color = const Color(0xFFFF4081);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, tongueY), width: r * 0.58, height: r * 0.38),
      tonguePaint,
    );

    canvas.restore();

    // Shooting Tears of Joy (Horizontal loops flying outwards)
    _paintShootingJoyTears(
      canvas: canvas,
      origin: Offset(cx - r * 0.65, cy - r * 0.12),
      isLeft: true,
    );
    _paintShootingJoyTears(
      canvas: canvas,
      origin: Offset(cx + r * 0.65, cy - r * 0.12),
      isLeft: false,
    );
  }

  void _paintShootingJoyTears({
    required Canvas canvas,
    required Offset origin,
    required bool isLeft,
  }) {
    for (int i = 0; i < 3; i++) {
      final pT = (t + (i * 0.33)) % 1.0;
      final dist = (pT * size * 0.26);
      final tearX = origin.dx + (isLeft ? -dist : dist);
      final tearY = origin.dy - math.sin(pT * math.pi) * 14.0 + (pT * 16.0);
      final alpha = (1.0 - pT) * 0.9;

      if (alpha > 0.05) {
        final tearPaint = Paint()
          ..color = const Color(0xFF00B0FF).withValues(alpha: alpha)
          ..style = PaintingStyle.fill;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(tearX, tearY),
            width: (isLeft ? 6.0 : 6.0) * (1.0 - pT * 0.4),
            height: 9.0 * (1.0 - pT * 0.4),
          ),
          tearPaint,
        );
      }
    }
  }

  // ========================================================
  // 5. ❤️ Living 3D Beating Heart (Lub-Dub Pulse & Shockwaves)
  // ========================================================
  void _paintLivingHeart(Canvas canvas, Size canvasSize) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height * 0.52;

    // True biological lub-dub double pulse
    double pulseScale = 1.0;
    if (t < 0.18) {
      pulseScale = 1.0 + 0.22 * math.sin((t / 0.18) * math.pi);
    } else if (t >= 0.22 && t < 0.40) {
      pulseScale = 1.0 + 0.32 * math.sin(((t - 0.22) / 0.18) * math.pi);
    } else {
      pulseScale = 1.0 - 0.04 * math.sin(((t - 0.40) / 0.60) * math.pi);
    }

    // Concentric acoustic shockwave rings
    for (int ring = 0; ring < 2; ring++) {
      final rT = (t + (ring * 0.5)) % 1.0;
      final ringAlpha = (1.0 - rT) * 0.55;
      final ringScale = 0.9 + (rT * 0.85);

      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(ringScale);
      final shockwavePath = _buildHeartPath(size * 0.36);
      final shockwavePaint = Paint()
        ..color = const Color(0xFFFF2D55).withValues(alpha: ringAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawPath(shockwavePath, shockwavePaint);
      canvas.restore();
    }

    // Main 3D Shaded Heart
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(pulseScale);

    final heartPath = _buildHeartPath(size * 0.38);

    // 3D Gradient Fill
    final heartPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        radius: 0.90,
        colors: const [
          Color(0xFFFF5252),
          Color(0xFFFF1744),
          Color(0xFFD50000),
          Color(0xFF880E4F),
        ],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: size * 0.4));
    canvas.drawPath(heartPath, heartPaint);

    // 3D Specular Curved Glossy Highlight on Shoulder
    final glintPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    final glintPath = Path()
      ..moveTo(-size * 0.28, -size * 0.08)
      ..cubicTo(-size * 0.34, -size * 0.24, -size * 0.18, -size * 0.34, -size * 0.06, -size * 0.24);
    canvas.drawPath(glintPath, glintPaint);

    canvas.restore();

    // Floating mini hearts
    final miniHeartPaint = Paint();
    for (int i = 0; i < 3; i++) {
      final pT = (t + (i * 0.33)) % 1.0;
      final hX = cx + (i == 0 ? -size * 0.32 : (i == 1 ? size * 0.32 : 0.0)) +
          math.sin(pT * 2 * math.pi) * 8.0;
      final hY = cy - (pT * size * 0.70);
      final alpha = (1.0 - pT) * 0.85;

      if (alpha > 0.05) {
        miniHeartPaint.color = const Color(0xFFFF2D55).withValues(alpha: alpha);
        canvas.save();
        canvas.translate(hX, hY);
        canvas.scale(0.25 * (1.0 - pT * 0.3));
        canvas.drawPath(_buildHeartPath(size * 0.25), miniHeartPaint);
        canvas.restore();
      }
    }
  }

  Path _buildHeartPath(double s) {
    final path = Path();
    path.moveTo(0, s * 0.55);
    path.cubicTo(-s * 0.85, s * 0.05, -s * 0.85, -s * 0.65, 0, -s * 0.32);
    path.cubicTo(s * 0.85, -s * 0.65, s * 0.85, s * 0.05, 0, s * 0.55);
    path.close();
    return path;
  }

  // ========================================================
  // 6. 🪙 Living 3D Perspective Spinning Gold Coin
  // ========================================================
  void _paintLiving3DCoin(Canvas canvas, Size canvasSize) {
    final cx = canvasSize.width / 2;
    final cy = canvasSize.height * 0.50 + math.sin(t * 2 * math.pi) * 3.0;

    final angle = t * 2 * math.pi;
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    final absCos = cosA.abs().clamp(0.04, 1.0);

    final r = size * 0.36;
    final edgeWidth = size * 0.07 * sinA.abs();

    // Ambient Golden Sparkle Aura
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFD700).withValues(alpha: 0.28),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 1.4));
    canvas.drawCircle(Offset(cx, cy), r * 1.4, glowPaint);

    // 1. 3D Coin Extruded Rim Edge (Visible during perspective rotation)
    if (edgeWidth > 0.5) {
      final edgeDirection = sinA > 0 ? 1.0 : -1.0;
      final edgeRect = Rect.fromCenter(
        center: Offset(cx + (edgeDirection * edgeWidth * 0.5), cy),
        width: r * absCos + edgeWidth,
        height: r * 2.0,
      );
      final edgePaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Color(0xFFFFB300),
            Color(0xFFB78103),
            Color(0xFFFFD54F),
            Color(0xFF8D6200),
          ],
        ).createShader(edgeRect);
      canvas.drawOval(edgeRect, edgePaint);
    }

    // 2. Main Gold Coin Face
    final faceRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: r * 2.0 * absCos,
      height: r * 2.0,
    );
    final facePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.2, -0.3),
        radius: 0.95,
        colors: const [
          Color(0xFFFFF9C4),
          Color(0xFFFFD54F),
          Color(0xFFFFB300),
          Color(0xFFFF8F00),
        ],
      ).createShader(faceRect);
    canvas.drawOval(faceRect, facePaint);

    // 3. Inner Engraved Rim Ring
    final innerRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: r * 1.68 * absCos,
      height: r * 1.68,
    );
    final innerBorder = Paint()
      ..color = const Color(0xFFB78103)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawOval(innerRect, innerBorder);

    // 4. Center Embossed Star Badge
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(absCos, 1.0);

    final starPath = Path();
    const starR = 14.0;
    const innerStarR = 6.5;
    for (int s = 0; s < 10; s++) {
      final a = (s * math.pi / 5) - (math.pi / 2);
      final currentR = s.isEven ? starR : innerStarR;
      final px = currentR * math.cos(a);
      final py = currentR * math.sin(a);
      if (s == 0) {
        starPath.moveTo(px, py);
      } else {
        starPath.lineTo(px, py);
      }
    }
    starPath.close();

    final starPaint = Paint()..color = const Color(0xFFFFF8E1);
    final starShadow = Paint()
      ..color = const Color(0xFFB78103)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(starPath, starPaint);
    canvas.drawPath(starPath, starShadow);

    // 5. Specular Light Bar Sweep across coin surface
    final sheenPos = ((t * 2.0) % 1.0);
    final sheenX = -r + (sheenPos * r * 2.0);
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.65),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCenter(center: Offset(sheenX, 0), width: 18.0, height: r * 2.0));
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 1.8, height: r * 1.8),
      sheenPaint,
    );

    canvas.restore();

    // 6. Sparkling Starlets Popping Around
    _paintSparkleStars(canvas, Offset(cx, cy));
  }

  void _paintSparkleStars(Canvas canvas, Offset center) {
    final sparklePaint = Paint()..color = const Color(0xFFFFD700);
    for (int i = 0; i < 3; i++) {
      final pT = (t + (i * 0.33)) % 1.0;
      final angle = (i * (2 * math.pi / 3)) + (t * math.pi);
      final dist = size * 0.38;
      final x = center.dx + math.cos(angle) * dist;
      final y = center.dy + math.sin(angle) * dist;

      final scale = math.sin(pT * math.pi);
      if (scale > 0.05) {
        sparklePaint.color = const Color(0xFFFFD700).withValues(alpha: scale * 0.85);
        final r = 3.6 * scale;

        final path = Path()
          ..moveTo(x, y - r * 1.8)
          ..lineTo(x + r * 0.5, y - r * 0.5)
          ..lineTo(x + r * 1.8, y)
          ..lineTo(x + r * 0.5, y + r * 0.5)
          ..lineTo(x, y + r * 1.8)
          ..lineTo(x - r * 0.5, y + r * 0.5)
          ..lineTo(x - r * 1.8, y)
          ..lineTo(x - r * 0.5, y - r * 0.5)
          ..close();

        canvas.drawPath(path, sparklePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LivingCharacterPainter oldDelegate) => true;
}

/// Particle painter for 60 FPS live Telegram sticker effects
/// (floating mini hearts, embers, tears, confetti, magical stars).
class _StickerParticlePainter extends CustomPainter {
  final double t; // 0.0 to 1.0
  final TelegramAnimStyle animStyle;
  final double size;

  _StickerParticlePainter({
    required this.t,
    required this.animStyle,
    required this.size,
  });

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final center = Offset(canvasSize.width / 2, canvasSize.height / 2);

    // Ambient soft glowing aura behind sticker
    final glowPaint = Paint()..style = PaintingStyle.fill;
    Color glowColor;
    switch (animStyle) {
      case TelegramAnimStyle.heartbeat:
        glowColor = const Color(0xFFFF2D55);
        break;
      case TelegramAnimStyle.flameDance:
        glowColor = const Color(0xFFFF6D00);
        break;
      case TelegramAnimStyle.cryingStream:
        glowColor = const Color(0xFF00D4FF);
        break;
      case TelegramAnimStyle.coinSpin3D:
      case TelegramAnimStyle.gemShine:
        glowColor = const Color(0xFFFFD700);
        break;
      case TelegramAnimStyle.partyBurst:
      case TelegramAnimStyle.fireworks:
        glowColor = const Color(0xFFA855F7);
        break;
      case TelegramAnimStyle.magicSparkle:
        glowColor = const Color(0xFF00E5FF);
        break;
      default:
        glowColor = const Color(0xFF536DFE);
        break;
    }

    glowPaint.shader = RadialGradient(
      colors: [
        glowColor.withValues(alpha: 0.14),
        glowColor.withValues(alpha: 0.0),
      ],
    ).createShader(Rect.fromCircle(center: center, radius: size * 0.45));
    canvas.drawCircle(center, size * 0.45, glowPaint);

    // Specialized particle systems
    switch (animStyle) {
      case TelegramAnimStyle.heartbeat:
        _paintFloatingHearts(canvas, center);
        break;
      case TelegramAnimStyle.flameDance:
        _paintFlameEmbers(canvas, center);
        break;
      case TelegramAnimStyle.cryingStream:
        _paintCryingTears(canvas, center);
        break;
      case TelegramAnimStyle.partyBurst:
        _paintConfetti(canvas, center);
        break;
      case TelegramAnimStyle.magicSparkle:
      case TelegramAnimStyle.gemShine:
      case TelegramAnimStyle.coinSpin3D:
        _paintSparkles(canvas, center);
        break;
      default:
        break;
    }
  }

  void _paintFloatingHearts(Canvas canvas, Offset center) {
    final heartPaint = Paint()..color = const Color(0xFFFF2D55);
    for (int i = 0; i < 3; i++) {
      final pT = (t + (i * 0.33)) % 1.0;
      final y = center.dy + 10 - (pT * size * 0.65);
      final x = center.dx + (i == 0 ? -size * 0.28 : (i == 1 ? size * 0.28 : 0.0)) +
          math.sin(pT * 2 * math.pi) * 6;
      final alpha = (1.0 - pT) * 0.7;
      if (alpha > 0.05) {
        heartPaint.color = const Color(0xFFFF2D55).withValues(alpha: alpha);
        final r = (3.5 + i) * (1.0 - (pT * 0.4));
        canvas.drawCircle(Offset(x, y), r, heartPaint);
      }
    }
  }

  void _paintFlameEmbers(Canvas canvas, Offset center) {
    final emberPaint = Paint();
    for (int i = 0; i < 4; i++) {
      final pT = (t + (i * 0.25)) % 1.0;
      final y = center.dy + size * 0.2 - (pT * size * 0.75);
      final x = center.dx + (math.sin((pT + i) * 3 * math.pi) * (size * 0.22));
      final alpha = (1.0 - pT) * 0.85;
      if (alpha > 0.05) {
        emberPaint.color = (i.isEven ? const Color(0xFFFFAB00) : const Color(0xFFFF3D00))
            .withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), 2.2 + (i * 0.6), emberPaint);
      }
    }
  }

  void _paintCryingTears(Canvas canvas, Offset center) {
    final tearPaint = Paint()..color = const Color(0xFF00B0FF);
    for (int i = 0; i < 2; i++) {
      final pT = (t + (i * 0.5)) % 1.0;
      final xOffset = (i == 0 ? -size * 0.18 : size * 0.18);
      final y = center.dy - size * 0.05 + (pT * size * 0.48);
      final alpha = (1.0 - (pT * 0.7));
      tearPaint.color = const Color(0xFF00B0FF).withValues(alpha: alpha);

      // Teardrop shape (pill)
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(center.dx + xOffset, y), width: 4.5, height: 9.0),
          const Radius.circular(3.0),
        ),
        tearPaint,
      );
    }
  }

  void _paintConfetti(Canvas canvas, Offset center) {
    final colors = [
      const Color(0xFFFF1744),
      const Color(0xFFFFD600),
      const Color(0xFF00E676),
      const Color(0xFF00B0FF),
      const Color(0xFFAA00FF),
    ];

    for (int i = 0; i < 6; i++) {
      final pT = (t + (i * 0.16)) % 1.0;
      final angle = (i * (math.pi / 3)) + (pT * 0.8);
      final dist = (size * 0.25) + (pT * size * 0.22);
      final x = center.dx + math.cos(angle) * dist;
      final y = center.dy + math.sin(angle) * dist + (pT * 8);

      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: (1.0 - pT) * 0.9);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(pT * 4 * math.pi);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: 4.0, height: 7.0),
        paint,
      );
      canvas.restore();
    }
  }

  void _paintSparkles(Canvas canvas, Offset center) {
    final sparklePaint = Paint()..color = const Color(0xFFFFD700);
    for (int i = 0; i < 3; i++) {
      final pT = (t + (i * 0.33)) % 1.0;
      final angle = (i * (2 * math.pi / 3)) + (t * math.pi);
      final dist = size * 0.36;
      final x = center.dx + math.cos(angle) * dist;
      final y = center.dy + math.sin(angle) * dist;

      final scale = math.sin(pT * math.pi);
      if (scale > 0.05) {
        sparklePaint.color = const Color(0xFFFFD700).withValues(alpha: scale * 0.85);
        final r = 3.5 * scale;

        // Draw 4-point starlet
        final path = Path()
          ..moveTo(x, y - r * 1.8)
          ..lineTo(x + r * 0.5, y - r * 0.5)
          ..lineTo(x + r * 1.8, y)
          ..lineTo(x + r * 0.5, y + r * 0.5)
          ..lineTo(x, y + r * 1.8)
          ..lineTo(x - r * 0.5, y + r * 0.5)
          ..lineTo(x - r * 1.8, y)
          ..lineTo(x - r * 0.5, y - r * 0.5)
          ..close();

        canvas.drawPath(path, sparklePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StickerParticlePainter oldDelegate) => true;
}
