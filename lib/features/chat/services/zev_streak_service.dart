import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Representation of a single chat thread's Streak metrics.
class ZevStreakInfo {
  final String threadKey;
  final int count;
  final DateTime? lastInteractionAt;
  final DateTime? brokenAt;
  final int restoreChancesRemaining; // Max 3
  final bool isBroken;
  final bool canRestore;
  final bool isExpiringSoon;
  final Duration? remainingTimeBeforeExpire;
  final Duration? remainingTimeBeforeGraceLoss;

  const ZevStreakInfo({
    required this.threadKey,
    required this.count,
    this.lastInteractionAt,
    this.brokenAt,
    this.restoreChancesRemaining = 3,
    this.isBroken = false,
    this.canRestore = false,
    this.isExpiringSoon = false,
    this.remainingTimeBeforeExpire,
    this.remainingTimeBeforeGraceLoss,
  });

  /// Whether streak is unlocked (requires at least 3 consecutive days of messaging)
  bool get isUnlocked => count >= 3;

  /// Whether streak is currently active and shining (3 or more days and not broken)
  bool get isActive => count >= 3 && !isBroken;

  /// Human-friendly display text
  String get displayBadgeText {
    if (isBroken && canRestore && isUnlocked) {
      return '⏳ Restore ($restoreChancesRemaining/3)';
    }
    if (isBroken && isUnlocked) {
      return '💔 Lost';
    }
    if (isActive) {
      return isExpiringSoon ? '⏳ $count' : '🔥 $count';
    }
    return '';
  }

  Map<String, dynamic> toJson() => {
        'threadKey': threadKey,
        'count': count,
        'lastInteractionAt': lastInteractionAt?.toIso8601String(),
        'brokenAt': brokenAt?.toIso8601String(),
        'restoreChancesRemaining': restoreChancesRemaining,
      };

  factory ZevStreakInfo.fromJson(Map<String, dynamic> json) {
    return ZevStreakInfo(
      threadKey: (json['threadKey'] ?? '').toString(),
      count: (json['count'] as num?)?.toInt() ?? 0,
      lastInteractionAt: json['lastInteractionAt'] != null
          ? DateTime.tryParse(json['lastInteractionAt'].toString())
          : null,
      brokenAt: json['brokenAt'] != null
          ? DateTime.tryParse(json['brokenAt'].toString())
          : null,
      restoreChancesRemaining:
          (json['restoreChancesRemaining'] as num?)?.toInt() ?? 3,
    );
  }
}

/// Professional Streak Accounting Service for ZEV Chat.
/// Manages continuous chat streaks, 24-hour grace periods, and strict 3-chance restore limit.
class ZevStreakService {
  ZevStreakService._();
  static final ZevStreakService instance = ZevStreakService._();

  static const String _prefPrefix = 'zev_chat_streak_';
  final Map<String, ZevStreakInfo> _cache = {};
  final _streakUpdateController =
      StreamController<ZevStreakInfo>.broadcast();

  Stream<ZevStreakInfo> get onStreakUpdated =>
      _streakUpdateController.stream;

  /// Synchronously retrieve cached streak metrics, or return default and trigger background cache warm up.
  ZevStreakInfo getStreakSync(String threadKey) {
    if (threadKey.isEmpty) {
      return const ZevStreakInfo(threadKey: '', count: 0);
    }
    if (_cache.containsKey(threadKey)) {
      final evaluated = _evaluateStatus(_cache[threadKey]!);
      _cache[threadKey] = evaluated;
      return evaluated;
    }
    unawaited(getStreak(threadKey));
    return ZevStreakInfo(threadKey: threadKey, count: 0);
  }

  /// Retrieve streak metrics for a specific conversation key.
  Future<ZevStreakInfo> getStreak(String threadKey) async {
    if (threadKey.isEmpty) {
      return const ZevStreakInfo(threadKey: '', count: 0);
    }
    if (_cache.containsKey(threadKey)) {
      final evaluated = _evaluateStatus(_cache[threadKey]!);
      _cache[threadKey] = evaluated;
      return evaluated;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefPrefix$threadKey');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final parsed = ZevStreakInfo.fromJson(decoded);
        final evaluated = _evaluateStatus(parsed);
        _cache[threadKey] = evaluated;
        return evaluated;
      }
    } catch (e) {
      debugPrint('[ZevStreakService] Error reading streak: $e');
    }

    // Default initial state (no streak yet, 3 restore chances ready)
    final fresh = ZevStreakInfo(
      threadKey: threadKey,
      count: 0,
      restoreChancesRemaining: 3,
    );
    _cache[threadKey] = fresh;
    return fresh;
  }

  /// Record an incoming or outgoing message interaction to keep or increment streak.
  Future<ZevStreakInfo> recordInteraction(String threadKey) async {
    if (threadKey.isEmpty) {
      return const ZevStreakInfo(threadKey: '', count: 0);
    }

    final current = await getStreak(threadKey);
    final now = DateTime.now().toUtc();

    int nextCount = current.count;
    DateTime? nextBrokenAt = current.brokenAt;
    int nextChances = current.restoreChancesRemaining;

    if (current.isBroken) {
      // If broken, standard message does NOT restore without using restore button,
      // UNLESS grace period fully passed, which starts a brand new streak from day 1.
      if (!current.canRestore) {
        nextCount = 1;
        nextBrokenAt = null;
        nextChances = 3; // Reset chances for new streak cycle
      }
    } else if (current.lastInteractionAt == null || current.count == 0) {
      // Day 1
      nextCount = 1;
      nextBrokenAt = null;
    } else {
      final diff = now.difference(current.lastInteractionAt!);
      if (diff.inHours >= 12 && diff.inHours <= 36) {
        // Next consecutive day interaction -> streak increment!
        nextCount = current.count + 1;
        nextBrokenAt = null;
      } else if (diff.inHours < 12) {
        // Same day interaction -> preserve streak, just update timestamp
        nextCount = current.count;
        nextBrokenAt = null;
      } else {
        // Was past 36h, let evaluation handle break
      }
    }

    final updated = ZevStreakInfo(
      threadKey: threadKey,
      count: nextCount,
      lastInteractionAt: now,
      brokenAt: nextBrokenAt,
      restoreChancesRemaining: nextChances,
    );

    final finalEvaluated = _evaluateStatus(updated);
    await _saveStreak(finalEvaluated);
    return finalEvaluated;
  }

  /// Restore a broken streak within the 24-hour grace window using 1 of 3 chances.
  Future<bool> restoreStreak(String threadKey) async {
    final current = await getStreak(threadKey);
    if (!current.canRestore || current.restoreChancesRemaining <= 0) {
      return false;
    }

    final now = DateTime.now().toUtc();
    final updated = ZevStreakInfo(
      threadKey: threadKey,
      count: current.count, // Keep existing streak intact!
      lastInteractionAt: now,
      brokenAt: null, // Unbroken!
      restoreChancesRemaining: current.restoreChancesRemaining - 1, // Deduct 1 chance
    );

    final evaluated = _evaluateStatus(updated);
    await _saveStreak(evaluated);
    return true;
  }

  /// Helper to strictly evaluate expiration and grace periods based on wall-clock time.
  ZevStreakInfo _evaluateStatus(ZevStreakInfo info) {
    if (info.count == 0 || info.lastInteractionAt == null) {
      return info;
    }

    final now = DateTime.now().toUtc();
    final diff = now.difference(info.lastInteractionAt!);

    // If streak has not unlocked yet (under 3 days):
    if (info.count < 3) {
      if (diff.inHours > 36) {
        // Missed consecutive window before reaching 3-day threshold; resets progress
        return ZevStreakInfo(
          threadKey: info.threadKey,
          count: 0,
          lastInteractionAt: null,
          brokenAt: null,
          restoreChancesRemaining: 3,
          isBroken: false,
          canRestore: false,
          isExpiringSoon: false,
        );
      }
      return ZevStreakInfo(
        threadKey: info.threadKey,
        count: info.count,
        lastInteractionAt: info.lastInteractionAt,
        brokenAt: null,
        restoreChancesRemaining: 3,
        isBroken: false,
        canRestore: false,
        isExpiringSoon: false,
      );
    }

    // If streak was already marked broken:
    if (info.brokenAt != null) {
      final graceDiff = now.difference(info.brokenAt!);
      if (graceDiff.inHours >= 24) {
        // 24-hour grace period EXPIRED!
        // According to user rule: "اگر ۲۴ ساعت هم نیامد اون چانس هایش هم با استریک از دست بره"
        return ZevStreakInfo(
          threadKey: info.threadKey,
          count: 0,
          lastInteractionAt: null,
          brokenAt: null,
          restoreChancesRemaining: 0, // All chances lost with streak
          isBroken: true,
          canRestore: false,
        );
      } else {
        // Still inside 24-hour grace window
        final timeLeft = Duration(hours: 24) - graceDiff;
        final canRes = info.restoreChancesRemaining > 0;
        return ZevStreakInfo(
          threadKey: info.threadKey,
          count: info.count,
          lastInteractionAt: info.lastInteractionAt,
          brokenAt: info.brokenAt,
          restoreChancesRemaining: info.restoreChancesRemaining,
          isBroken: true,
          canRestore: canRes,
          remainingTimeBeforeGraceLoss: timeLeft,
        );
      }
    }

    // Normal evaluation based on last interaction:
    // Window is 24h + 12h leeway = 36h from last interaction.
    if (diff.inHours > 36) {
      // Streak just broke!
      final brokenTime = info.lastInteractionAt!.add(const Duration(hours: 36));
      final gracePassed = now.difference(brokenTime);
      if (gracePassed.inHours >= 24) {
        // Both streak and grace expired
        return ZevStreakInfo(
          threadKey: info.threadKey,
          count: 0,
          lastInteractionAt: null,
          brokenAt: null,
          restoreChancesRemaining: 0,
          isBroken: true,
          canRestore: false,
        );
      } else {
        // Within 24-hour grace window
        final timeLeft = const Duration(hours: 24) - gracePassed;
        final canRes = info.restoreChancesRemaining > 0;
        return ZevStreakInfo(
          threadKey: info.threadKey,
          count: info.count,
          lastInteractionAt: info.lastInteractionAt,
          brokenAt: brokenTime,
          restoreChancesRemaining: info.restoreChancesRemaining,
          isBroken: true,
          canRestore: canRes,
          remainingTimeBeforeGraceLoss: timeLeft,
        );
      }
    } else if (diff.inHours >= 24) {
      // In danger of breaking in (36 - diff.inHours) hours
      final timeLeft = const Duration(hours: 36) - diff;
      return ZevStreakInfo(
        threadKey: info.threadKey,
        count: info.count,
        lastInteractionAt: info.lastInteractionAt,
        brokenAt: null,
        restoreChancesRemaining: info.restoreChancesRemaining,
        isBroken: false,
        canRestore: false,
        isExpiringSoon: true,
        remainingTimeBeforeExpire: timeLeft,
      );
    } else {
      // Completely healthy active streak
      return ZevStreakInfo(
        threadKey: info.threadKey,
        count: info.count,
        lastInteractionAt: info.lastInteractionAt,
        brokenAt: null,
        restoreChancesRemaining: info.restoreChancesRemaining,
        isBroken: false,
        canRestore: false,
        isExpiringSoon: false,
      );
    }
  }

  Future<void> _saveStreak(ZevStreakInfo info) async {
    _cache[info.threadKey] = info;
    _streakUpdateController.add(info);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_prefPrefix${info.threadKey}',
        jsonEncode(info.toJson()),
      );
    } catch (e) {
      debugPrint('[ZevStreakService] Error writing streak: $e');
    }
  }
}
