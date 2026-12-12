import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/zev_gift_model.dart';

/// Result object for a gift sending transaction.
class ZevGiftTransactionResult {
  final bool success;
  final String? transactionId;
  final ZevGiftModel gift;
  final String? loveNote;
  final int coinsSent;
  final int creatorCoinsReceived;
  final int newSenderBalance;
  final String? errorMessage;

  const ZevGiftTransactionResult({
    required this.success,
    this.transactionId,
    required this.gift,
    this.loveNote,
    required this.coinsSent,
    required this.creatorCoinsReceived,
    required this.newSenderBalance,
    this.errorMessage,
  });
}

/// Service handling virtual gift transactions, balances, and ledger queries.
class ZevGiftService {
  ZevGiftService._();
  static final ZevGiftService instance = ZevGiftService._();

  final SupabaseClient _client = Supabase.instance.client;

  String? get currentUserId => _client.auth.currentUser?.id;

  /// Fetches current user's coins balance from profiles.
  Future<int> fetchMyCoinBalance() async {
    final uid = currentUserId;
    if (uid == null) return 0;
    try {
      final res = await _client
          .from('profiles')
          .select('coins_balance')
          .eq('id', uid)
          .maybeSingle();
      if (res != null) {
        return (res['coins_balance'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      debugPrint('[ZevGiftService] Error fetching coin balance: $e');
    }
    return 0;
  }

  /// Sends a virtual gift to another user in chat.
  /// Calls atomic `send_live_gift` RPC which guarantees:
  /// - Row locking & balance verification
  /// - 40% to Creator Earnings (spendable/cashout)
  /// - 60% Platform Share
  /// - Insertion into public.gift_transactions
  Future<ZevGiftTransactionResult> sendChatGift({
    required String receiverId,
    required String conversationId,
    required ZevGiftModel gift,
    String? loveNote,
  }) async {
    final senderId = currentUserId;
    if (senderId == null) {
      return ZevGiftTransactionResult(
        success: false,
        gift: gift,
        loveNote: loveNote,
        coinsSent: 0,
        creatorCoinsReceived: 0,
        newSenderBalance: 0,
        errorMessage: 'Please sign in to your account first.',
      );
    }

    if (senderId == receiverId) {
      return ZevGiftTransactionResult(
        success: false,
        gift: gift,
        loveNote: loveNote,
        coinsSent: 0,
        creatorCoinsReceived: 0,
        newSenderBalance: 0,
        errorMessage: 'You cannot send a gift to yourself.',
      );
    }

    // 1. Verify current balance
    final currentBalance = await fetchMyCoinBalance();
    if (currentBalance < gift.coinPrice) {
      return ZevGiftTransactionResult(
        success: false,
        gift: gift,
        loveNote: loveNote,
        coinsSent: 0,
        creatorCoinsReceived: 0,
        newSenderBalance: currentBalance,
        errorMessage: 'Insufficient coins ($currentBalance available, ${gift.coinPrice} required).',
      );
    }

    try {
      // 2. Call Atomic RPC: send_live_gift
      final dynamic rpcRes = await _client.rpc(
        'send_live_gift',
        params: {
          'p_receiver_id': receiverId,
          'p_gift_name': gift.name,
          'p_gift_emoji': gift.iconEmoji,
          'p_coins': gift.coinPrice,
          'p_room_id': 'chat_$conversationId',
        },
      );

      final Map<String, dynamic> data = rpcRes is Map<String, dynamic>
          ? rpcRes
          : Map<String, dynamic>.from(rpcRes as Map);

      final txId = data['transaction_id']?.toString();
      final newSenderBal = (data['sender_coins_balance'] as num?)?.toInt() ??
          (currentBalance - gift.coinPrice);
      final creatorCoins = (data['creator_coins_received'] as num?)?.toInt() ??
          gift.creatorEarnedCoins;

      return ZevGiftTransactionResult(
        success: true,
        transactionId: txId,
        gift: gift,
        loveNote: loveNote,
        coinsSent: gift.coinPrice,
        creatorCoinsReceived: creatorCoins,
        newSenderBalance: newSenderBal,
      );
    } catch (e) {
      debugPrint('[ZevGiftService] RPC send_live_gift error: $e');

      // Fallback: If RPC call encounters issue, attempt direct balance deduction + insert
      try {
        final grossUsd = (gift.coinPrice * 0.01414);
        final creatorUsd = grossUsd * 0.40;
        final platformUsd = grossUsd - creatorUsd;
        final creatorCoins = gift.creatorEarnedCoins;

        // Deduct from sender
        await _client
            .from('profiles')
            .update({
              'coins_balance': currentBalance - gift.coinPrice,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', senderId);

        // Fetch receiver current balance
        final recProfile = await _client
            .from('profiles')
            .select('coins_balance, earnings_usd, earnings_coins')
            .eq('id', receiverId)
            .maybeSingle();

        if (recProfile != null) {
          final recCoins = (recProfile['coins_balance'] as num?)?.toInt() ?? 0;
          final recUsd = (recProfile['earnings_usd'] as num?)?.toDouble() ?? 0.0;
          final recEarnCoins =
              (recProfile['earnings_coins'] as num?)?.toInt() ?? 0;

          await _client
              .from('profiles')
              .update({
                'coins_balance': recCoins + creatorCoins,
                'earnings_usd': recUsd + creatorUsd,
                'earnings_coins': recEarnCoins + creatorCoins,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', receiverId);
        }

        // Insert into gift_transactions
        final insertRes = await _client
            .from('gift_transactions')
            .insert({
              'sender_id': senderId,
              'receiver_id': receiverId,
              'room_id': 'chat_$conversationId',
              'gift_name': gift.name,
              'gift_emoji': gift.iconEmoji,
              'coins_amount': gift.coinPrice,
              'gross_usd': grossUsd,
              'creator_usd': creatorUsd,
              'platform_usd': platformUsd,
              'status': 'completed',
            })
            .select('id')
            .maybeSingle();

        final fallbackTxId = insertRes?['id']?.toString();

        return ZevGiftTransactionResult(
          success: true,
          transactionId: fallbackTxId,
          gift: gift,
          loveNote: loveNote,
          coinsSent: gift.coinPrice,
          creatorCoinsReceived: creatorCoins,
          newSenderBalance: currentBalance - gift.coinPrice,
        );
      } catch (fallbackErr) {
        debugPrint('[ZevGiftService] Fallback error: $fallbackErr');
        return ZevGiftTransactionResult(
          success: false,
          gift: gift,
          loveNote: loveNote,
          coinsSent: 0,
          creatorCoinsReceived: 0,
          newSenderBalance: currentBalance,
          errorMessage: 'Failed to process gift transaction: $e',
        );
      }
    }
  }

  /// Fetches recent received gifts for a profile.
  Future<List<Map<String, dynamic>>> fetchUserReceivedGifts({
    String? userId,
    int limit = 40,
  }) async {
    final uid = userId ?? currentUserId;
    if (uid == null) return [];
    try {
      final res = await _client
          .from('gift_transactions')
          .select('*, sender:profiles!gift_transactions_sender_id_fkey(username, avatar_url, first_name)')
          .eq('receiver_id', uid)
          .order('created_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('[ZevGiftService] Error fetching received gifts: $e');
      return [];
    }
  }

  /// Calculates total received gifts count and total coins earned for a user.
  Future<Map<String, dynamic>> fetchGiftsSummary({String? userId}) async {
    final uid = userId ?? currentUserId;
    if (uid == null) {
      return {'total_gifts': 0, 'total_earned_coins': 0, 'earnings_usd': 0.0};
    }

    try {
      final profile = await _client
          .from('profiles')
          .select('earnings_coins, earnings_usd')
          .eq('id', uid)
          .maybeSingle();

      final gifts = await _client
          .from('gift_transactions')
          .select('coins_amount')
          .eq('receiver_id', uid);

      final totalCoins = (gifts as List).fold<int>(
        0,
        (acc, item) => acc + ((item['coins_amount'] as num?)?.toInt() ?? 0),
      );

      return {
        'total_gifts': gifts.length,
        'total_spent_by_senders': totalCoins,
        'total_earned_coins':
            (profile?['earnings_coins'] as num?)?.toInt() ?? (totalCoins * 0.4).floor(),
        'earnings_usd':
            (profile?['earnings_usd'] as num?)?.toDouble() ?? (totalCoins * 0.01414 * 0.4),
      };
    } catch (e) {
      debugPrint('[ZevGiftService] Error calculating gifts summary: $e');
      return {'total_gifts': 0, 'total_earned_coins': 0, 'earnings_usd': 0.0};
    }
  }
}
