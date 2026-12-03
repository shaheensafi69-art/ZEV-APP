import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/services/zev_security_screen_service.dart';
import '../models/direct_message_model.dart';
import 'zev_particle_dissolve.dart';

/// Persistent tracker for opened view-once media message IDs.
/// Guarantees that view-once media only expires after the recipient actually opens it.
class ViewOnceTracker {
  static final Set<String> _openedIds = {};
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('zev_opened_view_once_ids') ?? [];
      _openedIds.addAll(list);
      _initialized = true;
    } catch (_) {}
  }

  static bool isOpened(String messageId) {
    if (messageId.isEmpty) return false;
    return _openedIds.contains(messageId);
  }

  static Future<void> markOpened(String messageId) async {
    if (messageId.isEmpty) return;
    _openedIds.add(messageId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('zev_opened_view_once_ids', _openedIds.toList());
    } catch (_) {}
  }
}

/// Star representation for Telegram-style stardust background.
class _StardustStar {
  final double xRatio;
  final double yRatio;
  final double radius;
  final double opacity;
  final bool hasGlow;

  const _StardustStar({
    required this.xRatio,
    required this.yRatio,
    required this.radius,
    required this.opacity,
    this.hasGlow = false,
  });
}

/// Custom painter rendering seeded galaxy stardust over an atmospheric dark space gradient,
/// exactly matching Telegram's secret view-once media message bubble.
class _TelegramStardustPainter extends CustomPainter {
  static final List<_StardustStar> _stars = _generateStars();

  static List<_StardustStar> _generateStars() {
    final rng = math.Random(1337);
    final list = <_StardustStar>[];
    for (int i = 0; i < 300; i++) {
      list.add(
        _StardustStar(
          xRatio: rng.nextDouble(),
          yRatio: rng.nextDouble(),
          radius: 0.35 + rng.nextDouble() * 1.35,
          opacity: 0.2 + rng.nextDouble() * 0.78,
          hasGlow: rng.nextDouble() < 0.12,
        ),
      );
    }
    return list;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Deep atmospheric gradient matching Telegram's secret photo card
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF131A29), // midnight slate
          Color(0xFF1B253B), // deep indigo nebula
          Color(0xFF282233), // twilight muted plum
          Color(0xFF3B2A22), // warm dark amber / bronze glow
        ],
        stops: [0.0, 0.38, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final dotPaint = Paint()..style = PaintingStyle.fill;
    final glowPaint = Paint()..style = PaintingStyle.fill;

    for (final s in _stars) {
      final cx = s.xRatio * size.width;
      final cy = s.yRatio * size.height;

      if (s.hasGlow) {
        glowPaint.color = Colors.white.withValues(alpha: s.opacity * 0.4);
        glowPaint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
        canvas.drawCircle(Offset(cx, cy), s.radius * 2.0, glowPaint);
      }

      dotPaint.color = Colors.white.withValues(alpha: s.opacity);
      canvas.drawCircle(Offset(cx, cy), s.radius, dotPaint);
    }

    // Subtle edge vignette
    final vignettePaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.15,
        colors: [
          Colors.transparent,
          Colors.black.withValues(alpha: 0.32),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, vignettePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Telegram-style Flagship View-Once Media Message Card with Stardust Preview & Flame Icon.
/// Features:
/// - Exact visual styling from Telegram Secret Chat (atmospheric nebula, seeded stardust, center flame)
/// - WhatsApp-style Sender Privacy Lock (sender cannot view sent media)
/// - Recipient-driven countdown: Timer ONLY starts when recipient taps and opens the viewer!
/// - 1x View (single viewing session) or Timed View (5s, 10s, 30s)
/// - Particle dissolve ash/dust animation on expiry
/// - Anti-leak screenshot watermark protection
class ViewOnceMessageCard extends StatefulWidget {
  final DirectMessageModel message;
  final bool isMine;
  final VoidCallback? onOpened;

  const ViewOnceMessageCard({
    super.key,
    required this.message,
    required this.isMine,
    this.onOpened,
  });

  @override
  State<ViewOnceMessageCard> createState() => _ViewOnceMessageCardState();
}

class _ViewOnceMessageCardState extends State<ViewOnceMessageCard> {
  bool _hasOpened = false;
  bool _isDissolving = false;

  @override
  void initState() {
    super.initState();
    ViewOnceTracker.init().then((_) {
      if (mounted && ViewOnceTracker.isOpened(widget.message.id)) {
        setState(() {});
      }
    });
  }

  // NOTE: Crucial fix: Do NOT check widget.message.isRead here!
  // Marking a message as read when entering the chat must NOT expire view-once media.
  // It ONLY expires when the recipient actually taps and views it.
  bool get _isOpened =>
      _hasOpened ||
      ViewOnceTracker.isOpened(widget.message.id) ||
      widget.message.localSendState == 'opened';

  bool get _isVideo =>
      widget.message.messageType == 'video' ||
      (widget.message.mimeType ?? '').contains('video');

  int get _durationSeconds {
    final name = widget.message.fileName ?? '';
    final match = RegExp(r'view_once_(\d+)s').firstMatch(name);
    if (match != null) {
      return int.tryParse(match.group(1)!) ?? 0;
    }
    return 0; // 0 represents 1x View (single view, no countdown timer)
  }

  String get _timeString {
    final d = widget.message.createdAt;
    final hour = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
    final min = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$min $ampm';
  }

  void _showSenderLockNotice() {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: const [
            Icon(Icons.shield_rounded, color: Color(0xFF38BDF8), size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Sender Privacy: View-once media cannot be opened once sent.',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleCardTap() async {
    // 1. WhatsApp/Telegram Rule: The sender cannot view view-once media once sent!
    if (widget.isMine) {
      _showSenderLockNotice();
      return;
    }

    // 2. Check if already opened/expired
    if (_isOpened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'This view-once media has already expired and dissolved.',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final url = widget.message.attachmentUrl ?? widget.message.localFilePath;
    if (url == null || url.isEmpty) return;

    HapticFeedback.mediumImpact();

    // 3. Open viewer - countdown starts ONLY here!
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ViewOnceMediaViewer(
          mediaUrl: url,
          isVideo: _isVideo,
          durationSeconds: _durationSeconds,
        ),
      ),
    );

    // 4. Mark as opened and trigger Thanos ash dissolution
    await ViewOnceTracker.markOpened(widget.message.id);

    if (mounted) {
      setState(() {
        _isDissolving = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ZevColors.isThemeDark(context);

    // Once opened / expired, render compact sleek badge
    if (_isOpened) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: widget.isMine
              ? Colors.white.withValues(alpha: 0.12)
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: widget.isMine
                ? Colors.white.withValues(alpha: 0.22)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              size: 18,
              color: widget.isMine
                  ? Colors.white.withValues(alpha: 0.5)
                  : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
            ),
            const SizedBox(width: 8),
            Text(
              widget.isMine ? 'Sent • View-Once' : 'Opened • Expired',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w600,
                color: widget.isMine
                    ? Colors.white.withValues(alpha: 0.7)
                    : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
              ),
            ),
          ],
        ),
      );
    }

    // Unopened Telegram-style Stardust Message Card
    const double cardWidth = 240.0;
    const double cardHeight = 152.0;

    final cardContent = GestureDetector(
      onTap: _handleCardTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: cardWidth,
          height: cardHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.42),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.38),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                blurRadius: 10,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Atmospheric nebula background with seeded glittering stardust
              CustomPaint(
                painter: _TelegramStardustPainter(),
              ),

              // Center: Circular frosted dark glass button with white flame icon
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.44),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      _isVideo
                          ? Icons.local_fire_department_rounded
                          : Icons.local_fire_department_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),

              // Top-Left Badge: Duration (⟳ 1 or ⏱️ 5s / 10s / 30s)
              Positioned(
                top: 9,
                left: 9,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.52),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _durationSeconds > 0
                            ? Icons.timer_outlined
                            : Icons.replay_rounded,
                        size: 13,
                        color: Colors.white.withValues(alpha: 0.95),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _durationSeconds > 0
                            ? '${_durationSeconds}s'
                            : (_isVideo ? '1x' : '1'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom-Right Badge: Timestamp and checkmark ticks
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.52),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _timeString,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (widget.isMine) ...[
                        const SizedBox(width: 4),
                        Icon(
                          widget.message.isRead
                              ? Icons.done_all_rounded
                              : (widget.message.isDelivered
                                  ? Icons.done_all_rounded
                                  : Icons.done_rounded),
                          size: 12,
                          color: widget.message.isRead
                              ? const Color(0xFF38BDF8)
                              : Colors.white70,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return ZevDissolveWrapper(
      isDissolving: _isDissolving,
      onDissolved: () {
        if (mounted) {
          setState(() {
            _hasOpened = true;
            _isDissolving = false;
          });
          widget.onOpened?.call();
        }
      },
      child: cardContent,
    );
  }
}

/// Fullscreen View-Once Viewer with dynamic countdown timer, screenshot watermarking,
/// and automatic self-destruction.
class ViewOnceMediaViewer extends StatefulWidget {
  final String mediaUrl;
  final bool isVideo;
  final int durationSeconds;

  const ViewOnceMediaViewer({
    super.key,
    required this.mediaUrl,
    required this.isVideo,
    this.durationSeconds = 0,
  });

  @override
  State<ViewOnceMediaViewer> createState() => _ViewOnceMediaViewerState();
}

class _ViewOnceMediaViewerState extends State<ViewOnceMediaViewer> {
  VideoPlayerController? _videoCtrl;
  Timer? _countdownTimer;
  late int _secondsLeft;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    unawaited(ZevSecurityScreenService.enableSecureScreen());
    _secondsLeft = widget.durationSeconds;
    // Countdown timer ONLY starts when recipient opens this viewer!
    if (widget.durationSeconds > 0) {
      _startCountdown();
    }
    if (widget.isVideo) {
      _initVideo();
    }
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        t.cancel();
        Navigator.of(context).pop();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _initVideo() async {
    final uri = Uri.tryParse(widget.mediaUrl);
    if (uri == null) return;
    try {
      final c = VideoPlayerController.networkUrl(uri);
      _videoCtrl = c;
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.setLooping(false);
      c.addListener(() {
        // Auto-close when 1x video finishes playing
        if (c.value.isInitialized &&
            c.value.position >= c.value.duration &&
            !c.value.isPlaying &&
            mounted) {
          Navigator.of(context).pop();
        }
      });
      await c.play();
      if (mounted) setState(() => _initialized = true);
    } catch (e) {
      debugPrint('[ViewOnceMediaViewer] video error: $e');
    }
  }

  @override
  void dispose() {
    unawaited(ZevSecurityScreenService.disableSecureScreen());
    _countdownTimer?.cancel();
    _videoCtrl?.pause();
    _videoCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasTimer = widget.durationSeconds > 0;
    final totalDuration = hasTimer ? widget.durationSeconds : 1;
    final progress = hasTimer ? (_secondsLeft / totalDuration).clamp(0.0, 1.0) : 1.0;

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              // Media Viewer with Anti-Leak Watermark
              Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    widget.isVideo
                        ? (_initialized && _videoCtrl != null
                            ? AspectRatio(
                                aspectRatio: _videoCtrl!.value.aspectRatio,
                                child: VideoPlayer(_videoCtrl!),
                              )
                            : const CircularProgressIndicator(
                                color: Color(0xFF38BDF8),
                              ))
                        : InteractiveViewer(
                            maxScale: 3.5,
                            child: CachedNetworkImage(
                              imageUrl: widget.mediaUrl,
                              fit: BoxFit.contain,
                              placeholder: (_, _) => const Center(
                                child: CircularProgressIndicator(
                                  color: Color(0xFF38BDF8),
                                ),
                              ),
                              errorWidget: (_, _, _) => const Icon(
                                Icons.broken_image_rounded,
                                color: Colors.white54,
                                size: 48,
                              ),
                            ),
                          ),

                    // Diagonal Security Watermark against recording
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Transform.rotate(
                            angle: -0.45,
                            child: Text(
                              'ZEV CONFIDENTIAL • VIEW-ONCE\nSCREENSHOT PROTECTED',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 4,
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Top Bar with Timer or 1x Badge and Close Button
              Positioned(
                top: 10,
                left: 14,
                right: 14,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.5),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0284C7).withValues(alpha: 0.2),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: hasTimer
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      CircularProgressIndicator(
                                        value: progress,
                                        strokeWidth: 2.5,
                                        backgroundColor: Colors.white24,
                                        color: const Color(0xFF38BDF8),
                                      ),
                                      Text(
                                        '$_secondsLeft',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 9),
                                const Text(
                                  'View-Once Media',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.replay_rounded,
                                  color: Color(0xFF38BDF8),
                                  size: 16,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '1x Single View',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 48), // Balance close button
                  ],
                ),
              ),

              // Bottom Vanishing Notice
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_rounded,
                          color: Color(0xFF38BDF8),
                          size: 15,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          hasTimer
                              ? 'Self-destructs and dissolves when timer ends'
                              : 'Self-destructs and dissolves once closed',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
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
    );
  }
}
