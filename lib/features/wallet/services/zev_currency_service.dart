import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/zev_country_detector_service.dart';

class ZevCurrencyInfo {
  final String code;
  final String symbol;
  final int decimals;
  final String countryCode;

  const ZevCurrencyInfo({
    required this.code,
    required this.symbol,
    this.decimals = 2,
    required this.countryCode,
  });
}

/// IP-driven, EUR-pegged Multi-Currency Conversion Service.
///
/// Uses [ZevCountryDetectorService] to detect the user's country via IP,
/// maps it to its local currency, and converts all coin package prices
/// strictly using **EUR-equivalent** live exchange rates.
class ZevCurrencyService extends ChangeNotifier {
  ZevCurrencyService._();
  static final ZevCurrencyService instance = ZevCurrencyService._();

  static const String _ratesCacheKey = 'zev_eur_fx_rates_v1';
  static const String _ratesTsKey = 'zev_eur_fx_rates_ts_v1';

  ZevCurrencyInfo _activeCurrency = const ZevCurrencyInfo(
    code: 'EUR',
    symbol: '€',
    decimals: 2,
    countryCode: 'DE',
  );

  /// Live exchange rates relative to 1 EUR (1 EUR = rate * CURRENCY).
  final Map<String, double> _eurRates = {
    'EUR': 1.0,
    'USD': 1.085,
    'GBP': 0.855,
    'AED': 3.985,
    'SAR': 4.069,
    'QAR': 3.950,
    'KWD': 0.333,
    'BHD': 0.409,
    'OMR': 0.418,
    'TRY': 37.80,
    'CHF': 0.945,
    'CAD': 1.515,
    'AUD': 1.665,
    'AFN': 76.50,
    'PKR': 301.50,
    'INR': 91.20,
    'JPY': 164.0,
    'CNY': 7.82,
    'KRW': 1495.0,
    'RUB': 106.0,
    'SEK': 11.45,
    'NOK': 11.75,
    'DKK': 7.46,
    'PLN': 4.32,
    'BRL': 6.25,
    'MXN': 21.60,
    'EGP': 53.50,
    'IQD': 1421.0,
    'JOD': 0.769,
  };

  bool _initialized = false;

  ZevCurrencyInfo get activeCurrency => _activeCurrency;

  Future<void> initialize({bool forceRefresh = false}) async {
    if (_initialized && !forceRefresh) return;

    await Future.wait([
      _detectUserCurrency(forceRefresh: forceRefresh),
      _loadOrFetchEurRates(forceRefresh: forceRefresh),
    ]);
    _initialized = true;
    notifyListeners();
    _syncRegionToDatabase();
  }

  Future<void> _syncRegionToDatabase() async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null || uid.isEmpty) return;
      await client.from('profiles').update({
        'country_code': _activeCurrency.countryCode,
        'preferred_currency': _activeCurrency.code,
      }).eq('id', uid);
    } catch (e) {
      debugPrint('[ZevCurrencyService] DB region sync notice: $e');
    }
  }

  Future<void> _detectUserCurrency({bool forceRefresh = false}) async {
    try {
      final loc = await ZevCountryDetectorService.instance
          .detectLocation(forceRefresh: forceRefresh);
      final cc = loc.country.code.trim().toUpperCase();
      _activeCurrency = _currencyForCountry(cc);
    } catch (e) {
      debugPrint('[ZevCurrencyService] Country detection fallback: $e');
    }
  }

  Future<void> _loadOrFetchEurRates({bool forceRefresh = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedAt = prefs.getInt(_ratesTsKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final isFresh = (nowMs - cachedAt) < const Duration(hours: 6).inMilliseconds;

      final cachedJson = prefs.getString(_ratesCacheKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is num) _eurRates[k.toString().toUpperCase()] = v.toDouble();
          });
        }
        if (isFresh && !forceRefresh) return;
      }

      // Primary: open.er-api.com (EUR base, covers global + Middle East + South Asia)
      bool updated = false;
      try {
        final res = await http
            .get(Uri.parse('https://open.er-api.com/v6/latest/EUR'))
            .timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map && data['result'] == 'success' && data['rates'] is Map) {
            final rates = data['rates'] as Map;
            rates.forEach((k, v) {
              if (v is num && v > 0) {
                _eurRates[k.toString().toUpperCase()] = v.toDouble();
              }
            });
            _eurRates['EUR'] = 1.0;
            updated = true;
          }
        }
      } catch (_) {}

      // Secondary: ECB Frankfurter API (EUR base)
      if (!updated) {
        try {
          final res = await http
              .get(Uri.parse('https://api.frankfurter.app/latest?from=EUR'))
              .timeout(const Duration(seconds: 4));
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body);
            if (data is Map && data['rates'] is Map) {
              final rates = data['rates'] as Map;
              rates.forEach((k, v) {
                if (v is num && v > 0) {
                  _eurRates[k.toString().toUpperCase()] = v.toDouble();
                }
              });
              _eurRates['EUR'] = 1.0;
              updated = true;
            }
          }
        } catch (_) {}
      }

      if (updated) {
        await prefs.setString(_ratesCacheKey, jsonEncode(_eurRates));
        await prefs.setInt(_ratesTsKey, nowMs);
      }
    } catch (e) {
      debugPrint('[ZevCurrencyService] FX load notice: $e');
    }
  }

  /// Converts [amount] from [sourceCurrency] -> EUR -> [targetCurrency].
  double convertViaEur({
    required double amount,
    required String sourceCurrency,
    String? targetCurrency,
  }) {
    final src = sourceCurrency.trim().toUpperCase();
    final dst = (targetCurrency ?? _activeCurrency.code).trim().toUpperCase();
    if (src == dst) return amount;

    final srcPerEur = _eurRates[src] ?? 1.0;
    final dstPerEur = _eurRates[dst] ?? 1.0;
    if (srcPerEur <= 0) return amount;

    final amountInEur = src == 'EUR' ? amount : (amount / srcPerEur);
    return dst == 'EUR' ? amountInEur : (amountInEur * dstPerEur);
  }

  /// Formats [amount] (from [sourceCurrency]) into the user's IP-detected currency
  /// calculated via EUR-equivalent rates.
  String formatConvertedPrice({
    required double amount,
    required String sourceCurrency,
  }) {
    final converted = convertViaEur(
      amount: amount,
      sourceCurrency: sourceCurrency,
      targetCurrency: _activeCurrency.code,
    );
    return formatLocalAmount(converted, _activeCurrency);
  }

  /// Convenience helper to format a USD database amount in the user's IP-detected currency via EUR.
  String formatUsdAsLocal(double usdAmount) =>
      formatConvertedPrice(amount: usdAmount, sourceCurrency: 'USD');

  /// Convenience helper to format a EUR database amount in the user's IP-detected currency.
  String formatEurAsLocal(double eurAmount) =>
      formatConvertedPrice(amount: eurAmount, sourceCurrency: 'EUR');

  String formatLocalAmount(double amount, [ZevCurrencyInfo? info]) {
    final cur = info ?? _activeCurrency;
    final pattern = cur.decimals == 0
        ? '#,##0'
        : '#,##0.${'0' * cur.decimals}';
    final formattedNum = NumberFormat(pattern).format(amount);
    if (cur.symbol.length == 1) {
      return '${cur.symbol}$formattedNum';
    }
    return '${cur.code} $formattedNum';
  }

  static ZevCurrencyInfo _currencyForCountry(String countryCode) {
    const euroCountries = {
      'AT', 'BE', 'CY', 'EE', 'FI', 'FR', 'DE', 'GR', 'HR', 'IE',
      'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PT', 'SK', 'SI', 'ES',
    };
    if (euroCountries.contains(countryCode)) {
      return ZevCurrencyInfo(code: 'EUR', symbol: '€', countryCode: countryCode);
    }
    switch (countryCode) {
      case 'US':
        return const ZevCurrencyInfo(code: 'USD', symbol: '\$', countryCode: 'US');
      case 'GB':
        return const ZevCurrencyInfo(code: 'GBP', symbol: '£', countryCode: 'GB');
      case 'AE':
        return const ZevCurrencyInfo(code: 'AED', symbol: 'AED', countryCode: 'AE');
      case 'SA':
        return const ZevCurrencyInfo(code: 'SAR', symbol: 'SAR', countryCode: 'SA');
      case 'QA':
        return const ZevCurrencyInfo(code: 'QAR', symbol: 'QAR', countryCode: 'QA');
      case 'KW':
        return const ZevCurrencyInfo(code: 'KWD', symbol: 'KWD', decimals: 3, countryCode: 'KW');
      case 'BH':
        return const ZevCurrencyInfo(code: 'BHD', symbol: 'BHD', decimals: 3, countryCode: 'BH');
      case 'OM':
        return const ZevCurrencyInfo(code: 'OMR', symbol: 'OMR', decimals: 3, countryCode: 'OM');
      case 'TR':
        return const ZevCurrencyInfo(code: 'TRY', symbol: '₺', countryCode: 'TR');
      case 'CH':
        return const ZevCurrencyInfo(code: 'CHF', symbol: 'CHF', countryCode: 'CH');
      case 'CA':
        return const ZevCurrencyInfo(code: 'CAD', symbol: 'CA\$', countryCode: 'CA');
      case 'AU':
        return const ZevCurrencyInfo(code: 'AUD', symbol: 'A\$', countryCode: 'AU');
      case 'AF':
        return const ZevCurrencyInfo(code: 'AFN', symbol: 'AFN', decimals: 0, countryCode: 'AF');
      case 'PK':
        return const ZevCurrencyInfo(code: 'PKR', symbol: 'PKR', decimals: 0, countryCode: 'PK');
      case 'IN':
        return const ZevCurrencyInfo(code: 'INR', symbol: '₹', countryCode: 'IN');
      case 'JP':
        return const ZevCurrencyInfo(code: 'JPY', symbol: '¥', decimals: 0, countryCode: 'JP');
      case 'CN':
        return const ZevCurrencyInfo(code: 'CNY', symbol: '¥', countryCode: 'CN');
      case 'KR':
        return const ZevCurrencyInfo(code: 'KRW', symbol: '₩', decimals: 0, countryCode: 'KR');
      case 'SE':
        return const ZevCurrencyInfo(code: 'SEK', symbol: 'SEK', countryCode: 'SE');
      case 'NO':
        return const ZevCurrencyInfo(code: 'NOK', symbol: 'NOK', countryCode: 'NO');
      case 'DK':
        return const ZevCurrencyInfo(code: 'DKK', symbol: 'DKK', countryCode: 'DK');
      case 'PL':
        return const ZevCurrencyInfo(code: 'PLN', symbol: 'zł', countryCode: 'PL');
      case 'BR':
        return const ZevCurrencyInfo(code: 'BRL', symbol: 'R\$', countryCode: 'BR');
      case 'MX':
        return const ZevCurrencyInfo(code: 'MXN', symbol: 'MX\$', countryCode: 'MX');
      case 'EG':
        return const ZevCurrencyInfo(code: 'EGP', symbol: 'EGP', countryCode: 'EG');
      case 'IQ':
        return const ZevCurrencyInfo(code: 'IQD', symbol: 'IQD', decimals: 0, countryCode: 'IQ');
      case 'JO':
        return const ZevCurrencyInfo(code: 'JOD', symbol: 'JOD', decimals: 3, countryCode: 'JO');
      default:
        return ZevCurrencyInfo(code: 'EUR', symbol: '€', countryCode: countryCode);
    }
  }
}
