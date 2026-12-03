import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/zev_theme.dart';

/// Modal bottom sheet allowing user to choose between Send Now, Silent Send, or Scheduling a message.
class ZevSchedulePickerSheet extends StatelessWidget {
  final VoidCallback onSendNow;
  final VoidCallback onSendSilently;
  final ValueChanged<DateTime> onSchedule;

  const ZevSchedulePickerSheet({
    super.key,
    required this.onSendNow,
    required this.onSendSilently,
    required this.onSchedule,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onSendNow,
    required VoidCallback onSendSilently,
    required ValueChanged<DateTime> onSchedule,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      isScrollControlled: true,
      builder: (ctx) => ZevSchedulePickerSheet(
        onSendNow: onSendNow,
        onSendSilently: onSendSilently,
        onSchedule: onSchedule,
      ),
    );
  }

  void _pickCustomDateTime(BuildContext context) async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(minutes: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate == null || !context.mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))),
    );
    if (pickedTime == null || !context.mounted) return;

    final scheduled = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    if (scheduled.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Scheduled time must be in the future.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Navigator.pop(context);
    onSchedule(scheduled);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.94)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.9),
              width: 1.5,
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Pull handle
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.25)
                        : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 16),

                // Title
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: ZevColors.brandGradient,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Message Dispatch Options',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : ZevColors.deepNavy,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Option 1: Send Now
                _buildOptionTile(
                  context,
                  icon: Icons.flash_on_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Send Now',
                  subtitle: 'Deliver instantly to the recipient',
                  onTap: () {
                    Navigator.pop(context);
                    onSendNow();
                  },
                ),
                const SizedBox(height: 8),

                // Option 2: Send Without Sound
                _buildOptionTile(
                  context,
                  icon: Icons.notifications_off_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: 'Send Without Sound (Silent)',
                  subtitle: 'Delivers without ringing or vibrating recipient device',
                  onTap: () {
                    Navigator.pop(context);
                    onSendSilently();
                  },
                ),
                const SizedBox(height: 8),

                // Option 3: Schedule Presets
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.55)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 19,
                            color: const Color(0xFF8B5CF6),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Schedule Message',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildPresetChip(
                            context,
                            label: '+15 Min',
                            onTap: () {
                              Navigator.pop(context);
                              onSchedule(now.add(const Duration(minutes: 15)));
                            },
                          ),
                          _buildPresetChip(
                            context,
                            label: '+1 Hour',
                            onTap: () {
                              Navigator.pop(context);
                              onSchedule(now.add(const Duration(hours: 1)));
                            },
                          ),
                          _buildPresetChip(
                            context,
                            label: '+3 Hours',
                            onTap: () {
                              Navigator.pop(context);
                              onSchedule(now.add(const Duration(hours: 3)));
                            },
                          ),
                          _buildPresetChip(
                            context,
                            label: 'Tomorrow 9:00 AM',
                            onTap: () {
                              Navigator.pop(context);
                              final tomorrow = now.add(const Duration(days: 1));
                              onSchedule(DateTime(
                                tomorrow.year,
                                tomorrow.month,
                                tomorrow.day,
                                9,
                                0,
                              ));
                            },
                          ),
                          _buildPresetChip(
                            context,
                            label: '📅 Custom Time...',
                            isPrimary: true,
                            onTap: () => _pickCustomDateTime(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : ZevColors.deepNavy,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : ZevColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isDark ? Colors.white38 : ZevColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPresetChip(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: isPrimary
                ? (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                    .withValues(alpha: 0.16)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isPrimary
                  ? (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                      .withValues(alpha: 0.5)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : const Color(0xFFCBD5E1)),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isPrimary
                  ? (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                  : (isDark ? Colors.white : ZevColors.deepNavy),
            ),
          ),
        ),
      ),
    );
  }
}
