import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/zev_country_picker.dart';

/// Professional Geo-IP Country Detection Service for ZEV.
/// Automatically detects user's physical country based on real-time IP lookup
/// with multi-edge fallback and local caching.
class GeoIpService {
  GeoIpService._();
  static final GeoIpService instance = GeoIpService._();

  static const String _prefKey = 'zev_detected_country_code';
  String? _inMemoryCountryCode;

  /// Detects the 2-letter ISO country code (e.g. "AF", "US", "DE", "TR", "IR")
  Future<String?> detectCountryCode({bool forceRefresh = false}) async {
    if (!forceRefresh && _inMemoryCountryCode != null && _inMemoryCountryCode!.isNotEmpty) {
      return _inMemoryCountryCode;
    }

    // 1. Try local cache
    if (!forceRefresh) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString(_prefKey);
        if (cached != null && cached.length == 2) {
          _inMemoryCountryCode = cached.toUpperCase();
          return _inMemoryCountryCode;
        }
      } catch (_) {}
    }

    String? detectedCode;

    // 2. Primary Provider: api.country.is (instant JSON, CORS-ready, global edge)
    try {
      final res = await http
          .get(Uri.parse('https://api.country.is/'))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final code = data['country']?.toString().toUpperCase();
        if (code != null && code.length == 2 && code != 'XX') {
          detectedCode = code;
        }
      }
    } catch (e) {
      debugPrint('[GeoIpService] api.country.is notice: $e');
    }

    // 3. Secondary Provider: Cloudflare cdn-cgi/trace (sub-50ms worldwide, ultra-reliable)
    if (detectedCode == null) {
      try {
        final res = await http
            .get(Uri.parse('https://www.cloudflare.com/cdn-cgi/trace'))
            .timeout(const Duration(milliseconds: 2000));
        if (res.statusCode == 200) {
          final lines = res.body.split('\n');
          for (final line in lines) {
            if (line.startsWith('loc=')) {
              final loc = line.substring(4).trim().toUpperCase();
              if (loc.length == 2 && loc != 'XX') {
                detectedCode = loc;
                break;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[GeoIpService] Cloudflare trace notice: $e');
      }
    }

    // 4. Tertiary Provider: ipapi.co (rich geo data)
    if (detectedCode == null) {
      try {
        final res = await http
            .get(Uri.parse('https://ipapi.co/json/'))
            .timeout(const Duration(milliseconds: 2500));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final code = (data['country_code'] ?? data['country'])
              ?.toString()
              .toUpperCase();
          if (code != null && code.length == 2 && code != 'XX') {
            detectedCode = code;
          }
        }
      } catch (e) {
        debugPrint('[GeoIpService] ipapi notice: $e');
      }
    }

    // 5. Fallback: Device Locale
    if (detectedCode == null) {
      try {
        final locale = WidgetsBinding.instance.platformDispatcher.locale;
        final cCode = locale.countryCode?.toUpperCase();
        if (cCode != null && cCode.length == 2) {
          detectedCode = cCode;
        }
      } catch (_) {}
    }

    if (detectedCode != null && detectedCode.isNotEmpty) {
      _inMemoryCountryCode = detectedCode;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKey, detectedCode);
      } catch (_) {}
      return detectedCode;
    }

    return null;
  }

  /// Automatically resolves and returns a [ZevCountry] object from IP detection.
  /// Falls back to the provided [defaultCountry] (or Afghanistan / United States if not specified).
  Future<ZevCountry> detectCountry({ZevCountry? defaultCountry}) async {
    final code = await detectCountryCode();
    if (code != null && code.isNotEmpty) {
      final country = ZevCountry.findByNameOrCode(code);
      if (country.code.toUpperCase() == code.toUpperCase()) {
        return country;
      }
    }
    return defaultCountry ?? ZevCountry.findByNameOrCode('AF');
  }
}
