import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_client.dart';

class ZevCoinIapPackage {
  final String productId;
  final String packageKey;
  final int coins;
  final String fallbackPrice;
  final String? badge;

  const ZevCoinIapPackage({
    required this.productId,
    required this.packageKey,
    required this.coins,
    required this.fallbackPrice,
    this.badge,
  });
}

enum ZevStoreKitPurchaseEventType {
  purchasing,
  credited,
  restored,
  canceled,
  error,
  storeUnavailable,
}

class ZevStoreKitPurchaseEvent {
  final ZevStoreKitPurchaseEventType type;
  final String? productId;
  final int? coinsCredited;
  final String? message;

  const ZevStoreKitPurchaseEvent({
    required this.type,
    this.productId,
    this.coinsCredited,
    this.message,
  });
}

/// Apple StoreKit In-App Purchase service for ZEV digital coins on iOS.
/// Android and Web continue to use their existing web/native billing flows.
class ZevStoreKitService {
  ZevStoreKitService._();
  static final ZevStoreKitService instance = ZevStoreKitService._();

  /// App Store Connect consumable product IDs mapped to `public.coin_packages`.
  static const List<ZevCoinIapPackage> catalog = [
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_70',
      packageKey: 'tier_70',
      coins: 70,
      fallbackPrice: '\$0.99',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_350',
      packageKey: 'tier_350',
      coins: 350,
      fallbackPrice: '\$4.99',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_700',
      packageKey: 'tier_700',
      coins: 700,
      fallbackPrice: '\$9.99',
      badge: 'MOST POPULAR',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_1400',
      packageKey: 'tier_1400',
      coins: 1400,
      fallbackPrice: '\$18.99',
      badge: 'CREATOR CHOICE',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_3500',
      packageKey: 'tier_3500',
      coins: 3500,
      fallbackPrice: '\$44.99',
      badge: 'VIP STREAMER',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_7000',
      packageKey: 'tier_7000',
      coins: 7000,
      fallbackPrice: '\$84.99',
      badge: 'ELITE PRO',
    ),
    ZevCoinIapPackage(
      productId: 'com.zevapp.coins.tier_17500',
      packageKey: 'tier_17500',
      coins: 17500,
      fallbackPrice: '\$199.99',
      badge: 'MAX SAVINGS',
    ),
  ];

  static bool get isIosStoreKitSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  final InAppPurchase _iap = InAppPurchase.instance;
  final StreamController<ZevStoreKitPurchaseEvent> _eventsController =
      StreamController<ZevStoreKitPurchaseEvent>.broadcast();

  Stream<ZevStoreKitPurchaseEvent> get events => _eventsController.stream;

  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  bool _initialized = false;
  bool _storeAvailable = false;
  String? _loadError;
  final Map<String, ProductDetails> _productsById = {};
  final Set<String> _processingPurchaseIds = {};

  bool get isInitialized => _initialized;
  bool get isStoreAvailable => _storeAvailable;
  String? get loadError => _loadError;
  Map<String, ProductDetails> get productsById => Map.unmodifiable(_productsById);

  ProductDetails? productForId(String productId) => _productsById[productId];

  static ZevCoinIapPackage? findPackageByProductId(String productId) {
    for (final pkg in catalog) {
      if (pkg.productId == productId) return pkg;
    }
    return null;
  }

  Future<void> init() async {
    if (!isIosStoreKitSupported) return;
    if (!_initialized) {
      _purchaseSub ??= _iap.purchaseStream.listen(
        _onPurchaseUpdates,
        onDone: () => _purchaseSub?.cancel(),
        onError: (Object error) {
          debugPrint('[ZevStoreKitService] Purchase stream error: $error');
          _eventsController.add(
            ZevStoreKitPurchaseEvent(
              type: ZevStoreKitPurchaseEventType.error,
              message: error.toString(),
            ),
          );
        },
      );
      _initialized = true;
    }
    await reloadProducts();
  }

  Future<void> reloadProducts() async {
    if (!isIosStoreKitSupported) return;
    try {
      _storeAvailable = await _iap.isAvailable();
      if (!_storeAvailable) {
        _loadError = 'App Store In-App Purchases are currently unavailable on this device.';
        return;
      }

      final ids = catalog.map((e) => e.productId).toSet();
      final response = await _iap.queryProductDetails(ids);

      _productsById.clear();
      for (final p in response.productDetails) {
        _productsById[p.id] = p;
      }

      if (response.error != null) {
        _loadError = response.error!.message;
      } else if (_productsById.isEmpty) {
        _loadError = 'Coin packages are awaiting App Store Connect product activation.';
      } else {
        _loadError = null;
      }
    } catch (e) {
      _loadError = e.toString();
      debugPrint('[ZevStoreKitService] reloadProducts error: $e');
    }
  }

  Future<void> buyCoinPackage(ZevCoinIapPackage pkg) async {
    if (!isIosStoreKitSupported) return;
    await init();

    if (!_storeAvailable) {
      _eventsController.add(
        const ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.storeUnavailable,
          message: 'App Store purchases are unavailable on this device.',
        ),
      );
      return;
    }

    final product = _productsById[pkg.productId];
    if (product == null) {
      _eventsController.add(
        ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.storeUnavailable,
          productId: pkg.productId,
          message:
              'This coin pack is not yet active in App Store Connect (${pkg.productId}).',
        ),
      );
      return;
    }

    final uid = Supabase.instance.client.auth.currentUser?.id;
    final param = PurchaseParam(
      productDetails: product,
      applicationUserName: uid,
    );

    _eventsController.add(
      ZevStoreKitPurchaseEvent(
        type: ZevStoreKitPurchaseEventType.purchasing,
        productId: pkg.productId,
      ),
    );

    try {
      await _iap.buyConsumable(purchaseParam: param, autoConsume: true);
    } catch (e) {
      _eventsController.add(
        ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.error,
          productId: pkg.productId,
          message: e.toString(),
        ),
      );
    }
  }

  Future<void> restorePurchases() async {
    if (!isIosStoreKitSupported) return;
    await init();
    if (!_storeAvailable) {
      _eventsController.add(
        const ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.storeUnavailable,
          message: 'App Store is unavailable on this device.',
        ),
      );
      return;
    }
    try {
      await _iap.restorePurchases();
      _eventsController.add(
        const ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.restored,
          message: 'Completed App Store purchase check.',
        ),
      );
    } catch (e) {
      _eventsController.add(
        ZevStoreKitPurchaseEvent(
          type: ZevStoreKitPurchaseEventType.error,
          message: e.toString(),
        ),
      );
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _eventsController.add(
            ZevStoreKitPurchaseEvent(
              type: ZevStoreKitPurchaseEventType.purchasing,
              productId: purchase.productID,
            ),
          );
          break;
        case PurchaseStatus.canceled:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          _eventsController.add(
            ZevStoreKitPurchaseEvent(
              type: ZevStoreKitPurchaseEventType.canceled,
              productId: purchase.productID,
            ),
          );
          break;
        case PurchaseStatus.error:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          _eventsController.add(
            ZevStoreKitPurchaseEvent(
              type: ZevStoreKitPurchaseEventType.error,
              productId: purchase.productID,
              message: purchase.error?.message ?? 'App Store purchase failed.',
            ),
          );
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _verifyAndCreditPurchase(purchase);
          break;
      }
    }
  }

  Future<void> _verifyAndCreditPurchase(PurchaseDetails purchase) async {
    final txKey =
        '${purchase.productID}:${purchase.purchaseID ?? purchase.transactionDate ?? ''}';
    if (!_processingPurchaseIds.add(txKey)) return;

    try {
      final pkg = findPackageByProductId(purchase.productID);
      final verified = await _submitServerVerification(purchase, pkg);

      if (verified) {
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
        _eventsController.add(
          ZevStoreKitPurchaseEvent(
            type: ZevStoreKitPurchaseEventType.credited,
            productId: purchase.productID,
            coinsCredited: pkg?.coins ?? 0,
            message:
                'Added ${pkg?.coins ?? 0} ZEV Coins via App Store In-App Purchase.',
          ),
        );
      } else {
        _eventsController.add(
          ZevStoreKitPurchaseEvent(
            type: ZevStoreKitPurchaseEventType.error,
            productId: purchase.productID,
            message:
                'Purchase received by Apple, but server verification is pending. Tap Restore Purchases to retry.',
          ),
        );
      }
    } finally {
      _processingPurchaseIds.remove(txKey);
    }
  }

  Future<bool> _submitServerVerification(
    PurchaseDetails purchase,
    ZevCoinIapPackage? pkg,
  ) async {
    final txId = purchase.purchaseID?.trim();
    if (txId == null || txId.isEmpty) return false;

    final receiptData = purchase.verificationData.serverVerificationData;
    final packageKey = pkg?.packageKey ?? purchase.productID;

    // 1. Primary: verify receipt via zev-web backend API if deployed
    try {
      final res = await ApiClient.instance.post(
        '/api/v1/coins/apple-iap/verify',
        data: {
          'productId': purchase.productID,
          'packageKey': packageKey,
          'transactionId': txId,
          'receiptData': receiptData,
          'source': purchase.verificationData.source,
        },
      );
      if (res['ok'] == true || res['success'] == true) {
        return true;
      }
    } catch (e) {
      debugPrint('[ZevStoreKitService] Backend verify fallback notice: $e');
    }

    // 2. Secondary: idempotent Supabase RPC `credit_apple_iap_coins`
    try {
      final rpcRes = await Supabase.instance.client.rpc(
        'credit_apple_iap_coins',
        params: {
          'p_transaction_id': txId,
          'p_product_id': purchase.productID,
          'p_package_key': packageKey,
          'p_receipt_data': receiptData,
        },
      );
      if (rpcRes is Map && (rpcRes['success'] == true || rpcRes['already_processed'] == true)) {
        return true;
      }
    } catch (rpcErr) {
      debugPrint('[ZevStoreKitService] RPC verify error: $rpcErr');
    }

    return false;
  }

  void dispose() {
    _purchaseSub?.cancel();
    _purchaseSub = null;
    _eventsController.close();
  }
}
