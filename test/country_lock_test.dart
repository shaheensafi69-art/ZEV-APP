import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/core/services/zev_country_lock_service.dart';

void main() {
  group('ZevCountryLockService & Models Tests', () {
    test('CountryStanding calculates streak, days remaining and abroad status correctly', () {
      final json = {
        'country': 'US',
        'detected_country': 'AF',
        'streak_days': 15,
        'action': 'streak_updated',
      };

      final standing = CountryStanding.fromJson(json);
      expect(standing.boundCountry, 'US');
      expect(standing.detectedCountry, 'AF');
      expect(standing.streakDays, 15);
      expect(standing.daysRemaining, 45); // 60 - 15 = 45
      expect(standing.isAbroad, isTrue);
      expect(standing.statusAction, 'streak_updated');
    });

    test('CountryStanding when in home country is not abroad', () {
      final json = {
        'country': 'AF',
        'detected_country': 'AF',
        'streak_days': 0,
        'action': 'in_bound_country',
      };

      final standing = CountryStanding.fromJson(json);
      expect(standing.boundCountry, 'AF');
      expect(standing.detectedCountry, 'AF');
      expect(standing.streakDays, 0);
      expect(standing.daysRemaining, 60);
      expect(standing.isAbroad, isFalse);
    });

    test('CountryStanding at 60 days completes switch threshold', () {
      final json = {
        'country': 'US',
        'detected_country': 'DE',
        'streak_days': 60,
        'action': 'country_auto_switched',
      };

      final standing = CountryStanding.fromJson(json);
      expect(standing.streakDays, 60);
      expect(standing.daysRemaining, 0);
      expect(standing.statusAction, 'country_auto_switched');
    });

    test('CountryAppealItem parses and exposes proper status getters', () {
      final now = DateTime.now();
      final mapPending = {
        'id': 'appeal-123',
        'current_country': 'US',
        'requested_country': 'AF',
        'reason': 'Permanent Relocation',
        'explanation': 'Moved back home',
        'document_url': 'https://example.com/passport.jpg',
        'status': 'pending',
        'created_at': now.toIso8601String(),
      };

      final itemPending = CountryAppealItem.fromJson(mapPending);
      expect(itemPending.id, 'appeal-123');
      expect(itemPending.currentCountry, 'US');
      expect(itemPending.requestedCountry, 'AF');
      expect(itemPending.isPending, isTrue);
      expect(itemPending.isApproved, isFalse);
      expect(itemPending.isRejected, isFalse);

      final mapApproved = {
        ...mapPending,
        'status': 'approved',
        'admin_response': 'Approved by Safety Team',
      };
      final itemApproved = CountryAppealItem.fromJson(mapApproved);
      expect(itemApproved.isApproved, isTrue);
      expect(itemApproved.isPending, isFalse);
      expect(itemApproved.adminResponse, 'Approved by Safety Team');
    });
  });
}
