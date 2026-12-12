import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:zev_app/features/gifts/models/zev_gift_model.dart';
import 'package:zev_app/features/chat/models/direct_message_model.dart';

void main() {
  group('ZevGiftModel & Catalog Tests', () {
    test('Catalog contains gifts across all categories', () {
      expect(ZevGiftCatalog.gifts.isNotEmpty, isTrue);
      expect(ZevGiftCatalog.gifts.length, greaterThanOrEqualTo(12));

      final categories = ZevGiftCategory.values;
      expect(categories.contains(ZevGiftCategory.romantic), isTrue);
      expect(categories.contains(ZevGiftCategory.sweet), isTrue);
      expect(categories.contains(ZevGiftCategory.luxury), isTrue);
      expect(categories.contains(ZevGiftCategory.vip), isTrue);

      final romanticGifts = ZevGiftCatalog.getByCategory(ZevGiftCategory.romantic);
      expect(romanticGifts.isNotEmpty, isTrue);
      expect(romanticGifts.any((g) => g.id == 'single_rose'), isTrue);

      final vipGifts = ZevGiftCatalog.getByCategory(ZevGiftCategory.vip);
      expect(vipGifts.isNotEmpty, isTrue);
      expect(vipGifts.any((g) => g.id == 'diamond_meteor'), isTrue);
    });

    test('Gift pricing and recipient earnings calculations (40% creator share)', () {
      final rose = ZevGiftCatalog.findById('single_rose')!;
      expect(rose.coinPrice, 10);
      expect(rose.creatorEarnedCoins, 4); // 40% of 10
      expect(rose.creatorEarnedUsd, closeTo(0.056, 0.001));

      final diamondRing = ZevGiftCatalog.findById('diamond_ring')!;
      expect(diamondRing.coinPrice, 250);
      expect(diamondRing.creatorEarnedCoins, 100); // 40% of 250
      expect(diamondRing.creatorEarnedUsd, closeTo(1.414, 0.01));

      final crown = ZevGiftCatalog.findById('royal_crown')!;
      expect(crown.coinPrice, 500);
      expect(crown.creatorEarnedCoins, 200); // 40% of 500
      expect(crown.creatorEarnedUsd, closeTo(2.828, 0.01));

      final supercar = ZevGiftCatalog.findById('golden_supercar')!;
      expect(supercar.coinPrice, 1000);
      expect(supercar.creatorEarnedCoins, 400);
      expect(supercar.creatorEarnedUsd, closeTo(5.656, 0.01));

      final jet = ZevGiftCatalog.findById('private_jet')!;
      expect(jet.coinPrice, 5000);
      expect(jet.creatorEarnedCoins, 2000);
      expect(jet.creatorEarnedUsd, closeTo(28.28, 0.1));

      final meteor = ZevGiftCatalog.findById('diamond_meteor')!;
      expect(meteor.coinPrice, 10000);
      expect(meteor.creatorEarnedCoins, 4000);
      expect(meteor.creatorEarnedUsd, closeTo(56.56, 0.1));
    });

    test('ZevGiftModel serialization roundtrip', () {
      final gift = ZevGiftCatalog.findById('teddy_bear')!;
      final json = gift.toJson();

      expect(json['id'], 'teddy_bear');
      expect(json['coin_price'], 50);
      expect(json['creator_earned_coins'], 20);

      final reconstructed = ZevGiftModel.fromJson(json);
      expect(reconstructed.id, gift.id);
      expect(reconstructed.name, gift.name);
      expect(reconstructed.coinPrice, gift.coinPrice);
      expect(reconstructed.creatorEarnedCoins, gift.creatorEarnedCoins);
      expect(reconstructed.category, gift.category);
    });
  });

  group('DirectMessageModel Gift Integration Tests', () {
    test('isGift and giftData parsing from attachmentUrl', () {
      final giftPayload = {
        'gift_id': 'love_heart',
        'gift_name': 'Loving Heart',
        'gift_name_fa': 'قلب تپنده عشق',
        'icon_emoji': '💖',
        'coin_price': 50,
        'creator_earned_coins': 20,
        'creator_earned_usd': 0.20,
        'love_note': 'I love you so much!',
        'animation_type': 'heart_burst',
      };

      final message = DirectMessageModel(
        id: 'msg-test-1',
        conversationId: 'conv-123',
        senderId: 'user-sender',
        receiverId: 'user-receiver',
        messageText: '🎁 هدیه Loving Heart ارسال شد',
        messageType: 'gift',
        attachmentUrl: jsonEncode(giftPayload),
        createdAt: DateTime.now(),
      );

      expect(message.isGift, isTrue);
      expect(message.giftData, isNotNull);
      expect(message.giftData!['gift_id'], 'love_heart');
      expect(message.giftData!['coin_price'], 50);
      expect(message.giftData!['creator_earned_coins'], 20);
      expect(message.giftData!['love_note'], 'I love you so much!');
    });

    test('Regular text message is not a gift', () {
      final message = DirectMessageModel(
        id: 'msg-test-2',
        conversationId: 'conv-123',
        senderId: 'user-sender',
        receiverId: 'user-receiver',
        messageText: 'Hello there!',
        messageType: 'text',
        createdAt: DateTime.now(),
      );

      expect(message.isGift, isFalse);
      expect(message.giftData, isNull);
    });
  });
}
