import 'package:in_app_purchase/in_app_purchase.dart';
import '../services/zev_currency_service.dart';

/// Coin package fetched dynamically from Supabase `public.coin_packages`
/// and optionally enriched with localized store pricing from StoreKit / Play Billing.
class ZevCoinPackage {
  final String id;
  final int coins;
  final int bonusCoins;
  final double usdPrice;
  final String currency;
  final int? discountPercent;
  final String? badge;
  final bool isPopular;
  final int sortOrder;
  final List<String> platformAvailability;
  final String? appleProductId;
  final String? googleProductId;
  final ProductDetails? storeProduct;

  const ZevCoinPackage({
    required this.id,
    required this.coins,
    this.bonusCoins = 0,
    required this.usdPrice,
    this.currency = 'USD',
    this.discountPercent,
    this.badge,
    this.isPopular = false,
    this.sortOrder = 0,
    this.platformAvailability = const ['ios', 'android', 'web'],
    this.appleProductId,
    this.googleProductId,
    this.storeProduct,
  });

  int get totalCreditedCoins => coins + bonusCoins;

  String get displayPrice =>
      storeProduct?.price ??
      ZevCurrencyService.instance.formatConvertedPrice(
        amount: usdPrice,
        sourceCurrency: currency,
      );

  String get displayCurrency =>
      storeProduct?.currencyCode ??
      ZevCurrencyService.instance.activeCurrency.code;

  bool get hasLiveStorePrice => storeProduct != null;

  ZevCoinPackage copyWith({ProductDetails? storeProduct}) {
    return ZevCoinPackage(
      id: id,
      coins: coins,
      bonusCoins: bonusCoins,
      usdPrice: usdPrice,
      currency: currency,
      discountPercent: discountPercent,
      badge: badge,
      isPopular: isPopular,
      sortOrder: sortOrder,
      platformAvailability: platformAvailability,
      appleProductId: appleProductId,
      googleProductId: googleProductId,
      storeProduct: storeProduct ?? this.storeProduct,
    );
  }

  List<String> candidateProductIds({required bool isIos}) {
    final ids = <String>[];
    final explicit = isIos ? appleProductId : googleProductId;
    if (explicit != null && explicit.trim().isNotEmpty) {
      ids.add(explicit.trim());
    }
    ids.add('com.zevapp.coins.$id');
    ids.add(id);
    return ids.toSet().toList();
  }

  String get resolvedAppleProductId =>
      (appleProductId != null && appleProductId!.trim().isNotEmpty)
          ? appleProductId!.trim()
          : 'com.zevapp.coins.$id';

  String get resolvedGoogleProductId =>
      (googleProductId != null && googleProductId!.trim().isNotEmpty)
          ? googleProductId!.trim()
          : 'com.zevapp.coins.$id';

  factory ZevCoinPackage.fromJson(Map<String, dynamic> json) {
    final rawPlatforms = json['platform_availability'];
    final platforms = rawPlatforms is List
        ? rawPlatforms.map((e) => e.toString().toLowerCase()).toList()
        : const ['ios', 'android', 'web'];

    return ZevCoinPackage(
      id: (json['id'] ?? '').toString(),
      coins: (json['coins'] as num?)?.toInt() ?? 0,
      bonusCoins: (json['bonus_coins'] as num?)?.toInt() ?? 0,
      usdPrice: (json['usd_price'] as num?)?.toDouble() ?? 0.0,
      currency: (json['currency'] ?? 'USD').toString().toUpperCase(),
      discountPercent: (json['discount_percent'] as num?)?.toInt(),
      badge: json['badge']?.toString(),
      isPopular: json['is_popular'] == true,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      platformAvailability: platforms,
      appleProductId: json['apple_product_id']?.toString(),
      googleProductId: json['google_product_id']?.toString(),
    );
  }

  ZevCoinPackage copyWithStoreProduct(ProductDetails? details) {
    return ZevCoinPackage(
      id: id,
      coins: coins,
      bonusCoins: bonusCoins,
      usdPrice: usdPrice,
      currency: currency,
      discountPercent: discountPercent,
      badge: badge,
      isPopular: isPopular,
      sortOrder: sortOrder,
      platformAvailability: platformAvailability,
      appleProductId: appleProductId,
      googleProductId: googleProductId,
      storeProduct: details,
    );
  }
}

/// Authoritative wallet summary from Supabase `profiles` & `payout_requests`.
class ZevWalletSummary {
  final int coinsBalance;
  final double availableEarningsUsd;
  final int creatorEarningsCoins;
  final double pendingEarningsUsd;
  final double reservedPayoutUsd;

  const ZevWalletSummary({
    this.coinsBalance = 0,
    this.availableEarningsUsd = 0.0,
    this.creatorEarningsCoins = 0,
    this.pendingEarningsUsd = 0.0,
    this.reservedPayoutUsd = 0.0,
  });

  double get approxCoinsUsd => coinsBalance * 0.014142857;
}

enum ZevPaymentMethodType {
  appleInAppPurchase,
  googlePlayBilling,
  stripeCard,
  paypal,
}

class ZevAvailablePaymentMethod {
  final ZevPaymentMethodType type;
  final String title;
  final String subtitle;
  final bool isStoreNative;
  final String gatewayKey;

  const ZevAvailablePaymentMethod({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.isStoreNative,
    required this.gatewayKey,
  });
}

enum ZevTransactionCategory {
  purchase,
  giftReceived,
  giftSent,
  payout,
}

/// Unified database transaction item (`coin_purchases`, `gift_transactions`, `payout_requests`).
class ZevWalletTransaction {
  final String id;
  final ZevTransactionCategory category;
  final String title;
  final String subtitle;
  final int coinsAmount;
  final double? monetaryAmount;
  final String currency;
  final String status;
  final String? provider;
  final String? reference;
  final DateTime createdAt;

  const ZevWalletTransaction({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.coinsAmount,
    this.monetaryAmount,
    this.currency = 'USD',
    required this.status,
    this.provider,
    this.reference,
    required this.createdAt,
  });
}

enum ZevCheckoutPhase {
  idle,
  processing,
  awaitingVerification,
  pending,
  succeeded,
  canceled,
  failed,
}

class ZevCheckoutResult {
  final ZevCheckoutPhase phase;
  final String? message;
  final String? orderId;
  final int? coinsCredited;
  final int? bonusCoins;
  final int? newBalance;

  const ZevCheckoutResult({
    required this.phase,
    this.message,
    this.orderId,
    this.coinsCredited,
    this.bonusCoins,
    this.newBalance,
  });
}

/// PCI-compliant tokenized saved card metadata from `public.saved_payment_methods`.
/// Never contains raw card numbers or CVV.
class ZevSavedCard {
  final String id;
  final String stripePaymentMethodId;
  final String brand;
  final String last4;
  final int expMonth;
  final int expYear;
  final bool isDefault;

  const ZevSavedCard({
    required this.id,
    required this.stripePaymentMethodId,
    required this.brand,
    required this.last4,
    required this.expMonth,
    required this.expYear,
    this.isDefault = false,
  });

  String get displayBrand {
    if (brand.isEmpty) return 'Card';
    return brand[0].toUpperCase() + brand.substring(1).toLowerCase();
  }

  String get expiryFormatted =>
      '${expMonth.toString().padLeft(2, '0')}/${(expYear % 100).toString().padLeft(2, '0')}';

  factory ZevSavedCard.fromJson(Map<String, dynamic> json) {
    return ZevSavedCard(
      id: (json['id'] ?? '').toString(),
      stripePaymentMethodId: (json['stripe_payment_method_id'] ?? '').toString(),
      brand: (json['brand'] ?? 'card').toString(),
      last4: (json['last4'] ?? '0000').toString(),
      expMonth: (json['exp_month'] as num?)?.toInt() ?? 1,
      expYear: (json['exp_year'] as num?)?.toInt() ?? 2030,
      isDefault: json['is_default'] == true,
    );
  }
}
