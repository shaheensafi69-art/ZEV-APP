import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/zev_streak_service.dart';

class ZevStreakSheet extends StatefulWidget {
  final String threadKey;
  final String peerName;
  final String peerAvatar;

  const ZevStreakSheet({
    super.key,
    required this.threadKey,
    required this.peerName,
    this.peerAvatar = '',
  });

  static Future<void> show(
    BuildContext context, {
    required String threadKey,
    required String peerName,
    String peerAvatar = '',
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ZevStreakSheet(
        threadKey: threadKey,
        peerName: peerName,
        peerAvatar: peerAvatar,
      ),
    );
  }

  @override
  State<ZevStreakSheet> createState() => _ZevStreakSheetState();
}

class _ZevStreakSheetState extends State<ZevStreakSheet> {
  ZevStreakInfo? _info;
  bool _isLoading = true;
  bool _isRestoring = false;

  @override
  void initState() {
    super.initState();
    _loadStreak();
  }

  Future<void> _loadStreak() async {
    final res = await ZevStreakService.instance.getStreak(widget.threadKey);
    if (mounted) {
      setState(() {
        _info = res;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleRestore() async {
    if (_info == null || !_info!.canRestore || _isRestoring) return;
    HapticFeedback.heavyImpact();
    setState(() => _isRestoring = true);

    final success = await ZevStreakService.instance.restoreStreak(widget.threadKey);
    if (mounted) {
      setState(() => _isRestoring = false);
      if (success) {
        final messenger = ScaffoldMessenger.of(context);
        await _loadStreak();
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: const [
                Icon(Icons.local_fire_department_rounded, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  'Streak Restored! Keep the fire burning! 🔥',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.88),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.15),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pill bar
              Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 22),

              // Animated Fire Graphic
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFFF5252).withValues(alpha: 0.25),
                      const Color(0xFFFF7A00).withValues(alpha: 0.15),
                    ],
                  ),
                  border: Border.all(
                    color: const Color(0xFFFF7A00).withValues(alpha: 0.4),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF5252).withValues(alpha: 0.35),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    _info?.isBroken == true ? '⏳' : '🔥',
                    style: const TextStyle(fontSize: 42),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Streak Count Title
              Text(
                _isLoading
                    ? 'Loading Streak...'
                    : '${_info?.count ?? 0} Day Streak!',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Chat streak with ${widget.peerName}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),

              // Restore Chances Capsule (Max 3 chances)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.shield_rounded, color: Color(0xFFFFD600), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Restore Chances Remaining',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Max 3 restores lifetime. Miss 24h & chances burn away!',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: List.generate(3, (idx) {
                        final active = idx < (_info?.restoreChancesRemaining ?? 3);
                        return Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(
                            active ? Icons.stars_rounded : Icons.star_border_rounded,
                            color: active ? const Color(0xFFFFD600) : Colors.white24,
                            size: 18,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Grace Period / Expiring Alert
              if (_info?.canRestore == true) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF2D55).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFF2D55).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, color: Color(0xFFFF2D55), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _info?.remainingTimeBeforeGraceLoss != null
                              ? 'Streak lost! You have ${_info!.remainingTimeBeforeGraceLoss!.inHours}h ${_info!.remainingTimeBeforeGraceLoss!.inMinutes % 60}m left to restore it before chances are gone!'
                              : 'Streak lost! Restore it within 24 hours!',
                          style: const TextStyle(
                            color: Color(0xFFFF2D55),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isRestoring ? null : _handleRestore,
                    icon: _isRestoring
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, color: Colors.white),
                    label: Text(
                      _isRestoring
                          ? 'Restoring...'
                          : 'Restore Streak (Uses 1 Chance)',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF7A00),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 4,
                    ),
                  ),
                ),
              ] else if (_info?.isExpiringSoon == true) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFB800).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFFB800).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_bottom_rounded,
                          color: Color(0xFFFFB800), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Streak in danger! Send a message today to keep it active.',
                          style: const TextStyle(
                            color: Color(0xFFFFB800),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              // Motivational footer
              Text(
                'Send a message every 24 hours to keep your streak glowing!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.4),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
