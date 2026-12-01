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

  Widget _buildStepNode(int day, String label, bool isDone) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDone ? const Color(0xFFFF7A00) : const Color(0xFFF1F5F9),
            border: Border.all(
              color: isDone ? const Color(0xFFFF5252) : const Color(0xFFCBD5E1),
              width: 1.5,
            ),
          ),
          child: Center(
            child: isDone
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                : Text(
                    '$day',
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: isDone ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
            fontSize: 11,
            fontWeight: isDone ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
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
            color: Colors.white.withValues(alpha: 0.98),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: const Color(0xFFE2E8F0),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pill bar
              Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 22),

              // Animated Fire Graphic
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFFF5252).withValues(alpha: 0.16),
                      const Color(0xFFFF9100).withValues(alpha: 0.22),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: const Color(0xFFFF7A00).withValues(alpha: 0.45),
                    width: 2.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF5722).withValues(alpha: 0.22),
                      blurRadius: 22,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    _info?.isBroken == true
                        ? '⏳'
                        : (_info?.isActive == true ? '🔥' : '✨'),
                    style: const TextStyle(fontSize: 40),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Streak Count Title
              Text(
                _isLoading
                    ? 'Loading Streak...'
                    : (_info?.isActive == true
                        ? '${_info?.count ?? 0} Day Streak!'
                        : (_info?.canRestore == true
                            ? 'Streak Paused'
                            : '${_info?.count ?? 0} / 3 Days to Streak!')),
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _info?.isActive == true
                    ? 'Chat streak with ${widget.peerName}'
                    : (_info?.canRestore == true
                        ? 'Restore your ${_info?.count} day streak before time runs out'
                        : 'Chat for ${3 - (_info?.count ?? 0)} more consecutive day${(3 - (_info?.count ?? 0)) > 1 ? 's' : ''} to ignite your 🔥 Streak!'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),

              // Stepper for unlocking streak (Day 1 -> Day 2 -> Day 3)
              if (_info != null && !_info!.isActive && !_info!.canRestore) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStepNode(1, 'Day 1', (_info?.count ?? 0) >= 1),
                      Container(
                        width: 28,
                        height: 2,
                        color: (_info?.count ?? 0) >= 2
                            ? const Color(0xFFFF7A00)
                            : const Color(0xFFCBD5E1),
                      ),
                      _buildStepNode(2, 'Day 2', (_info?.count ?? 0) >= 2),
                      Container(
                        width: 28,
                        height: 2,
                        color: (_info?.count ?? 0) >= 3
                            ? const Color(0xFFFF7A00)
                            : const Color(0xFFCBD5E1),
                      ),
                      _buildStepNode(3, 'Streak 🔥', (_info?.count ?? 0) >= 3),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Restore Chances Capsule (Max 3 chances)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEF3C7),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.shield_rounded,
                        color: Color(0xFFD97706),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Restore Chances Remaining',
                            style: TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Max 3 restores lifetime. Miss 24h & chances burn away!',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 11,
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
                            color: active ? const Color(0xFFF59E0B) : const Color(0xFFCBD5E1),
                            size: 20,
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
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFECACA),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, color: Color(0xFFDC2626), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _info?.remainingTimeBeforeGraceLoss != null
                              ? 'Streak lost! You have ${_info!.remainingTimeBeforeGraceLoss!.inHours}h ${_info!.remainingTimeBeforeGraceLoss!.inMinutes % 60}m left to restore it before chances are gone!'
                              : 'Streak lost! Restore it within 24 hours!',
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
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
                        : const Icon(Icons.local_fire_department_rounded, color: Colors.white),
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
                      backgroundColor: const Color(0xFFFF5722),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 2,
                      shadowColor: const Color(0xFFFF5722).withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ] else if (_info?.isExpiringSoon == true) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hourglass_bottom_rounded,
                        color: Color(0xFFD97706),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Streak in danger! Send a message today to keep it active.',
                          style: const TextStyle(
                            color: Color(0xFFB45309),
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
                _info?.isActive == true
                    ? 'Send a message every 24 hours to keep your streak glowing!'
                    : 'Chat for 3 consecutive days to ignite and unlock your streak!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
