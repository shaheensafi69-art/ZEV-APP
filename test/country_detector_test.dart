import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/core/services/zev_country_detector_service.dart';

void main() {
  test('ZevCountryDetectorService detects country and location', () async {
    final location = await ZevCountryDetectorService.instance.detectLocation();
    expect(location.country.code, isNotEmpty);
    expect(location.country.name, isNotEmpty);
    debugPrint('=== Detected Country: ${location.country.name} (${location.country.code}) ===');
    debugPrint('=== Location Summary: ${location.summary} ===');
  });
}
