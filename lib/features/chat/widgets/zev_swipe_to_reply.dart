import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ultra-smooth WhatsApp & Telegram style Swipe-to-Reply gesture widget for ZEV.
class ZevSwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final bool isMine;
  final bool enabled;

  const ZevSwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.isMine = false,
    this.enabled = true,
  });

  @override
  State<ZevSwipeToReply> createState() => _ZevSwipeToReplyState();
}

class _ZevSwipeToReplyState extends State<ZevSwipeToReply>
    with SingleTickerProviderStateMixin {
  late final AnimationController _resetController;
  late Animation<double> _resetAnimation;

  double _dragOffset = 0.0;
  bool _hasTriggeredHaptic = false;

  static const double _triggerThreshold = 52.0;
  static const double _maxDragOffset = 88.0;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _resetAnimation = Tween<double>(begin: 0.0, end: 0.0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    )..addListener(() {
        setState(() {
          _dragOffset = _resetAnimation.value;
        });
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    if (_resetController.isAnimating) {
      _resetController.stop();
    }
    _hasTriggeredHaptic = false;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;

    final delta = details.primaryDelta ?? 0.0;
    // Friction-damped elastic drag
    double nextOffset = _dragOffset + (delta * 0.55);

    // Clamp between -_maxDragOffset and _maxDragOffset
    nextOffset = nextOffset.clamp(-_maxDragOffset, _maxDragOffset);

    if (nextOffset.abs() >= _triggerThreshold) {
      if (!_hasTriggeredHaptic) {
        HapticFeedback.mediumImpact();
        _hasTriggeredHaptic = true;
      }
    } else {
      _hasTriggeredHaptic = false;
    }

    setState(() {
      _dragOffset = nextOffset;
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;

    if (_dragOffset.abs() >= _triggerThreshold) {
      widget.onReply();
    }

    _startResetAnimation();
  }

  void _onHorizontalDragCancel() {
    if (!widget.enabled) return;
    _startResetAnimation();
  }

  void _startResetAnimation() {
    _hasTriggeredHaptic = false;
    _resetAnimation = Tween<double>(begin: _dragOffset, end: 0.0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    );
    _resetController.forward(from: 0.0);
  }

  Widget _buildReplyIndicator(bool isDark) {
    if (_dragOffset == 0.0) return const SizedBox.shrink();

    final isSwipeRight = _dragOffset > 0;
    final progress = (_dragOffset.abs() / _triggerThreshold).clamp(0.0, 1.0);
    final isTriggered = _dragOffset.abs() >= _triggerThreshold;

    final scale = isTriggered ? 1.12 : (0.25 + (0.75 * progress));
    final opacity = progress.clamp(0.0, 1.0);
    final rotation = isSwipeRight
        ? (-math.pi / 4) * (1.0 - progress)
        : (math.pi / 4) * (1.0 - progress);

    return Positioned(
      left: isSwipeRight ? 12 : null,
      right: !isSwipeRight ? 12 : null,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: Transform.rotate(
            angle: rotation,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isTriggered
                    ? const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF38BDF8)],
                      )
                    : null,
                color: isTriggered
                    ? null
                    : (isDark ? const Color(0xFF1E293B) : Colors.white),
                border: Border.all(
                  color: isTriggered
                      ? Colors.transparent
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.15)
                          : Colors.black.withValues(alpha: 0.08)),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isTriggered ? const Color(0xFF2563EB) : Colors.black)
                        .withValues(alpha: isTriggered ? 0.40 : 0.12),
                    blurRadius: isTriggered ? 10 : 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                Icons.reply_rounded,
                size: 20,
                color: isTriggered
                    ? Colors.white
                    : (isDark ? Colors.white70 : const Color(0xFF2563EB)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (_dragOffset != 0.0) _buildReplyIndicator(isDark),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
