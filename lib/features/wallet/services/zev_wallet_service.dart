import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../../core/config/app_config.dart';
import '../models/zev_wallet_models.dart';
import 'zev_currency_service.dart';

/// Production ZEV Native Wallet, Real-Time Sync & Store Billing Engine.
///
/// - Android: Google Play Billing ONLY (consumable one-time products, server-verified).
/// - iOS: Apple In-App Purchase (StoreKit) ONLY (consumable products, server-verified).
/// - Web: PayPal & Stripe Card ONLY via `zev-pay`.
class ZevWalletService extends ChangeNotifier {
  ZevWalletService._();
  static final ZevWalletService instance = ZevWalletService._();

  final SupabaseClient _client = Supabase.instance.client;
  final Dio _payDio = Dio(
    BaseOptions(
      baseUrl: AppConfig.payBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
      headers: const {'Content-Type': 'application/json'},
    ),
  );

  ZevWalletSummary _summary = const ZevWalletSummary();
  List<ZevCoinPackage> _packages = [];
  List<ZevWalletTransaction> _transactions = [];
  List<Map<String, dynamic>> _pendingPayouts = [];
  List<ZevSavedCard> _savedCards = [];

  bool _isLoadingWallet = false;
  bool _isLoadingPackages = false;
  bool _isLoadingTransactions = false;
  String? _packagesError;

  bool _storeBillingInitialized = false;
  bool _storeBillingAvailable = false;
  final Map<String, ProductDetails> _storeProducts = {};
  final Set<String> _verifyingStorePurchaseIds = {};
  StreamSubscription<List<PurchaseDetails>>? _storePurchaseSub;

  RealtimeChannel? _profileChannel;
  RealtimeChannel? _purchasesChannel;
  RealtimeChannel? _payoutsChannel;

  final StreamController<ZevCheckoutResult> _checkoutEvents =
      StreamController<ZevCheckoutResult>.broadcast();

  ZevWalletSummary get summary => _summary;
  List<ZevCoinPackage> get packages => List.unmodifiable(_packages);
  List<ZevWalletTransaction> get transactions => List.unmodifiable(_transactions);
  List<Map<String, dynamic>> get pendingPayouts =>
      List.unmodifiable(_pendingPayouts);
  List<ZevSavedCard> get savedCards => List.unmodifiable(_savedCards);

  bool get isLoadingWallet => _isLoadingWallet;
  bool get isLoadingPackages => _isLoadingPackages;
  bool get isLoadingTransactions => _isLoadingTransactions;
  String? get packagesError => _packagesError;
  String? get storeLoadNotice => null;
  bool get isPlatformPaySupported => _storeBillingAvailable;
  bool get isStoreBillingAvailable => _storeBillingAvailable;
  Stream<ZevCheckoutResult> get checkoutEvents => _checkoutEvents.stream;

  String get currentPlatformKey {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    return 'web';
  }

  /// Centralized Payment Availability Engine (Roadmap Section 1):
  /// - Android: Google Play Billing ONLY
  /// - iOS: Apple In-App Purchase (StoreKit) ONLY
  /// - Web: Credit/Debit Card (Stripe) & PayPal ONLY
  List<ZevAvailablePaymentMethod> availablePaymentMethodsFor(ZevCoinPackage pkg) {
    if (kIsWeb) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeCard,
          title: 'Credit or Debit Card (Stripe)',
          subtitle: 'Visa, Mastercard, Amex • 3D Secure',
          isStoreNative: false,
          gatewayKey: 'card',
        ),
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.paypal,
          title: 'PayPal',
          subtitle: 'Official PayPal Web Checkout',
          isStoreNative: false,
          gatewayKey: 'paypal',
        ),
      ];
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.appleInAppPurchase,
          title: 'Apple App Store',
          subtitle: 'Official Apple In-App Purchase',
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
          subtitle: 'Official Google Play Billing',
          isStoreNative: true,
          gatewayKey: 'google_play',
        ),
      ];
    }

    return const [
      ZevAvailablePaymentMethod(
        type: ZevPaymentMethodType.stripeCard,
        title: 'Credit or Debit Card (Stripe)',
        subtitle: 'Visa, Mastercard, Amex • 3D Secure',
        isStoreNative: false,
        gatewayKey: 'card',
      ),
      ZevAvailablePaymentMethod(
        type: ZevPaymentMethodType.paypal,
        title: 'PayPal',
        subtitle: 'Official PayPal Web Checkout',
        isStoreNative: false,
        gatewayKey: 'paypal',
      ),
    ];
  }

  /// Initializes currency service, Store Billing (iOS/Android), wallet data, packages, and Realtime.
  Future<void> initialize() async {
    await ZevCurrencyService.instance.initialize();
    notifyListeners();
    await Future.wait([
      refreshWallet(),
      loadCoinPackages(),
    ]);
    await _initStoreBilling();
    _startRealtimeSync();
  }

  Future<void> _initStoreBilling() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      if (!_storeBillingInitialized) {
        _storePurchaseSub?.cancel();
        _storePurchaseSub = InAppPurchase.instance.purchaseStream.listen(
          _handleStorePurchaseUpdates,
          onError: (Object e) {
            debugPrint('[ZevWalletService] Store purchase stream error: $e');
          },
        );
        _storeBillingInitialized = true;
      }

      _storeBillingAvailable = await InAppPurchase.instance.isAvailable();
      if (_storeBillingAvailable) {
        final productIds = <String>{};
        for (final pkg in _packages) {
          final id = defaultTargetPlatform == TargetPlatform.iOS
              ? pkg.appleProductId
              : pkg.googleProductId;
          if (id != null && id.isNotEmpty) {
            productIds.add(id);
          }
        }
        if (productIds.isEmpty) {
          productIds.addAll(const [
            'com.zevapp.coins.tier_70',
            'com.zevapp.coins.tier_350',
            'com.zevapp.coins.tier_700',
            'com.zevapp.coins.tier_1400',
            'com.zevapp.coins.tier_3500',
            'com.zevapp.coins.tier_7000',
            'com.zevapp.coins.tier_17500',
          ]);
        }

        final response = await InAppPurchase.instance.queryProductDetails(productIds);
        for (final pd in response.productDetails) {
          _storeProducts[pd.id] = pd;
        }
        if (_storeProducts.isNotEmpty) {
          _packages = _packages.map((p) {
            final storeId = defaultTargetPlatform == TargetPlatform.iOS
                ? p.appleProductId
                : p.googleProductId;
            final matched = storeId != null ? _storeProducts[storeId] : null;
            return matched != null ? p.copyWith(storeProduct: matched) : p;
          }).toList();
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[ZevWalletService] Store billing init notice: $e');
      _storeBillingAvailable = false;
    }
  }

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
  }

  Future<void> loadSavedCards() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      _savedCards = [];
      notifyListeners();
      return;
    }
    try {
      final rows = await _client
          .from('saved_payment_methods')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      _savedCards = List<Map<String, dynamic>>.from(rows)
          .map(ZevSavedCard.fromJson)
          .where((c) => c.stripePaymentMethodId.isNotEmpty)
          .toList();
      notifyListeners();
    } catch (e) {
      debugPrint('[ZevWalletService] loadSavedCards notice: $e');
    }
  }

  Future<void> deleteSavedCard(String id) async {
    try {
      await _client.from('saved_payment_methods').delete().eq('id', id);
      _savedCards.removeWhere((c) => c.id == id);
      notifyListeners();
    } catch (e) {
      debugPrint('[ZevWalletService] deleteSavedCard error: $e');
    }
  }

  Future<void> restoreStorePurchases() async {
    await refreshWallet();
    await loadTransactions();
    await loadSavedCards();
  }

  /// Starts a Stripe Native (Apple Pay, Google Pay, Card) or Web purchase for [pkg].
  Future<void> startPurchase({
    required ZevCoinPackage pkg,
    required ZevAvailablePaymentMethod method,
    bool saveCard = false,
    ZevSavedCard? savedCard,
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

    if (kIsWeb) {
      await _startZevPayWebCheckout(pkg, method, user.id);
      return;
    }

    if (method.type == ZevPaymentMethodType.appleInAppPurchase ||
        method.type == ZevPaymentMethodType.googlePlayBilling) {
      await _startStoreBillingPurchase(pkg, user.id);
      return;
    }

    await _startZevPayWebCheckout(pkg, method, user.id);
  }

  Future<void> _startStoreBillingPurchase(
    ZevCoinPackage pkg,
    String userId,
  ) async {
    if (!_storeBillingInitialized || _storeProducts.isEmpty) {
      await _initStoreBilling();
    }

    if (!_storeBillingAvailable) {
      _checkoutEvents.add(
        const ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: 'Store billing is currently unavailable on this device.',
        ),
      );
      return;
    }

    final productId = defaultTargetPlatform == TargetPlatform.iOS
        ? (pkg.appleProductId ?? 'com.zevapp.coins.${pkg.id}')
        : (pkg.googleProductId ?? 'com.zevapp.coins.${pkg.id}');
    final product = pkg.storeProduct ?? _storeProducts[productId];

    if (product == null) {
      _checkoutEvents.add(
        const ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: 'This coin package is not yet available from the store.',
        ),
      );
      return;
    }

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.processing,
        message: 'Opening official store checkout...',
      ),
    );

    try {
      final param = PurchaseParam(
        productDetails: product,
        applicationUserName: userId,
      );
      final started = await InAppPurchase.instance.buyConsumable(
        purchaseParam: param,
        autoConsume: false,
      );
      if (!started) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: 'Unable to launch store checkout. Please try again.',
          ),
        );
      }
    } catch (e) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  Future<void> _handleStorePurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.pending,
            message: 'Payment is pending approval. Coins will be credited automatically once confirmed.',
          ),
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.canceled) {
        if (purchase.pendingCompletePurchase) {
          await InAppPurchase.instance.completePurchase(purchase);
        }
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.canceled,
            message: 'Purchase cancelled.',
          ),
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.error) {
        if (purchase.pendingCompletePurchase) {
          await InAppPurchase.instance.completePurchase(purchase);
        }
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: purchase.error?.message ?? 'Store payment failed.',
          ),
        );
        continue;
      }

      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        await _verifyAndCompleteStorePurchase(purchase);
      }
    }
  }

  Future<void> _verifyAndCompleteStorePurchase(PurchaseDetails purchase) async {
    final key = '${purchase.productID}:${purchase.purchaseID ?? purchase.verificationData.serverVerificationData.hashCode}';
    if (_verifyingStorePurchaseIds.contains(key)) return;
    _verifyingStorePurchaseIds.add(key);

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.awaitingVerification,
        message: 'Verifying purchase with ZEV servers...',
      ),
    );

    try {
      final token = _client.auth.currentSession?.accessToken;
      if (token == null || token.isEmpty) {
        throw Exception('Please sign in to verify your purchase.');
      }

      final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      final res = await _payDio.post(
        '/api/v1/coins/verify-store',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        data: {
          'platform': platform,
          'productId': purchase.productID,
          'packageKey': purchase.productID.replaceFirst('com.zevapp.coins.', ''),
          'transactionId': purchase.purchaseID ?? '',
          'purchaseToken': purchase.verificationData.serverVerificationData,
        },
      );

      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
      if (data['success'] != true) {
        if (data['pending'] == true) {
          _checkoutEvents.add(
            const ZevCheckoutResult(
              phase: ZevCheckoutPhase.pending,
              message: 'Payment is pending confirmation. Your balance will update automatically.',
            ),
          );
          return;
        }
        throw Exception(data['error']?.toString() ?? 'Store verification failed.');
      }

      if (purchase.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(purchase);
      }

      await refreshWallet();
      await loadTransactions();

      final credited = (data['coinsCredited'] as num?)?.toInt() ?? 0;
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.succeeded,
          orderId: data['transactionId']?.toString(),
          coinsCredited: credited,
          newBalance: (data['newBalance'] as num?)?.toInt() ?? _summary.coinsBalance,
          message: 'Coins credited to your ZEV wallet!',
        ),
      );
    } catch (e) {
      _checkoutEvents.add(
        ZevCheckoutResult(
          phase: ZevCheckoutPhase.failed,
          message: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
    } finally {
      _verifyingStorePurchaseIds.remove(key);
    }
  }

  Future<void> _startZevPayWebCheckout(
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

      final Map<String, dynamic> data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{};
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
