import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../../core/config/app_config.dart';
import '../models/zev_wallet_models.dart';
import 'zev_currency_service.dart';

/// Production ZEV Native Wallet, Real-Time Sync & Stripe Payment Engine.
///
/// Connects to the existing Supabase financial tables (`profiles`, `coin_packages`,
/// `coin_purchases`, `gift_transactions`, `payout_requests`) and `zev-pay`.
/// Uses Stripe Native SDK for Apple Pay (iOS), Google Pay (Android), and
/// custom ZEV-styled Card payments with server-authoritative PaymentIntents.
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

  bool _stripeInitialized = false;
  bool _platformPaySupported = false;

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
  bool get isPlatformPaySupported => _platformPaySupported;
  Stream<ZevCheckoutResult> get checkoutEvents => _checkoutEvents.stream;

  String get currentPlatformKey {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    return 'web';
  }

  /// Centralized Payment Availability Engine (Stripe Apple Pay, Stripe Google Pay, Stripe Card & Web).
  List<ZevAvailablePaymentMethod> availablePaymentMethodsFor(ZevCoinPackage pkg) {
    if (kIsWeb) {
      return const [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeCard,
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
      return [
        ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeApplePay,
          title: 'Apple Pay',
          subtitle: _platformPaySupported
              ? 'Express checkout with Face ID or Touch ID'
              : 'Tap to pay or add a card in Apple Wallet',
          isStoreNative: true,
          gatewayKey: 'Stripe Apple Pay',
        ),
        const ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeCard,
          title: 'Credit or Debit Card',
          subtitle: 'Visa, Mastercard, Amex • 3D Secure',
          isStoreNative: false,
          gatewayKey: 'Stripe Card',
        ),
      ];
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return [
        if (_platformPaySupported)
          const ZevAvailablePaymentMethod(
            type: ZevPaymentMethodType.stripeGooglePay,
            title: 'Google Pay',
            subtitle: 'Express checkout with Google Wallet',
            isStoreNative: true,
            gatewayKey: 'Stripe Google Pay',
          ),
        const ZevAvailablePaymentMethod(
          type: ZevPaymentMethodType.stripeCard,
          title: 'Credit or Debit Card',
          subtitle: 'Visa, Mastercard, Amex • 3D Secure',
          isStoreNative: false,
          gatewayKey: 'Stripe Card',
        ),
      ];
    }

    return const [
      ZevAvailablePaymentMethod(
        type: ZevPaymentMethodType.stripeCard,
        title: 'ZEV Web Checkout',
        subtitle: 'Cards, PayPal & Crypto on pay.zevapp.com',
        isStoreNative: false,
        gatewayKey: 'stripe',
      ),
    ];
  }

  /// Initializes currency service, Stripe Native SDK, wallet data, packages, and Realtime.
  Future<void> initialize() async {
    await ZevCurrencyService.instance.initialize();
    notifyListeners();
    await Future.wait([
      _initStripeSdk(),
      refreshWallet(),
      loadCoinPackages(),
      loadSavedCards(),
    ]);
    _startRealtimeSync();
  }

  Future<void> _initStripeSdk() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      if (!_stripeInitialized) {
        Stripe.publishableKey = AppConfig.stripePublishableKey;
        Stripe.merchantIdentifier = AppConfig.appleMerchantId;
        await Stripe.instance.applySettings();
        _stripeInitialized = true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        _platformPaySupported = await Stripe.instance.isPlatformPaySupported();
      } else {
        _platformPaySupported = await Stripe.instance.isPlatformPaySupported(
          googlePay: const IsGooglePaySupportedParams(
            testEnv: AppConfig.googlePayTestMode,
          ),
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[ZevWalletService] Stripe SDK init notice: $e');
      _platformPaySupported = false;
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

    if (method.type == ZevPaymentMethodType.stripeApplePay ||
        method.type == ZevPaymentMethodType.stripeGooglePay) {
      await _startStripePlatformPay(pkg, method);
      return;
    }

    if (method.type == ZevPaymentMethodType.stripeCard) {
      await _startStripeCardPayment(
        pkg,
        method,
        saveCard: saveCard,
        savedCard: savedCard,
      );
      return;
    }

    await _startZevPayWebCheckout(pkg, method, user.id);
  }

  Future<Map<String, dynamic>> _createMobilePaymentIntent(
    ZevCoinPackage pkg,
    String gatewayLabel, {
    bool saveCard = false,
    String? savedPaymentMethodId,
  }) async {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception('Authentication session expired. Please sign in again.');
    }

    final idempotencyKey =
        'zev_${pkg.id}_${DateTime.now().millisecondsSinceEpoch}';

    final res = await _payDio.post(
      '/api/v1/checkout/mobile-intent',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'package_id': pkg.id,
        'gateway': gatewayLabel,
        'idempotency_key': idempotencyKey,
        'save_card': saveCard,
        if (savedPaymentMethodId != null && savedPaymentMethodId.isNotEmpty)
          'saved_payment_method_id': savedPaymentMethodId,
      },
    );

    final Map<String, dynamic> data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{};
    if (data['success'] != true || (data['clientSecret'] ?? '').toString().isEmpty) {
      throw Exception(data['error']?.toString() ?? 'Failed to initialize payment.');
    }
    return data;
  }

  Future<void> _startStripePlatformPay(
    ZevCoinPackage pkg,
    ZevAvailablePaymentMethod method,
  ) async {
    if (!_stripeInitialized) await _initStripeSdk();

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.processing,
        message: 'Preparing secure wallet checkout...',
      ),
    );

    try {
      final intent = await _createMobilePaymentIntent(pkg, method.gatewayKey);
      final clientSecret = intent['clientSecret'].toString();
      final orderId = intent['orderId']?.toString() ?? '';
      final amountUsd = (intent['amount'] as num?)?.toDouble() ?? pkg.usdPrice;

      final isApplePay = method.type == ZevPaymentMethodType.stripeApplePay;
      final confirmParams = isApplePay
          ? PlatformPayConfirmParams.applePay(
              applePay: ApplePayParams(
                cartItems: [
                  ApplePayCartSummaryItem.immediate(
                    label: '${pkg.totalCreditedCoins} ZEV Coins',
                    amount: amountUsd.toStringAsFixed(2),
                  ),
                ],
                merchantCountryCode: AppConfig.merchantCountryCode,
                currencyCode: 'USD',
              ),
            )
          : PlatformPayConfirmParams.googlePay(
              googlePay: GooglePayParams(
                merchantCountryCode: AppConfig.merchantCountryCode,
                currencyCode: 'USD',
                merchantName: 'ZEV',
                testEnv: AppConfig.googlePayTestMode,
              ),
            );

      await Stripe.instance.confirmPlatformPayPaymentIntent(
        clientSecret: clientSecret,
        confirmParams: confirmParams,
      );

      await _awaitWebhookCreditConfirmation(orderId: orderId, pkg: pkg);
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.canceled,
            message: 'Payment was cancelled.',
          ),
        );
      } else {
        final rawMsg =
            e.error.localizedMessage ?? e.error.message ?? 'Payment failed.';
        final isMerchantUnregistered = rawMsg.contains('405') ||
            rawMsg.contains('OR_BIBED_11') ||
            rawMsg.contains('pay.google.com/business/console');
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: isMerchantUnregistered
                ? 'Google Pay is awaiting merchant verification on Google Pay Console for this Android app. Please select Credit or Debit Card below to pay instantly.'
                : rawMsg,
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

  Future<void> _startStripeCardPayment(
    ZevCoinPackage pkg,
    ZevAvailablePaymentMethod method, {
    bool saveCard = false,
    ZevSavedCard? savedCard,
  }) async {
    if (!_stripeInitialized) await _initStripeSdk();

    _checkoutEvents.add(
      const ZevCheckoutResult(
        phase: ZevCheckoutPhase.processing,
        message: 'Verifying your card with ZEV...',
      ),
    );

    try {
      final intent = await _createMobilePaymentIntent(
        pkg,
        method.gatewayKey,
        saveCard: saveCard && savedCard == null,
        savedPaymentMethodId: savedCard?.stripePaymentMethodId,
      );
      final clientSecret = intent['clientSecret'].toString();
      final orderId = intent['orderId']?.toString() ?? '';

      if (savedCard != null) {
        await Stripe.instance.confirmPayment(
          paymentIntentClientSecret: clientSecret,
          data: PaymentMethodParams.cardFromMethodId(
            paymentMethodData: PaymentMethodDataCardFromMethod(
              paymentMethodId: savedCard.stripePaymentMethodId,
            ),
          ),
        );
      } else {
        await Stripe.instance.confirmPayment(
          paymentIntentClientSecret: clientSecret,
          data: const PaymentMethodParams.card(
            paymentMethodData: PaymentMethodData(),
          ),
        );
      }

      await _awaitWebhookCreditConfirmation(orderId: orderId, pkg: pkg);
      if (saveCard) {
        await loadSavedCards();
      }
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) {
        _checkoutEvents.add(
          const ZevCheckoutResult(
            phase: ZevCheckoutPhase.canceled,
            message: 'Card payment cancelled.',
          ),
        );
      } else {
        _checkoutEvents.add(
          ZevCheckoutResult(
            phase: ZevCheckoutPhase.failed,
            message: e.error.localizedMessage ?? e.error.message ?? 'Card payment failed.',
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

  /// Waits for Stripe webhook to record `completed` in `coin_purchases` and credit `profiles`.
  Future<void> _awaitWebhookCreditConfirmation({
    required String orderId,
    required ZevCoinPackage pkg,
  }) async {
    _checkoutEvents.add(
      ZevCheckoutResult(
        phase: ZevCheckoutPhase.awaitingVerification,
        orderId: orderId,
        message: 'Confirming payment with ZEV servers...',
      ),
    );

    for (int i = 0; i < 8; i++) {
      try {
        final row = await _client
            .from('coin_purchases')
            .select('payment_status, coins_amount')
            .eq('order_id', orderId)
            .maybeSingle();

        if (row != null && row['payment_status'] == 'completed') {
          await refreshWallet();
          await loadTransactions();
          _checkoutEvents.add(
            ZevCheckoutResult(
              phase: ZevCheckoutPhase.succeeded,
              orderId: orderId,
              coinsCredited: pkg.coins,
              bonusCoins: pkg.bonusCoins,
              newBalance: _summary.coinsBalance,
              message: 'Coins credited to your ZEV wallet!',
            ),
          );
          return;
        }
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 900));
    }

    await refreshWallet();
    await loadTransactions();
    _checkoutEvents.add(
      ZevCheckoutResult(
        phase: ZevCheckoutPhase.pending,
        orderId: orderId,
        message: 'Payment submitted! Your balance will update automatically in a moment.',
      ),
    );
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
