import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/core/services/age_gate_service.dart';
import 'package:zev_app/core/services/zev_storekit_service.dart';

void main() {
  group('AgeGateService minimum age (13+) enforcement', () {
    final referenceNow = DateTime(2026, 12, 18);

    test('allows exact 13th birthday', () {
      final dob = DateTime(2013, 12, 18);
      expect(AgeGateService.calculateAge(dob, now: referenceNow), 13);
      expect(AgeGateService.isAtLeastMinimumAge(dob, now: referenceNow), isTrue);
      expect(
        AgeGateService.isDobStringEligible('2013-12-18', now: referenceNow),
        isTrue,
      );
    });

    test('rejects one day before 13th birthday', () {
      final dob = DateTime(2013, 12, 19);
      expect(AgeGateService.calculateAge(dob, now: referenceNow), 12);
      expect(
        AgeGateService.isAtLeastMinimumAge(dob, now: referenceNow),
        isFalse,
      );
      expect(
        AgeGateService.isDobStringEligible('2013-12-19', now: referenceNow),
        isFalse,
      );
    });

    test('handles leap year birthdays accurately', () {
      // Born Feb 29, 2012 -> turns 13 in 2025 (non-leap year: eligible on March 1, 2025)
      final leapDob = DateTime(2012, 2, 29);
      expect(
        AgeGateService.isAtLeastMinimumAge(
          leapDob,
          now: DateTime(2025, 2, 28),
        ),
        isFalse,
      );
      expect(
        AgeGateService.isAtLeastMinimumAge(
          leapDob,
          now: DateTime(2025, 3, 1),
        ),
        isTrue,
      );
    });

    test('rejects future dates, empty strings, and invalid ISO dates', () {
      expect(
        AgeGateService.isAtLeastMinimumAge(
          DateTime(2027, 1, 1),
          now: referenceNow,
        ),
        isFalse,
      );
      expect(AgeGateService.isDobStringEligible(null, now: referenceNow), isFalse);
      expect(AgeGateService.isDobStringEligible('', now: referenceNow), isFalse);
      expect(
        AgeGateService.isDobStringEligible('not-a-date', now: referenceNow),
        isFalse,
      );
    });

    test('maxAllowedBirthDate matches 13 years prior', () {
      expect(
        AgeGateService.maxAllowedBirthDate(now: referenceNow),
        DateTime(2013, 12, 18),
      );
    });
  });

  group('ZevStoreKitService catalog integrity', () {
    test('defines all 7 coin consumable tiers in ascending order', () {
      expect(ZevStoreKitService.catalog.length, 7);
      final expected = <String, int>{
        'com.zevapp.coins.tier_70': 70,
        'com.zevapp.coins.tier_350': 350,
        'com.zevapp.coins.tier_700': 700,
        'com.zevapp.coins.tier_1400': 1400,
        'com.zevapp.coins.tier_3500': 3500,
        'com.zevapp.coins.tier_7000': 7000,
        'com.zevapp.coins.tier_17500': 17500,
      };
      for (final entry in expected.entries) {
        final pkg = ZevStoreKitService.findPackageByProductId(entry.key);
        expect(pkg, isNotNull, reason: 'Missing ${entry.key}');
        expect(pkg!.coins, entry.value);
        expect(pkg.packageKey, startsWith('tier_'));
      }
      expect(
        ZevStoreKitService.findPackageByProductId('com.zevapp.coins.unknown'),
        isNull,
      );
    });
  });
}
