import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../widgets/zev_country_picker.dart';

/// Comprehensive model for detected user geolocation via IP with country, city, and region info.
class ZevDetectedLocation {
  final ZevCountry country;
  final String? ip;
  final String? city;
  final String? region;
  final double? latitude;
  final double? longitude;

  const ZevDetectedLocation({
    required this.country,
    this.ip,
    this.city,
    this.region,
    this.latitude,
    this.longitude,
  });

  /// Human-readable location summary, e.g. "Nuremberg, Germany" or "Vienna, Austria".
  String get summary {
    final parts = <String>[];
    if (city != null && city!.trim().isNotEmpty) parts.add(city!.trim());
    if (region != null &&
        region!.trim().isNotEmpty &&
        region!.trim() != city!.trim()) {
      parts.add(region!.trim());
    }
    parts.add(country.name);
    return parts.join(', ');
  }

  @override
  String toString() =>
      'ZevDetectedLocation(country: ${country.name} [${country.code}], city: $city, region: $region, ip: $ip)';
}

/// High-reliability multi-tier IP Geolocation service.
/// Uses Cloudflare CDN, ipwho.is, api.country.is, and device locale fallback.
class ZevCountryDetectorService {
  ZevCountryDetectorService._();
  static final ZevCountryDetectorService instance =
      ZevCountryDetectorService._();

  ZevDetectedLocation? _cachedLocation;

  /// Returns the cached location if already detected and not forced to refresh.
  ZevDetectedLocation? get cachedLocation => _cachedLocation;

  /// Detects the user's location & country code via ultra-fast, SSL, CORS-enabled IP geolocation APIs.
  Future<ZevDetectedLocation> detectLocation({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cachedLocation != null) {
      return _cachedLocation!;
    }

    // 1. Tier 1: ipwho.is (Provides full details: country, country_code, city, region, lat/lng, ip, dial)
    try {
      final res = await http
          .get(Uri.parse('https://ipwho.is/'))
          .timeout(const Duration(milliseconds: 3200));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['success'] == true) {
          final code = data['country_code']?.toString().trim().toUpperCase() ??
              data['country']?.toString().trim();
          if (code != null && code.isNotEmpty) {
            final zevCountry = ZevCountry.findByNameOrCode(code);
            final city = data['city']?.toString().trim();
            final region = data['region']?.toString().trim();
            final ip = data['ip']?.toString().trim();
            final lat = (data['latitude'] is num)
                ? (data['latitude'] as num).toDouble()
                : null;
            final lng = (data['longitude'] is num)
                ? (data['longitude'] as num).toDouble()
                : null;

            final loc = ZevDetectedLocation(
              country: zevCountry,
              ip: ip,
              city: city,
              region: region,
              latitude: lat,
              longitude: lng,
            );
            _cachedLocation = loc;
            debugPrint(
                'ZevCountryDetectorService: Detected via ipwho.is -> ${loc.summary}');
            return loc;
          }
        }
      }
    } catch (e) {
      debugPrint('ZevCountryDetectorService ipwho.is notice: $e');
    }

    // 2. Tier 2: Cloudflare Anycast edge trace (1.1.1.1/cdn-cgi/trace)
    // Globally distributed across 300+ datacenters, sub-50ms, zero rate limits.
    try {
      final res = await http
          .get(Uri.parse('https://1.1.1.1/cdn-cgi/trace'))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final body = res.body;
        String? locCode;
        String? detectedIp;
        for (final line in body.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.startsWith('loc=')) {
            locCode = trimmed.substring(4).trim().toUpperCase();
          } else if (trimmed.startsWith('ip=')) {
            detectedIp = trimmed.substring(3).trim();
          }
        }
        if (locCode != null && locCode.length == 2 && locCode != 'XX') {
          final zevCountry = ZevCountry.findByNameOrCode(locCode);
          final loc = ZevDetectedLocation(
            country: zevCountry,
            ip: detectedIp,
          );
          _cachedLocation = loc;
          debugPrint(
              'ZevCountryDetectorService: Detected via Cloudflare trace -> ${loc.country.name}');
          return loc;
        }
      }
    } catch (e) {
      debugPrint('ZevCountryDetectorService cloudflare trace notice: $e');
    }

    // 3. Tier 3: api.country.is
    try {
      final res = await http
          .get(Uri.parse('https://api.country.is/'))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['country'] != null) {
          final code = data['country'].toString().trim().toUpperCase();
          if (code.isNotEmpty && code.length == 2) {
            final zevCountry = ZevCountry.findByNameOrCode(code);
            final ip = data['ip']?.toString().trim();
            final loc = ZevDetectedLocation(
              country: zevCountry,
              ip: ip,
            );
            _cachedLocation = loc;
            debugPrint(
                'ZevCountryDetectorService: Detected via country.is -> ${loc.country.name}');
            return loc;
          }
        }
      }
    } catch (e) {
      debugPrint('ZevCountryDetectorService country.is notice: $e');
    }

    // 4. Tier 4: ipinfo.io/json
    try {
      final res = await http
          .get(Uri.parse('https://ipinfo.io/json/'))
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['country'] != null) {
          final code = data['country'].toString().trim().toUpperCase();
          if (code.isNotEmpty && code.length == 2) {
            final zevCountry = ZevCountry.findByNameOrCode(code);
            final city = data['city']?.toString().trim();
            final region = data['region']?.toString().trim();
            final ip = data['ip']?.toString().trim();
            final loc = ZevDetectedLocation(
              country: zevCountry,
              ip: ip,
              city: city,
              region: region,
            );
            _cachedLocation = loc;
            debugPrint(
                'ZevCountryDetectorService: Detected via ipinfo.io -> ${loc.summary}');
            return loc;
          }
        }
      }
    } catch (e) {
      debugPrint('ZevCountryDetectorService ipinfo.io notice: $e');
    }

    // 5. Tier 5: Device / browser system locale country code
    try {
      final locale = PlatformDispatcher.instance.locale;
      final countryCode = locale.countryCode?.trim().toUpperCase();
      if (countryCode != null && countryCode.isNotEmpty) {
        final zevCountry = ZevCountry.findByNameOrCode(countryCode);
        final loc = ZevDetectedLocation(country: zevCountry);
        _cachedLocation = loc;
        debugPrint(
            'ZevCountryDetectorService: Detected via Device Locale -> ${loc.country.name}');
        return loc;
      }
    } catch (_) {}

    // 6. Safe default fallback: United States
    const fallbackCountry = ZevCountry(
      name: 'United States',
      code: 'US',
      dial: '+1',
    );
    return const ZevDetectedLocation(country: fallbackCountry);
  }

  /// Convenience helper to detect just the ZevCountry.
  Future<ZevCountry> detectCountry({bool forceRefresh = false}) async {
    final loc = await detectLocation(forceRefresh: forceRefresh);
    return loc.country;
  }
}
