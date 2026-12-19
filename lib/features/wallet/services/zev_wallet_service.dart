import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/api_client.dart';
import '../models/zev_wallet_models.dart';
import 'zev_currency_service.dart';

/// Production ZEV Native Wallet, Real-Time Sync & Payment Availability Engine.
///
/// Connects to the existing Supabase financial tables (`profiles`, `coin_packages`,
/// `coin_purchases`, `gift_transactions`, `payout_requests`) and `zev-pay`.
/// Never fabricates balances, packages, or client-side payment success.
class ZevWalletService extends ChangeNotifier {
  ZevWalletService._();
  static final ZevWalletService instance = ZevWalletService._();

  final SupabaseClient _client = Supabase.instance.client;
  final InAppPurchase _iap = InAppPurchase.instance;
  final Dio _payDio = Dio(
    BaseOptions(
      baseUrl: AppConfig.payBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      headers: const {'Content-Type': 'application/json'},
    ),
  );

  ZevWalletSummary _summary = const ZevWalletSummary();
  List<ZevCoinPackage> _packages = [];
  List<ZevWalletTransaction> _transactions = [];
  List<Map<String, dynamic>> _pendingPayouts = [];

  bool _isLoadingWallet = false;
  bool _isLoadingPackages = false;
  bool _isLoadingTransactions = false;
  String? _packagesError;
  String? _storeLoadNotice;

  bool _storeAvailable = false;
  bool _iapInitialized = false;
  final Map<String, ProductDetails> _storeProducts = {};
  final Set<String> _processingTxKeys = {};
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  RealtimeChannel? _profileChannel;
  RealtimeChannel? _purchasesChannel;
  RealtimeChannel? _payoutsChannel;

  final StreamController<ZevCheckoutResult> _checkoutEvents =
      StreamController<ZevCheckoutResult>.broadcast();

  ZevWalletSummary get summary => _summary;
  List<ZevCoinPackage> get packages => List.unmodifiable(_packages);
  List<ZevWalletTransaction> get transactions => List.unmodifiable(_transactions);
  List<Map<String, dynamic>> get pendingPayouts => List.unmodifiable(_pendingPayouts);

  bool get isLoadingWallet => _isLoadingWallet;
  bool get isLoadingPackages => _isLoadingPackages;
  bool get isLoadingTransactions => _isLoadingTransactions;
  String? get packagesError => _packagesError;
  String? get storeLoadNotice => _storeLoadNotice;
  bool get isStoreAvailable => _storeAvailable;
  Stream<ZevCheckoutResult> get checkoutEvents => _checkoutEvents.stream;

  String get currentPlatformKey {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    return 'web';
  }

  /// Centralized Payment Availability Engine.
  /// - iOS: Apple In-App Purchase (StoreKit) only for digital coins. Never shows Google Pay.
  /// - Android: Google Play Billing for digital coins. Never shows Apple Pay.
  /// - Web: Stripe (Card / Express Pay), PayPal, and Crypto (NOWPayments) via zev-pay.
  List<ZevAvailablePaymentMethod> availablePaymentMethodsFor(ZevCoinPackage pkg) {
    if (kIsWeb) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeCardOrWallet,
          title: 'Card / Apple Pay / Google Pay',
          subtitle: 'Instant encrypted checkout via ZEV Pay',
          isStoreNative: false,
          gatewayKey: 'stripe',
        ),
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.paypal,
          title: 'PayPal',
          subtitle: 'Instant Pay or Pay in 4',
          isStoreNative: false,
          gatewayKey: 'paypal',
        ),
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.nowpaymentsCrypto,
          title: 'Cryptocurrency (USDT / BTC / TON)',
          subtitle: 'TRC-20 & 100+ networks via NOWPayments',
          isStoreNative: false,
          gatewayKey: 'nowpayments',
        ),
      ];
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.appleIap,
          title: 'Apple App Store',
          subtitle: 'Face ID, Touch ID & Apple Account billing',
          isStoreNative: true,
          gatewayKey: 'apple_iap',
        ),
      ];
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.googlePlayBilling,
          title: 'Google Play',
          subtitle: 'Google Play Billing & regional wallets',
          isStoreNative: true,
          gatewayKey: 'google_play',
        ),
      ];
    }

    return const [
      ZevAvailablePaymentMethod(
        type: ZevPaymentMethodType.stripeCardOrWallet,
        title: 'ZEV Web Checkout',
        subtitle: 'Cards, PayPal & Crypto on pay.zevapp.com',
        isStoreNative: false,
        gatewayKey: 'stripe',
      ),
    ];
  }

  /// Initializes wallet data, IP-based EUR currency rates, dynamic packages, store SDK, and Realtime.
  Future<void> initialize() async {
    await ZevCurrencyService.instance.initialize();
    notifyListeners();
    await Future.wait([
      refreshWallet(),
      loadCoinPackages(),
    ]);
    _startRealtimeSync();
  }

  /// Fetches real-time user wallet balances and pending payout reserves from Supabase.
  Future<void> refreshWallet() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      _summary = const ZevWalletSummary();
      notifyListeners();
      return;
    }

    _isLoadingWallet = true;
    notifyListeners();

    try {
      final profileFuture = _client
          .from('profiles')
          .select('coins_balance, earnings_usd, earnings_coins')
          .eq('id', userId)
          .maybeSingle();

      final payoutsFuture = _client
          .from('payout_requests')
          .select('*')
          .eq('user_id', userId)
          .inFilter('status', ['pending', 'processing'])
          .order('created_at', ascending: false);

      final results = await Future.wait([profileFuture, payoutsFuture]);
      final profile = results[0] as Map<String, dynamic>?;
      final payouts = List<Map<String, dynamic>>.from(results[1] as List);

      double reservedUsd = 0.0;
      for (final p in payouts) {
        reservedUsd += (p['amount_usd'] as num?)?.toDouble() ?? 0.0;
      }

      _pendingPayouts = payouts;
      if (profile != null) {
        _summary = ZevWalletSummary(
          coinsBalance: (profile['coins_balance'] as num?)?.toInt() ?? 0,
          availableEarningsUsd: (profile['earnings_usd'] as num?)?.toDouble() ?? 0.0,
          creatorEarningsCoins: (profile['earnings_coins'] as num?)?.toInt() ?? 0,
          pendingEarningsUsd: reservedUsd,
          reservedPayoutUsd: reservedUsd,
        );
      }
    } catch (e) {
      debugPrint('[ZevWalletService] refreshWallet error: $e');
    } finally {
      _isLoadingWallet = false;
      notifyListeners();
    }
  }

  /// Fetches active coin packages strictly from `public.coin_packages` in Supabase,
  /// then enriches with localized StoreKit / Google Play Billing product pricing.
  Future<void> loadCoinPackages() async {
    _isLoadingPackages = true;
    _packagesError = null;
    notifyListeners();

    try {
      final rows = await _client
          .from('coin_packages')
          .select('*')
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('coins', ascending: true);

      final platform = currentPlatformKey;
      final parsed = List<Map<String, dynamic>>.from(rows)
          .map(ZevCoinPackage.fromJson)
          .where((pkg) =>
              pkg.coins > 0 &&
              pkg.usdPrice > 0 &&
              (pkg.platformAvailability.isEmpty ||
                  pkg.platformAvailability.contains(platform)))
          .toList();

      _packages = parsed;
      _packagesError = parsed.isEmpty
          ? 'No active coin packages are currently available.'
          : null;
    } catch (e) {
      debugPrint('[ZevWalletService] loadCoinPackages error: $e');
      _packagesError = 'Unable to load coin packages. Pull to refresh.';
    } finally {
      _isLoadingPackages = false;
      notifyListeners();
    }

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android) &&
        _packages.isNotEmpty) {
      await _initStoreBillingAndEnrichPackages();
    }
  }

  Future<void> _initStoreBillingAndEnrichPackages() async {
    if (!_iapInitialized) {
      _purchaseSub ??= _iap.purchaseStream.listen(
        _onStorePurchaseUpdates,
        onDone: () => _purchaseSub?.cancel(),
        onError: (Object err) {
          _checkoutEvents.add(
            ZevCheckoutResult(
              phase: ZevCheckoutPhase.failed,
              message: err.toString(),
            ),
          );
        },
      );
      _iapInitialized = true;
    }

    try {
      _storeAvailable = await _iap.isAvailable();
      if (!_storeAvailable) {
        _storeLoadNotice = defaultTargetPlatform == TargetPlatform.iOS
            ? 'App Store In-App Purchases are unavailable on this device.'
            : 'Google Play Billing is unavailable on this device.';
        notifyListeners();
        return;
      }

      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final productIds = _packages
          .expand((p) => p.candidateProductIds(isIos: isIos))
          .toSet();

      final response = await _iap.queryProductDetails(productIds);
      _storeProducts.clear();
      for (final details in response.productDetails) {
        _storeProducts[details.id] = details;
      }

      _packages = _packages.map((pkg) {
        ProductDetails? matched;
        for (final candidate in pkg.candidateProductIds(isIos: isIos)) {
          if (_storeProducts.containsKey(candidate)) {
            matched = _storeProducts[candidate];
            break;
          }
        }
        return pkg.copyWithStoreProduct(matched);
      }).toList();

      if (response.error != null) {
        _storeLoadNotice = response.error!.message;
      } else if (_storeProducts.isEmpty) {
        _storeLoadNotice = isIos
            ? 'Store products awaiting App Store Connect activation.'
            : 'Google Play products not returned yet. Install via Google Play Internal Testing & ensure products are Activated.';
      } else {
        _storeLoadNotice = null;
      }
    } catch (e) {
      _storeLoadNotice = e.toString();
      debugPrint('[ZevWalletService] Store billing query error: $e');
    }
    notifyListeners();
  }

  /// Starts a purchase for [pkg] using the selected [method].
  Future<void> startPurchase({
    required ZevCoinPackage pkg,
    required ZevAvailablePaymentMethod method,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      _checkoutEvents.add(
        const ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: 'Please sign in to purchase ZEV Coins.',
        ),
      );
      return;
    }

    if (method.isStoreNative) {
      await _startStoreNativePurchase(pkg, user.id);
    } else {
      await _startZevPayCheckout(pkg, method, user.id);
    }
  }

  Future<void> _startStoreNativePurchase(ZevCoinPackage pkg, String userId) async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final productId = isIos ? pkg.resolvedAppleProductId : pkg.resolvedGoogleProductId;

    if (!_storeAvailable) {
      await _initStoreBillingAndEnrichPackages();
    }

    ProductDetails? product = pkg.storeProduct;
    if (product == null) {
      for (final candidate in pkg.candidateProductIds(isIos: isIos)) {
        if (_storeProducts.containsKey(candidate)) {
          product = _storeProducts[candidate];
          break;
        }
      }
    }

    if (product == null) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: isIos
              ? 'This coin pack ($productId) is not yet active in App Store Connect.'
              : 'Google Play did not return "$productId" (or "${pkg.id}"). '
                'Ensure the product is Activated in Play Console and test from a Play Store Internal Testing install.',
        ),
      );
      return;
    }

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.processing,
        message: 'Opening store confirmation...',
      ),
    );

    try {
      final param = PurchaseParam(
        productDetails: product,
        applicationUserName: userId,
      );
      await _iap.buyConsumable(purchaseParam: param, autoConsume: isIos);
    } catch (e) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: e.toString(),
        ),
      );
    }
  }

  Future<void> restoreStorePurchases() async {
    if (kIsWeb) return;
    try {
      await _iap.restorePurchases();
    } catch (e) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: e.toString(),
        ),
      );
    }
  }

  Future<void> _onStorePurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _checkoutEvents.add(
            const ZevCheckoutResult(
              phase: ZevCheckoutPhase.pending,
              message: 'Payment is pending store confirmation...',
            ),
          );
          break;
        case PurchaseStatus.canceled:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          _checkoutEvents.add(
            const ZevCheckoutResult(
              phase: ZevCheckoutPhase.canceled,
              message: 'Purchase was cancelled.',
            ),
          );
          break;
        case PurchaseStatus.error:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          _checkoutEvents.add(
            ZevCheckoutResult(
              phase: ZevCheckoutPhase.failed,
              message: purchase.error?.message ?? 'Store purchase failed.',
            ),
          );
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _verifyAndCreditStorePurchase(purchase);
          break;
      }
    }
  }

  Future<void> _verifyAndCreditStorePurchase(PurchaseDetails purchase) async {
    final txKey =
        '${purchase.productID}:${purchase.purchaseID ?? purchase.transactionDate ?? ''}';
    if (!_processingTxKeys.add(txKey)) return;

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.awaitingVerification,
        message: 'Verifying purchase with ZEV servers...',
      ),
    );

    try {
      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final pkg = _packages.cast<ZevCoinPackage?>().firstWhere(
            (p) =>
                p != null &&
                p.candidateProductIds(isIos: isIos).contains(purchase.productID),
            orElse: () => null,
          );

      final txId = purchase.purchaseID?.trim();
      final purchaseToken = purchase.verificationData.serverVerificationData.trim();
      if ((txId == null || txId.isEmpty) && purchaseToken.isEmpty) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: 'Missing store transaction proof.',
          ),
        );
        return;
      }

      final packageKey = pkg?.id ?? purchase.productID;
      bool verified = false;
      String? verifyError;

      // 1. Primary: Strict server-side cryptographic / Store API verification via zev-pay
      final accessToken = _client.auth.currentSession?.accessToken;
      if (accessToken != null && accessToken.isNotEmpty) {
        try {
          final res = await _payDio.post(
            '/api/v1/coins/verify-store',
            options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
            data: {
              'platform': isIos ? 'ios' : 'android',
              'productId': purchase.productID,
              'packageKey': packageKey,
              'transactionId': txId ?? '',
              'purchaseToken': purchaseToken,
            },
          );
          final data = res.data is Map ? Map<String, dynamic>.from(res.data) : {};
          if (data['success'] == true || data['alreadyProcessed'] == true) {
            verified = true;
          } else {
            verifyError = data['error']?.toString();
          }
        } catch (e) {
          debugPrint('[ZevWalletService] zev-pay verify-store error: $e');
          if (e is DioException && e.response?.data is Map) {
            verifyError = (e.response!.data as Map)['error']?.toString();
          }
        }
      }

      // 2. Secondary (iOS only): zev-web Apple IAP verification endpoint
      if (!verified && isIos && txId != null && txId.isNotEmpty) {
        try {
          final res = await ApiClient.instance.post(
            '/api/v1/coins/apple-iap/verify',
            data: {
              'productId': purchase.productID,
              'packageKey': packageKey,
              'transactionId': txId,
              'receiptData': purchaseToken,
              'source': purchase.verificationData.source,
            },
          );
          if (res['ok'] == true || res['success'] == true) {
            verified = true;
          }
        } catch (e) {
          debugPrint('[ZevWalletService] zev-web apple-iap verify notice: $e');
        }
      }

      if (verified) {
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
        await refreshWallet();
        await loadTransactions();
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.succeeded,
            orderId: txId ?? purchase.productID,
            coinsCredited: pkg?.coins ?? 0,
            bonusCoins: pkg?.bonusCoins ?? 0,
            newBalance: _summary.coinsBalance,
            message: 'Coins verified & credited to your ZEV wallet!',
          ),
        );
      } else {
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: verifyError ??
                'Store payment received, awaiting server verification. Tap Restore to retry.',
          ),
        );
      }
    } finally {
      _processingTxKeys.remove(txKey);
    }
  }

  /// Launches server-validated `zev-pay` checkout for Web / eligible channels.
  Future<void> _startZevPayCheckout(
    ZevCoinPackage pkg,
    ZevAvailablePaymentMethod method,
    String userId,
  ) async {
    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.processing,
        message: 'Creating secure payment session...',
      ),
    );

    try {
      final token = _client.auth.currentSession?.accessToken;
      final res = await _payDio.post(
        '/api/v1/checkout',
        options: token != null
            ? Options(headers: {'Authorization': 'Bearer $token'})
            : null,
        data: {
          'target_user_id': userId,
          'package_id': pkg.id,
          'coins': pkg.totalCreditedCoins,
          'usd_amount': pkg.usdPrice,
          'gateway': method.gatewayKey,
        },
      );

      final data = res.data is Map ? Map<String, dynamic>.from(res.data) : {};
      final redirectUrl = (data['redirect_url'] ?? data['redirectUrl'] ?? '').toString();
      final orderId = (data['order_id'] ?? data['orderId'] ?? '').toString();

      if (redirectUrl.isEmpty) {
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: data['error']?.toString() ?? 'Unable to initialize checkout.',
          ),
        );
        return;
      }

      final launched = await launchUrlString(
        redirectUrl,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: 'Could not open checkout page.',
          ),
        );
        return;
      }

      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.pending,
          orderId: orderId,
          message:
              'Complete payment in the secure checkout window. Your balance will update automatically.',
        ),
      );
    } catch (e) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: 'Payment initialization failed: $e',
        ),
      );
    }
  }

  /// Loads unified transaction history across `coin_purchases`, `gift_transactions`, and `payout_requests`.
  Future<void> loadTransactions({int limit = 40}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    _isLoadingTransactions = true;
    notifyListeners();

    try {
      final purchasesFuture = _client
          .from('coin_purchases')
          .select('id, coins_amount, usd_amount, payment_gateway, payment_status, order_id, created_at')
          .or('user_id.eq.$userId,buyer_user_id.eq.$userId')
          .order('created_at', ascending: false)
          .limit(limit);

      final receivedGiftsFuture = _client
          .from('gift_transactions')
          .select('id, gift_name, coins_amount, receiver_coins, creator_usd, created_at, sender:profiles!gift_transactions_sender_id_fkey(username)')
          .eq('receiver_id', userId)
          .order('created_at', ascending: false)
          .limit(limit);

      final sentGiftsFuture = _client
          .from('gift_transactions')
          .select('id, gift_name, coins_amount, created_at, receiver:profiles!gift_transactions_receiver_id_fkey(username)')
          .eq('sender_id', userId)
          .order('created_at', ascending: false)
          .limit(limit);

      final payoutsFuture = _client
          .from('payout_requests')
          .select('id, coins_amount, amount_usd, payout_method, status, created_at')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(limit);

      final results = await Future.wait([
        purchasesFuture,
        receivedGiftsFuture,
        sentGiftsFuture,
        payoutsFuture,
      ]);

      final items = <ZevWalletTransaction>[];

      for (final row in List<Map<String, dynamic>>.from(results[0] as List)) {
        final status = (row['payment_status'] ?? 'pending').toString();
        items.add(
          ZevWalletTransaction(
            id: (row['id'] ?? '').toString(),
            category: ZevTransactionCategory.purchase,
            title: 'Coin Purchase',
            subtitle: (row['payment_gateway'] ?? 'ZEV Pay').toString(),
            coinsAmount: (row['coins_amount'] as num?)?.toInt() ?? 0,
            monetaryAmount: (row['usd_amount'] as num?)?.toDouble(),
            status: status,
            provider: row['payment_gateway']?.toString(),
            reference: row['order_id']?.toString(),
            createdAt: DateTime.tryParse((row['created_at'] ?? '').toString()) ??
                DateTime.now(),
          ),
        );
      }

      for (final row in List<Map<String, dynamic>>.from(results[1] as List)) {
        final sender = row['sender'] as Map<String, dynamic>?;
        final coins = (row['coins_amount'] as num?)?.toInt() ?? 0;
        final received = (row['receiver_coins'] as num?)?.toInt() ?? (coins * 0.4).floor();
        items.add(
          ZevWalletTransaction(
            id: 'rx_${row['id']}',
            category: ZevTransactionCategory.giftReceived,
            title: '${row['gift_name'] ?? 'Gift'} Received',
            subtitle: 'From @${sender?['username'] ?? 'viewer'}',
            coinsAmount: received,
            monetaryAmount: (row['creator_usd'] as num?)?.toDouble(),
            status: 'completed',
            provider: 'Creator Earnings',
            createdAt: DateTime.tryParse((row['created_at'] ?? '').toString()) ??
                DateTime.now(),
          ),
        );
      }

      for (final row in List<Map<String, dynamic>>.from(results[2] as List)) {
        final receiver = row['receiver'] as Map<String, dynamic>?;
        items.add(
          ZevWalletTransaction(
            id: 'tx_${row['id']}',
            category: ZevTransactionCategory.giftSent,
            title: '${row['gift_name'] ?? 'Gift'} Sent',
            subtitle: 'To @${receiver?['username'] ?? 'creator'}',
            coinsAmount: -((row['coins_amount'] as num?)?.toInt() ?? 0),
            status: 'completed',
            provider: 'ZEV Gifts',
            createdAt: DateTime.tryParse((row['created_at'] ?? '').toString()) ??
                DateTime.now(),
          ),
        );
      }

      for (final row in List<Map<String, dynamic>>.from(results[3] as List)) {
        items.add(
          ZevWalletTransaction(
            id: 'po_${row['id']}',
            category: ZevTransactionCategory.payout,
            title: 'Creator Payout',
            subtitle: (row['payout_method'] ?? 'Payout').toString(),
            coinsAmount: -((row['coins_amount'] as num?)?.toInt() ?? 0),
            monetaryAmount: (row['amount_usd'] as num?)?.toDouble(),
            status: (row['status'] ?? 'pending').toString(),
            provider: row['payout_method']?.toString(),
            createdAt: DateTime.tryParse((row['created_at'] ?? '').toString()) ??
                DateTime.now(),
          ),
        );
      }

      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _transactions = items;
    } catch (e) {
      debugPrint('[ZevWalletService] loadTransactions error: $e');
    } finally {
      _isLoadingTransactions = false;
      notifyListeners();
    }
  }

  /// Subscribes to Supabase Realtime for instant cross-platform wallet updates.
  void _startRealtimeSync() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    stopRealtimeSync();

    _profileChannel = _client.channel('wallet_profile_$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'profiles',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: userId,
        ),
        callback: (_) => refreshWallet(),
      )
      ..subscribe();

    _purchasesChannel = _client.channel('wallet_purchases_$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'coin_purchases',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (payload) {
          refreshWallet();
          loadTransactions();
          final newRecord = payload.newRecord;
          if (newRecord['payment_status'] == 'completed') {
            _checkoutEvents.add(
              ZevCheckoutResult(
                phase: ZevCheckoutPhase.succeeded,
                orderId: newRecord['order_id']?.toString(),
                coinsCredited: (newRecord['coins_amount'] as num?)?.toInt(),
                message: 'Payment confirmed and coins added to your wallet!',
              ),
            );
          }
        },
      )
      ..subscribe();

    _payoutsChannel = _client.channel('wallet_payouts_$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'payout_requests',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) {
          refreshWallet();
          loadTransactions();
        },
      )
      ..subscribe();
  }

  void stopRealtimeSync() {
    if (_profileChannel != null) {
      _client.removeChannel(_profileChannel!);
      _profileChannel = null;
    }
    if (_purchasesChannel != null) {
      _client.removeChannel(_purchasesChannel!);
      _purchasesChannel = null;
    }
    if (_payoutsChannel != null) {
      _client.removeChannel(_payoutsChannel!);
      _payoutsChannel = null;
    }
  }
}
