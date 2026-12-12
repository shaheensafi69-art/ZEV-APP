import 'package:flutter/material.dart';
import '../../chat/models/zev_sticker_model.dart';

/// Categories of gifts available in ZEV Chat & Social Economy.
enum ZevGiftCategory {
  all,
  romantic,
  sweet,
  luxury,
  vip,
}

extension ZevGiftCategoryExtension on ZevGiftCategory {
  String get labelEn {
    switch (this) {
      case ZevGiftCategory.all:
        return 'All Gifts';
      case ZevGiftCategory.romantic:
        return 'Romantic ❤️';
      case ZevGiftCategory.sweet:
        return 'Sweet & Cute ✨';
      case ZevGiftCategory.luxury:
        return 'Luxury & Jewelry 💍';
      case ZevGiftCategory.vip:
        return 'Ultra VIP 👑';
    }
  }

  String get labelFa => labelEn;
}

/// Represents a virtual gift that can be sent between users in chat
/// or live rooms, with real cash-out backing.
class ZevGiftModel {
  final String id;
  final String name;
  final String nameFa;
  final String iconEmoji;
  final int coinPrice;
  final ZevGiftCategory category;
  final String animationType; // 'roses', 'hearts', 'kiss', 'sparkles', 'fireworks', 'supercar', 'crown', 'diamonds', 'goose', 'cherry', 'strawberry'
  final List<Color> gradientColors;
  final String descriptionEn;
  final String descriptionFa;
  final bool isPopular;
  final String? stickerAsset;
  final TelegramAnimStyle? animStyle;

  const ZevGiftModel({
    required this.id,
    required this.name,
    this.nameFa = '',
    required this.iconEmoji,
    required this.coinPrice,
    required this.category,
    required this.animationType,
    required this.gradientColors,
    required this.descriptionEn,
    this.descriptionFa = '',
    this.isPopular = false,
    this.stickerAsset,
    this.animStyle,
  });

  /// Recipient receives 40% of the coin value directly into their cashable earnings.
  int get creatorEarnedCoins => (coinPrice * 0.40).floor();

  /// Estimated USD equivalent of recipient earnings (1 coin ≈ $0.01414 USD).
  double get creatorEarnedUsd => (creatorEarnedCoins * 0.01414);

  bool get hasStickerAsset => stickerAsset != null && stickerAsset!.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'name_fa': nameFa.isNotEmpty ? nameFa : name,
        'icon_emoji': iconEmoji,
        'coin_price': coinPrice,
        'category': category.name,
        'animation_type': animationType,
        'description_en': descriptionEn,
        'description_fa': descriptionFa.isNotEmpty ? descriptionFa : descriptionEn,
        'creator_earned_coins': creatorEarnedCoins,
        'creator_earned_usd': creatorEarnedUsd,
        if (stickerAsset != null) 'sticker_asset': stickerAsset,
        if (animStyle != null) 'anim_style': animStyle!.name,
      };

  factory ZevGiftModel.fromJson(Map<String, dynamic> json) {
    final catName = json['category']?.toString() ?? 'romantic';
    final category = ZevGiftCategory.values.firstWhere(
      (c) => c.name.toLowerCase() == catName.toLowerCase(),
      orElse: () => ZevGiftCategory.romantic,
    );

    TelegramAnimStyle? animStyle;
    if (json['anim_style'] != null) {
      animStyle = TelegramAnimStyle.fromString(json['anim_style']?.toString());
    }

    return ZevGiftModel(
      id: json['id']?.toString() ?? 'gift',
      name: json['name']?.toString() ?? 'Gift',
      nameFa: json['name_fa']?.toString() ?? (json['name']?.toString() ?? 'Gift'),
      iconEmoji: json['icon_emoji']?.toString() ?? '🎁',
      coinPrice: (json['coin_price'] as num?)?.toInt() ?? 10,
      category: category,
      animationType: json['animation_type']?.toString() ?? 'hearts',
      gradientColors: const [Color(0xFFFF2D55), Color(0xFFFF69B4)],
      descriptionEn: json['description_en']?.toString() ?? '',
      descriptionFa: json['description_fa']?.toString() ?? '',
      stickerAsset: json['sticker_asset']?.toString(),
      animStyle: animStyle,
    );
  }
}

/// Curated Tiered Gift Catalog across all price points (10 to 10,000 Coins)
/// Integrated with official animated sticker packs:
/// - Hot Cherry (🍒)
/// - Sweety Strawberry (🍓)
/// - Funky Goose (🪿)
/// - Cute Animals (🐱)
/// - VIP Luxury (💎)
class ZevGiftCatalog {
  ZevGiftCatalog._();

  static const List<ZevGiftModel> gifts = [
    // -------------------------------------------------------------
    // Romantic Category
    // -------------------------------------------------------------
    ZevGiftModel(
      id: 'single_rose',
      name: 'Red Rose',
      nameFa: 'Red Rose',
      iconEmoji: '🌹',
      coinPrice: 10,
      category: ZevGiftCategory.romantic,
      animationType: 'roses',
      gradientColors: [Color(0xFFFF2D55), Color(0xFFE11D48)],
      descriptionEn: 'A timeless symbol of admiration & romance.',
      descriptionFa: 'A timeless symbol of admiration & romance.',
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'hot_cherry_love',
      name: 'Hot Cherry Love',
      nameFa: 'Hot Cherry Love',
      iconEmoji: '🍒',
      coinPrice: 15,
      category: ZevGiftCategory.romantic,
      animationType: 'cherry',
      gradientColors: [Color(0xFFE11D48), Color(0xFFFB7185)],
      descriptionEn: 'Passionate and sweet love from Hot Cherry pack.',
      descriptionFa: 'Passionate and sweet love from Hot Cherry pack.',
      stickerAsset: 'assets/stikers/HotCherry/HotCherry-01.tgs',
      animStyle: TelegramAnimStyle.heartbeat,
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'fire_heart',
      name: 'Heart on Fire',
      nameFa: 'Heart on Fire',
      iconEmoji: '❤️‍🔥',
      coinPrice: 25,
      category: ZevGiftCategory.romantic,
      animationType: 'hearts',
      gradientColors: [Color(0xFFEF4444), Color(0xFFF97316)],
      descriptionEn: 'For the special one who sets your heart on fire.',
      descriptionFa: 'For the special one who sets your heart on fire.',
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'cherry_passionate_kiss',
      name: 'Passionate Kiss',
      nameFa: 'Passionate Kiss',
      iconEmoji: '💋',
      coinPrice: 30,
      category: ZevGiftCategory.romantic,
      animationType: 'kiss',
      gradientColors: [Color(0xFFBE123C), Color(0xFFF43F5E)],
      descriptionEn: 'A deep, unforgettable kiss sent with love.',
      descriptionFa: 'A deep, unforgettable kiss sent with love.',
      stickerAsset: 'assets/stikers/HotCherry/HotCherry-04.tgs',
      animStyle: TelegramAnimStyle.heartbeat,
    ),
    ZevGiftModel(
      id: 'teddy_bear',
      name: 'Teddy with Heart',
      nameFa: 'Teddy with Heart',
      iconEmoji: '🧸',
      coinPrice: 50,
      category: ZevGiftCategory.romantic,
      animationType: 'hearts',
      gradientColors: [Color(0xFFF59E0B), Color(0xFFD97706)],
      descriptionEn: 'Soft, cuddly love sent straight from the heart.',
      descriptionFa: 'Soft, cuddly love sent straight from the heart.',
    ),
    ZevGiftModel(
      id: 'hundred_roses',
      name: '100 Red Roses',
      nameFa: '100 Red Roses',
      iconEmoji: '💐',
      coinPrice: 100,
      category: ZevGiftCategory.romantic,
      animationType: 'roses',
      gradientColors: [Color(0xFFE11D48), Color(0xFFBE123C)],
      descriptionEn: 'A grand bouquet representing eternal devotion.',
      descriptionFa: 'A grand bouquet representing eternal devotion.',
      isPopular: true,
    ),

    // -------------------------------------------------------------
    // Sweet & Cute Category
    // -------------------------------------------------------------
    ZevGiftModel(
      id: 'sweet_strawberry_hug',
      name: 'Strawberry Hug',
      nameFa: 'Strawberry Hug',
      iconEmoji: '🍓',
      coinPrice: 20,
      category: ZevGiftCategory.sweet,
      animationType: 'strawberry',
      gradientColors: [Color(0xFFF43F5E), Color(0xFFFDA4AF)],
      descriptionEn: 'A warm, adorable hug from Sweety Strawberry pack.',
      descriptionFa: 'A warm, adorable hug from Sweety Strawberry pack.',
      stickerAsset: 'assets/stikers/SweetyStrawberry/SweetyStrawberry-01.tgs',
      animStyle: TelegramAnimStyle.heartbeat,
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'cupid_goose_bouquet',
      name: 'Goose Flower Delivery',
      nameFa: 'Goose Flower Delivery',
      iconEmoji: '🪿',
      coinPrice: 30,
      category: ZevGiftCategory.sweet,
      animationType: 'goose',
      gradientColors: [Color(0xFF10B981), Color(0xFF34D399)],
      descriptionEn: 'Playful love brought by the Funky Goose.',
      descriptionFa: 'Playful love brought by the Funky Goose.',
      stickerAsset: 'assets/stikers/FunkyGoose/FunkyGoose-01.tgs',
      animStyle: TelegramAnimStyle.levitateFloat,
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'couple_coffee',
      name: 'Couple Coffee',
      nameFa: 'Couple Coffee',
      iconEmoji: '☕',
      coinPrice: 35,
      category: ZevGiftCategory.sweet,
      animationType: 'sparkles',
      gradientColors: [Color(0xFF854D0E), Color(0xFFB45309)],
      descriptionEn: 'Warm conversation and cozy romantic moments.',
      descriptionFa: 'Warm conversation and cozy romantic moments.',
    ),
    ZevGiftModel(
      id: 'chocolate_box',
      name: 'Luxury Chocolates',
      nameFa: 'Luxury Chocolates',
      iconEmoji: '🍫',
      coinPrice: 40,
      category: ZevGiftCategory.sweet,
      animationType: 'sparkles',
      gradientColors: [Color(0xFF78350F), Color(0xFF9A3412)],
      descriptionEn: 'Belgian artisan chocolates to brighten their day.',
      descriptionFa: 'Belgian artisan chocolates to brighten their day.',
    ),
    ZevGiftModel(
      id: 'flying_cupid_goose',
      name: 'Flying Cupid Goose',
      nameFa: 'Flying Cupid Goose',
      iconEmoji: '💘',
      coinPrice: 45,
      category: ZevGiftCategory.sweet,
      animationType: 'goose',
      gradientColors: [Color(0xFFEC4899), Color(0xFFF43F5E)],
      descriptionEn: 'Funky Goose flying high delivering cupid arrows!',
      descriptionFa: 'Funky Goose flying high delivering cupid arrows!',
      stickerAsset: 'assets/stikers/FunkyGoose/FunkyGoose-06.tgs',
      animStyle: TelegramAnimStyle.levitateFloat,
    ),
    ZevGiftModel(
      id: 'kitten_in_love',
      name: 'Kitten in Love',
      nameFa: 'Kitten in Love',
      iconEmoji: '😻',
      coinPrice: 60,
      category: ZevGiftCategory.sweet,
      animationType: 'hearts',
      gradientColors: [Color(0xFFFF69B4), Color(0xFFFF1493)],
      descriptionEn: 'Adorable animated kitten expressing pure adoration.',
      descriptionFa: 'Adorable animated kitten expressing pure adoration.',
      animStyle: TelegramAnimStyle.heartbeat,
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'magic_butterfly',
      name: 'Magic Butterfly',
      nameFa: 'Magic Butterfly',
      iconEmoji: '🦋',
      coinPrice: 80,
      category: ZevGiftCategory.sweet,
      animationType: 'sparkles',
      gradientColors: [Color(0xFF06B6D4), Color(0xFF3B82F6)],
      descriptionEn: 'Glowing butterflies dancing in the starry night.',
      descriptionFa: 'Glowing butterflies dancing in the starry night.',
    ),

    // -------------------------------------------------------------
    // Luxury & Jewelry Category
    // -------------------------------------------------------------
    ZevGiftModel(
      id: 'gold_fortune_coin',
      name: '3D Gold Fortune',
      nameFa: '3D Gold Fortune',
      iconEmoji: '🪙',
      coinPrice: 75,
      category: ZevGiftCategory.luxury,
      animationType: 'sparkles',
      gradientColors: [Color(0xFFEAB308), Color(0xFFF59E0B)],
      descriptionEn: 'Spinning 3D gold coin from VIP Luxury pack.',
      descriptionFa: 'Spinning 3D gold coin from VIP Luxury pack.',
      animStyle: TelegramAnimStyle.coinSpin3D,
    ),
    ZevGiftModel(
      id: 'diamond_ring',
      name: 'Diamond Ring',
      nameFa: 'Diamond Ring',
      iconEmoji: '💍',
      coinPrice: 250,
      category: ZevGiftCategory.luxury,
      animationType: 'diamonds',
      gradientColors: [Color(0xFF38BDF8), Color(0xFF818CF8)],
      descriptionEn: 'Pure diamond commitment and breathtaking glamour.',
      descriptionFa: 'Pure diamond commitment and breathtaking glamour.',
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'french_perfume',
      name: 'French Perfume',
      nameFa: 'French Perfume',
      iconEmoji: '✨',
      coinPrice: 350,
      category: ZevGiftCategory.luxury,
      animationType: 'sparkles',
      gradientColors: [Color(0xFFA855F7), Color(0xFFEC4899)],
      descriptionEn: 'An unforgettable fragrance of Parisian elegance.',
      descriptionFa: 'An unforgettable fragrance of Parisian elegance.',
    ),
    ZevGiftModel(
      id: 'royal_crown',
      name: 'Royal Crown',
      nameFa: 'Royal Crown',
      iconEmoji: '👑',
      coinPrice: 500,
      category: ZevGiftCategory.luxury,
      animationType: 'crown',
      gradientColors: [Color(0xFFF59E0B), Color(0xFFEAB308)],
      descriptionEn: 'Crafted for the true king or queen of your heart.',
      descriptionFa: 'Crafted for the true king or queen of your heart.',
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'emerald_necklace',
      name: 'Emerald Necklace',
      nameFa: 'Emerald Necklace',
      iconEmoji: '📿',
      coinPrice: 750,
      category: ZevGiftCategory.luxury,
      animationType: 'diamonds',
      gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
      descriptionEn: 'Rare emerald gemstone crafted for someone unique.',
      descriptionFa: 'Rare emerald gemstone crafted for someone unique.',
    ),

    // -------------------------------------------------------------
    // Ultra VIP Category
    // -------------------------------------------------------------
    ZevGiftModel(
      id: 'golden_supercar',
      name: 'Golden Supercar',
      nameFa: 'Golden Supercar',
      iconEmoji: '🏎️',
      coinPrice: 1000,
      category: ZevGiftCategory.vip,
      animationType: 'supercar',
      gradientColors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
      descriptionEn: 'High-speed luxury driven by pure passion.',
      descriptionFa: 'High-speed luxury driven by pure passion.',
      isPopular: true,
    ),
    ZevGiftModel(
      id: 'dream_castle',
      name: 'Dream Castle',
      nameFa: 'Dream Castle',
      iconEmoji: '🏰',
      coinPrice: 2500,
      category: ZevGiftCategory.vip,
      animationType: 'fireworks',
      gradientColors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
      descriptionEn: 'A magical palace where dreams turn into reality.',
      descriptionFa: 'A magical palace where dreams turn into reality.',
    ),
    ZevGiftModel(
      id: 'private_jet',
      name: 'Private Jet',
      nameFa: 'Private Jet',
      iconEmoji: '✈️',
      coinPrice: 5000,
      category: ZevGiftCategory.vip,
      animationType: 'supercar',
      gradientColors: [Color(0xFF0284C7), Color(0xFF0EA5E9)],
      descriptionEn: 'Fly high across the globe with limitless luxury.',
      descriptionFa: 'Fly high across the globe with limitless luxury.',
    ),
    ZevGiftModel(
      id: 'diamond_meteor',
      name: 'Diamond Meteor',
      nameFa: 'Diamond Meteor',
      iconEmoji: '💎',
      coinPrice: 10000,
      category: ZevGiftCategory.vip,
      animationType: 'diamonds',
      gradientColors: [Color(0xFF00D4FF), Color(0xFF8B5CF6)],
      descriptionEn: 'The pinnacle of luxury. A celestial diamond shower.',
      descriptionFa: 'The pinnacle of luxury. A celestial diamond shower.',
      isPopular: true,
    ),
  ];

  static ZevGiftModel? findById(String id) {
    try {
      return gifts.firstWhere((g) => g.id == id);
    } catch (_) {
      return null;
    }
  }

  static List<ZevGiftModel> getByCategory(ZevGiftCategory category) {
    if (category == ZevGiftCategory.all) return gifts;
    return gifts.where((g) => g.category == category).toList();
  }
}
