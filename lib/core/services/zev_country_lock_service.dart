import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'zev_country_detector_service.dart';

/// Represents a user's bound country standing and 60-day auto-switch progress.
class CountryStanding {
  final String boundCountry;
  final String detectedCountry;
  final int streakDays;
  final int daysRemaining;
  final bool isAbroad;
  final String statusAction;
  final DateTime? lastChecked;

  const CountryStanding({
    required this.boundCountry,
    required this.detectedCountry,
    required this.streakDays,
    required this.daysRemaining,
    required this.isAbroad,
    required this.statusAction,
    this.lastChecked,
  });

  factory CountryStanding.fromJson(Map<String, dynamic> json) {
    final bound = (json['country'] ?? json['bound_country'] ?? '').toString();
    final detected = (json['detected_country'] ?? '').toString();
    final streak = int.tryParse(json['streak_days']?.toString() ?? '0') ?? 0;
    final daysLeft = json['days_left'] != null
        ? int.tryParse(json['days_left'].toString()) ?? (60 - streak).clamp(0, 60)
        : (60 - streak).clamp(0, 60);
    final action = (json['action'] ?? 'in_bound_country').toString();
    final isAbroad = bound.isNotEmpty &&
        detected.isNotEmpty &&
        bound.trim().toLowerCase() != detected.trim().toLowerCase();

    return CountryStanding(
      boundCountry: bound,
      detectedCountry: detected,
      streakDays: streak,
      daysRemaining: daysLeft,
      isAbroad: isAbroad,
      statusAction: action,
      lastChecked: DateTime.now(),
    );
  }
}

/// Represents a country change appeal filed by the user.
class CountryAppealItem {
  final String id;
  final String currentCountry;
  final String requestedCountry;
  final String reason;
  final String? explanation;
  final String? documentUrl;
  final String status; // 'pending' | 'under_review' | 'approved' | 'rejected'
  final String? adminResponse;
  final DateTime createdAt;

  const CountryAppealItem({
    required this.id,
    required this.currentCountry,
    required this.requestedCountry,
    required this.reason,
    this.explanation,
    this.documentUrl,
    required this.status,
    this.adminResponse,
    required this.createdAt,
  });

  factory CountryAppealItem.fromJson(Map<String, dynamic> json) {
    return CountryAppealItem(
      id: json['id']?.toString() ?? '',
      currentCountry: json['current_country']?.toString() ?? '',
      requestedCountry: json['requested_country']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '',
      explanation: json['explanation']?.toString(),
      documentUrl: json['document_url']?.toString(),
      status: json['status']?.toString() ?? 'pending',
      adminResponse: json['admin_response']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  bool get isPending => status == 'pending' || status == 'under_review';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}

/// Core service governing account country lock, IP detection verification,
/// 60-day auto-switch streak tracking, and Country Change Appeals.
class ZevCountryLockService {
  static final ZevCountryLockService instance = ZevCountryLockService._();
  ZevCountryLockService._();

  final SupabaseClient _supabase = Supabase.instance.client;
  final ValueNotifier<CountryStanding?> standingNotifier = ValueNotifier(null);
  
  DateTime? _lastSyncTime;
  bool _isSyncing = false;

  /// Initializes the service and restores cached country standing.
  Future<void> init() async {
    await _loadCachedStanding();
    _supabase.auth.onAuthStateChange.listen((data) {
      if (data.session != null) {
        unawaited(syncPresence());
      } else {
        standingNotifier.value = null;
      }
    });
  }

  /// Synchronizes device IP location with Supabase backend to maintain
  /// the 60-day continuous presence streak or trigger automatic account migration.
  Future<CountryStanding?> syncPresence({bool force = false}) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return null;

    final now = DateTime.now();
    if (!force && _lastSyncTime != null && now.difference(_lastSyncTime!).inMinutes < 15) {
      return standingNotifier.value;
    }

    if (_isSyncing) return standingNotifier.value;
    _isSyncing = true;

    try {
      // 1. Detect location via multi-tier IP service
      final detected = await ZevCountryDetectorService.instance.detectLocation(forceRefresh: force);
      final countryName = detected.country.name.trim();

      if (countryName.isEmpty) {
        _isSyncing = false;
        return standingNotifier.value;
      }

      // 2. Call backend RPC to evaluate 60-day streak or auto-switch
      final res = await _supabase.rpc(
        'update_country_presence_streak',
        params: {'p_detected_country': countryName},
      );

      if (res is Map) {
        final data = Map<String, dynamic>.from(res);
        if (data['success'] == true) {
          final standing = CountryStanding.fromJson(data);
          standingNotifier.value = standing;
          _lastSyncTime = now;
          await _saveCachedStanding(standing);
          return standing;
        }
      }
    } catch (e) {
      debugPrint('[ZevCountryLockService] syncPresence error: $e');
    } finally {
      _isSyncing = false;
    }

    return standingNotifier.value;
  }

  /// Submits a formal Country Change Appeal to ZEV Admin Moderation.
  Future<Map<String, dynamic>> submitAppeal({
    required String requestedCountry,
    required String reason,
    String? explanation,
    String? documentUrl,
  }) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) {
      return {'success': false, 'error': 'Please sign in to submit an appeal.'};
    }

    final reqCountry = requestedCountry.trim();
    final cleanReason = reason.trim();
    if (reqCountry.isEmpty) {
      return {'success': false, 'error': 'Please select a destination country.'};
    }
    if (cleanReason.length < 10) {
      return {'success': false, 'error': 'Please explain your reason in at least 10 characters.'};
    }

    try {
      final res = await _supabase.rpc(
        'submit_country_appeal',
        params: {
          'p_requested_country': reqCountry,
          'p_reason': cleanReason,
          'p_explanation': explanation?.trim(),
          'p_document_url': documentUrl?.trim(),
        },
      );

      if (res is Map) {
        final data = Map<String, dynamic>.from(res);
        if (data['success'] == true) {
          // Re-sync after submission
          await syncPresence(force: true);
          return {'success': true, 'appeal_id': data['appeal_id']};
        }
      }
      return {'success': false, 'error': 'Failed to submit appeal. Please try again.'};
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '').replaceFirst('PostgrestException: ', '');
      return {'success': false, 'error': err};
    }
  }

  /// Fetches historical and active country change appeals for the current user.
  Future<List<CountryAppealItem>> fetchUserAppeals() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return [];

    try {
      final res = await _supabase
          .from('country_appeals')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);

      return res
          .map((item) => CountryAppealItem.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      debugPrint('[ZevCountryLockService] fetchUserAppeals error: $e');
    }
    return [];
  }

  Future<void> _loadCachedStanding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bound = prefs.getString('zev_bound_country');
      final detected = prefs.getString('zev_detected_country');
      final streak = prefs.getInt('zev_country_streak') ?? 0;
      final action = prefs.getString('zev_country_action') ?? 'in_bound_country';

      if (bound != null && bound.isNotEmpty) {
        standingNotifier.value = CountryStanding(
          boundCountry: bound,
          detectedCountry: detected ?? bound,
          streakDays: streak,
          daysRemaining: (60 - streak).clamp(0, 60),
          isAbroad: detected != null && detected != bound,
          statusAction: action,
        );
      }
    } catch (_) {}
  }

  Future<void> _saveCachedStanding(CountryStanding standing) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('zev_bound_country', standing.boundCountry);
      await prefs.setString('zev_detected_country', standing.detectedCountry);
      await prefs.setInt('zev_country_streak', standing.streakDays);
      await prefs.setString('zev_country_action', standing.statusAction);
    } catch (_) {}
  }
}
