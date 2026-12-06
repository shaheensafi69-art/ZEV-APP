import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/zev_theme.dart';

/// Interactive modal sheet allowing user to choose both Date and Time in a unified, intuitive interface.
class ZevCustomDateTimePickerSheet extends StatefulWidget {
  final DateTime initialDateTime;
  final ValueChanged<DateTime> onConfirmed;

  const ZevCustomDateTimePickerSheet({
    super.key,
    required this.initialDateTime,
    required this.onConfirmed,
  });

  static Future<void> show(
    BuildContext context, {
    DateTime? initialDateTime,
    required ValueChanged<DateTime> onConfirmed,
  }) {
    final now = DateTime.now();
    final defaultInit = (initialDateTime != null && initialDateTime.isAfter(now))
        ? initialDateTime
        : now.add(const Duration(hours: 1));

    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      isScrollControlled: true,
      builder: (ctx) => ZevCustomDateTimePickerSheet(
        initialDateTime: defaultInit,
        onConfirmed: onConfirmed,
      ),
    );
  }

  @override
  State<ZevCustomDateTimePickerSheet> createState() =>
      _ZevCustomDateTimePickerSheetState();
}

class _ZevCustomDateTimePickerSheetState
    extends State<ZevCustomDateTimePickerSheet> {
  late DateTime _selectedDate;
  late int _selectedHour; // 1-12
  late int _selectedMinute; // 0-59
  late bool _isPm;

  @override
  void initState() {
    super.initState();
    final init = widget.initialDateTime;
    _selectedDate = DateTime(init.year, init.month, init.day);

    int h = init.hour;
    _isPm = h >= 12;
    int h12 = h % 12;
    _selectedHour = h12 == 0 ? 12 : h12;
    _selectedMinute = (init.minute ~/ 5) * 5; // rounded to 5 min default
    if (_selectedMinute >= 60) _selectedMinute = 55;
  }

  DateTime get _effectiveDateTime {
    int hour24 = _selectedHour % 12;
    if (_isPm) hour24 += 12;
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      hour24,
      _selectedMinute,
    );
  }

  String _formatPreview(DateTime dt) {
    final now = DateTime.now();
    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final tomorrow = now.add(const Duration(days: 1));
    final isTomorrow = dt.year == tomorrow.year && dt.month == tomorrow.month && dt.day == tomorrow.day;

    final timeStr = DateFormat('hh:mm a').format(dt);
    if (isToday) return 'Today at $timeStr';
    if (isTomorrow) return 'Tomorrow at $timeStr';
    return '${DateFormat('EEE, MMM d').format(dt)} at $timeStr';
  }

  String _relativeTime(DateTime dt) {
    final diff = dt.difference(DateTime.now());
    if (diff.isNegative) return 'Time is in the past';
    if (diff.inMinutes < 60) return 'In ${diff.inMinutes} min';
    final hours = diff.inHours;
    final mins = diff.inMinutes % 60;
    if (mins == 0) return 'In $hours hr';
    return 'In $hours hr $mins min';
  }

  void _pickCalendarDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(now) ? now : _selectedDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: isDark
              ? ThemeData.dark().copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: Color(0xFF6366F1),
                    onPrimary: Colors.white,
                    surface: Color(0xFF1E293B),
                    onSurface: Colors.white,
                  ),
                )
              : ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: Color(0xFF6366F1),
                    onPrimary: Colors.white,
                    surface: Colors.white,
                    onSurface: ZevColors.deepNavy,
                  ),
                ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effective = _effectiveDateTime;
    final isFuture = effective.isAfter(DateTime.now().add(const Duration(seconds: 30)));

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final dayAfter = today.add(const Duration(days: 2));

    final isSelectedToday = _selectedDate == today;
    final isSelectedTomorrow = _selectedDate == tomorrow;
    final isSelectedDayAfter = _selectedDate == dayAfter;
    final isCustomDate = !isSelectedToday && !isSelectedTomorrow && !isSelectedDayAfter;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).padding.bottom + 20,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.98),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
            ),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.22)
                          : Colors.black.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Header
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.access_time_filled_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Schedule Message',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                            ),
                          ),
                          Text(
                            'Choose exact delivery date and time',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22),
                      color: isDark ? Colors.white70 : Colors.black54,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Live Preview Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                          : [const Color(0xFFEEF2FF), const Color(0xFFF8FAFC)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_send_rounded,
                        color: isFuture
                            ? const Color(0xFF6366F1)
                            : ZevColors.errorRed,
                        size: 26,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatPreview(effective),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : ZevColors.deepNavy,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _relativeTime(effective),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isFuture
                                    ? const Color(0xFF10B981)
                                    : ZevColors.errorRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Date Section Header
                Text(
                  'DELIVERY DATE',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 10),

                // Date Quick Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildDateChip(
                        label: 'Today',
                        isSelected: isSelectedToday,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedDate = today);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildDateChip(
                        label: 'Tomorrow',
                        isSelected: isSelectedTomorrow,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedDate = tomorrow);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildDateChip(
                        label: DateFormat('EEE, MMM d').format(dayAfter),
                        isSelected: isSelectedDayAfter,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedDate = dayAfter);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildDateChip(
                        label: isCustomDate
                            ? DateFormat('MMM d, yyyy').format(_selectedDate)
                            : '📅 Calendar...',
                        isSelected: isCustomDate,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _pickCalendarDate();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Time Section Header
                Text(
                  'DELIVERY TIME',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 12),

                // Unified Time Selector Row
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Hour Selector
                      _buildNumberPicker(
                        label: 'HOUR',
                        value: _selectedHour,
                        minValue: 1,
                        maxValue: 12,
                        step: 1,
                        padZero: false,
                        onChanged: (val) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedHour = val);
                        },
                      ),

                      Text(
                        ':',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white70 : ZevColors.deepNavy,
                        ),
                      ),

                      // Minute Selector
                      _buildNumberPicker(
                        label: 'MINUTE',
                        value: _selectedMinute,
                        minValue: 0,
                        maxValue: 55,
                        step: 5,
                        padZero: true,
                        onChanged: (val) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedMinute = val);
                        },
                      ),

                      const SizedBox(width: 8),

                      // AM / PM Toggle
                      Column(
                        children: [
                          _buildAmPmButton('AM', !_isPm),
                          const SizedBox(height: 6),
                          _buildAmPmButton('PM', _isPm),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Quick Time Presets
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildTimePresetChip('Morning 09:00 AM', 9, 0, false),
                    _buildTimePresetChip('Afternoon 02:00 PM', 2, 0, true),
                    _buildTimePresetChip('Evening 07:00 PM', 7, 0, true),
                    _buildTimePresetChip('Night 10:00 PM', 10, 0, true),
                  ],
                ),
                const SizedBox(height: 24),

                // Confirm Button
                ElevatedButton(
                  onPressed: !isFuture
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          Navigator.pop(context);
                          widget.onConfirmed(effective);
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    disabledBackgroundColor: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFCBD5E1),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        isFuture ? 'Confirm Schedule' : 'Pick a Future Time',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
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

  Widget _buildDateChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF6366F1)
              : (isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF6366F1)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected
                ? Colors.white
                : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildNumberPicker({
    required String label,
    required int value,
    required int minValue,
    required int maxValue,
    required int step,
    required bool padZero,
    required ValueChanged<int> onChanged,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayStr = padZero ? value.toString().padLeft(2, '0') : '$value';

    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Minus
            IconButton(
              icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
              color: const Color(0xFF6366F1),
              onPressed: () {
                int next = value - step;
                if (next < minValue) next = maxValue;
                onChanged(next);
              },
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                ),
              ),
              child: Text(
                displayStr,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : ZevColors.deepNavy,
                ),
              ),
            ),
            // Plus
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              color: const Color(0xFF6366F1),
              onPressed: () {
                int next = value + step;
                if (next > maxValue) next = minValue;
                onChanged(next);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAmPmButton(String label, bool isSelected) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _isPm = label == 'PM');
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF94A3B8),
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: isSelected ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }

  Widget _buildTimePresetChip(String label, int h, int m, bool pm) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedHour = h;
          _selectedMinute = m;
          _isPm = pm;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}
