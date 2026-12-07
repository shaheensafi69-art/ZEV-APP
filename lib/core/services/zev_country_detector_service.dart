import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../widgets/zev_country_picker.dart';

/// High-reliability service to detect user's country via IP geolocation with graceful locale fallback.
class ZevCountryDetectorService {
  ZevCountryDetectorService._();
  static final ZevCountryDetectorService instance = ZevCountryDetectorService._();

  ZevCountry? _cachedCountry;

  /// Detects the user's country code via free, CORS-enabled IP geolocation APIs.
  /// Falls back to the device's locale country code if network request fails or times out.
  Future<ZevCountry> detectCountry() async {
    if (_cachedCountry != null) {
      return _cachedCountry!;
    }

    String? detectedCode;

    // 1. Primary: api.country.is (ultra-fast, SSL, CORS-enabled for web & mobile)
    try {
      final res = await http
          .get(Uri.parse('https://api.country.is/'))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['country'] != null) {
          final code = data['country'].toString().trim().toUpperCase();
          if (code.isNotEmpty && code.length == 2) {
            detectedCode = code;
          }
        }
      }
    } catch (e) {
      debugPrint('ZevCountryDetectorService country.is notice: $e');
    }

    // 2. Secondary fallback: ipapi.co
    if (detectedCode == null || detectedCode.isEmpty) {
      try {
        final res = await http
            .get(Uri.parse('https://ipapi.co/json/'))
            .timeout(const Duration(milliseconds: 2500));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map && (data['country_code'] != null || data['country'] != null)) {
            final code = (data['country_code'] ?? data['country'])
                .toString()
                .trim()
                .toUpperCase();
            if (code.isNotEmpty && code.length == 2) {
              detectedCode = code;
            }
          }
        }
      } catch (e) {
        debugPrint('ZevCountryDetectorService ipapi.co notice: $e');
      }
    }

    // 3. Tertiary fallback: device/browser locale country code
    if (detectedCode == null || detectedCode.isEmpty) {
      try {
        final locale = PlatformDispatcher.instance.locale;
        final countryCode = locale.countryCode?.trim().toUpperCase();
        if (countryCode != null && countryCode.isNotEmpty) {
          detectedCode = countryCode;
        }
      } catch (_) {}
    }

    // 4. Resolve ZevCountry matching the code or default to United States
    final ZevCountry result;
    if (detectedCode != null && detectedCode.isNotEmpty) {
      result = ZevCountry.findByNameOrCode(
        detectedCode,
        fallback: const ZevCountry(
          name: 'United States',
          code: 'US',
          dial: '+1',
        ),
      );
    } else {
      result = const ZevCountry(
        name: 'United States',
        code: 'US',
        dial: '+1',
      );
    }

    _cachedCountry = result;
    return result;
  }
}
