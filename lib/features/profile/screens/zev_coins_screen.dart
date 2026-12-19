import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/utils/responsive_layout_helper.dart';
import '../../../core/utils/web_url_helper.dart';
import '../../../core/widgets/zev_coin_icon.dart';
import '../../main_navigation/screens/zev_main_layout.dart';
import '../../main_navigation/widgets/zev_desktop_sidebar.dart';
import '../../wallet/models/zev_wallet_models.dart';
import '../../wallet/services/zev_currency_service.dart';
import '../../wallet/services/zev_wallet_service.dart';
import '../../wallet/widgets/zev_coin_checkout_sheet.dart';
import '../../wallet/widgets/zev_transaction_history_sheet.dart';
import 'zev_payout_screen.dart';

class ZevCoinsScreen extends StatefulWidget {
  final Map<String, dynamic>? userProfile;
  final int initialTabIndex;

  const ZevCoinsScreen({super.key, this.userProfile, this.initialTabIndex = 0});

  static Future<void> open(
    BuildContext context, {
    Map<String, dynamic>? userProfile,
    int initialTab = 0,
  }) {
    if (kIsWeb) setBrowserUrl('/coins');
    if (ZevMainLayout.desktopContentNavKey.currentState != null) {
      return ZevMainLayout.desktopContentNavKey.currentState!.push(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/coins'),
          builder: (_) => ZevCoinsScreen(
            userProfile: userProfile,
            initialTabIndex: initialTab,
          ),
        ),
      );
    }
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/coins'),
        builder: (_) => ZevCoinsScreen(
          userProfile: userProfile,
          initialTabIndex: initialTab,
        ),
      ),
    );
  }

  @override
  State<ZevCoinsScreen> createState() => _ZevCoinsScreenState();
}

class _ZevCoinsScreenState extends State<ZevCoinsScreen>
    with WidgetsBindingObserver {
  final ZevWalletService _wallet = ZevWalletService.instance;
  final NumberFormat _numFormat = NumberFormat('#,##0');

  String? _selectedPackageId;

  bool get _isDark => mounted && Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wallet.addListener(_onWalletUpdated);
    _wallet.initialize();

    if (widget.initialTabIndex == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigateToPayout();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wallet.removeListener(_onWalletUpdated);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _wallet.refreshWallet();
      _wallet.loadTransactions();
    }
  }

  void _onWalletUpdated() {
    if (!mounted) return;
    final pkgs = _wallet.packages;
    if (_selectedPackageId == null && pkgs.isNotEmpty) {
      final popular = pkgs.cast<ZevCoinPackage?>().firstWhere(
            (p) => p?.isPopular == true,
            orElse: () => pkgs.first,
          );
      _selectedPackageId = popular?.id;
    }
    setState(() {});
  }

  ZevCoinPackage? get _selectedPackage {
    final pkgs = _wallet.packages;
    if (pkgs.isEmpty) return null;
    return pkgs.cast<ZevCoinPackage?>().firstWhere(
          (p) => p?.id == _selectedPackageId,
          orElse: () => pkgs.first,
        );
  }

  Future<void> _navigateToPayout({int initialTab = 0}) async {
    final summary = _wallet.summary;
    final changed = await ZevPayoutScreen.open(
      context,
      currentEarningsUsd: summary.availableEarningsUsd,
      totalEarningsCoins: summary.coinsBalance,
      initialTab: initialTab,
    );
    if (changed == true || mounted) {
      await _wallet.refreshWallet();
    }
  }

  void _openTransactionHistory() {
    HapticFeedback.lightImpact();
    ZevTransactionHistorySheet.show(context);
  }

  void _openCheckout() {
    final pkg = _selectedPackage;
    if (pkg == null) return;
    ZevCoinCheckoutSheet.show(
      context,
      package: pkg,
      onViewTransactions: _openTransactionHistory,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 720;
    final isDark = _isDark;

    final mainScaffold = Scaffold(
      backgroundColor: isDark ? ZevColors.darkCanvas : const Color(0xFFF3F6FB),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: AppBar(
              backgroundColor: isDark
                  ? ZevColors.darkCanvas.withValues(alpha: 0.88)
                  : Colors.white.withValues(alpha: 0.86),
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              leading: IconButton(
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                  size: 20,
                ),
                onPressed: () => Navigator.pop(context),
              ),
              title: Text(
                'Coins',
                style: TextStyle(
                  color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                  letterSpacing: -0.3,
                ),
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: Icon(
                    Icons.receipt_long_rounded,
                    color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                    size: 22,
                  ),
                  tooltip: 'Transaction History',
                  onPressed: _openTransactionHistory,
                ),
                IconButton(
                  icon: Icon(
                    Icons.refresh_rounded,
                    color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
                    size: 21,
                  ),
                  tooltip: 'Refresh',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    _wallet.refreshWallet();
                    _wallet.loadCoinPackages();
                  },
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Subtle ambient brand glow matching ZEV design language
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF0B0F19),
                          Color(0xFF101726),
                          Color(0xFF0B0F19),
                        ]
                      : const [
                          Color(0xFFF5F8FC),
                          Color(0xFFEFF4FB),
                          Color(0xFFF7FAFE),
                        ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -20,
            right: -50,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    ZevColors.primaryBlue.withValues(alpha: isDark ? 0.08 : 0.14),
                    ZevColors.primaryBlue.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: RefreshIndicator(
              color: ZevColors.primaryBlue,
              onRefresh: () async {
                await Future.wait([
                  _wallet.refreshWallet(),
                  _wallet.loadCoinPackages(),
                ]);
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: ZevResponsive.horizontalPadding(
                    context,
                    compact: 16,
                    regular: 20,
                    large: 24,
                  ),
                  vertical: 14,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildBalanceCard(isDark),
                        const SizedBox(height: 14),
                        _buildPayoutButton(isDark),
                        const SizedBox(height: 22),
                        _buildRechargeSection(isDark),
                        const SizedBox(height: 20),
                        _buildSecurityAndSupportFooter(isDark),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final isInsideMainLayout =
        ZevMainLayout.desktopContentNavKey.currentContext != null;
    if (!isDesktop || isInsideMainLayout) {
      return mainScaffold;
    }

    return Scaffold(
      backgroundColor: isDark ? ZevColors.darkCanvas : const Color(0xFFF1F5F9),
      body: Row(
        children: [
          ZevDesktopSidebar(
            activeIndex: 15,
            isExpanded: screenWidth >= 960,
            onTabSelected: (idx) {
              if (Navigator.canPop(context)) {
                Navigator.of(context).pop();
                ZevMainLayout.switchTab(idx);
              } else {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => ZevMainLayout(initialIndex: idx),
                  ),
                  (route) => false,
                );
              }
            },
          ),
          Expanded(child: mainScaffold),
        ],
      ),
    );
  }

  /// Large, visually premium balance card using ZEV's blue gradient & Glossy ZEV Coin Emblem.
  Widget _buildBalanceCard(bool isDark) {
    final summary = _wallet.summary;
    final isLoading = _wallet.isLoadingWallet;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF132238), Color(0xFF0E1726)]
              : const [Color(0xFF080D1A), Color(0xFF15294B)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: ZevColors.primaryBlue.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: ZevColors.primaryBlue.withValues(alpha: isDark ? 0.14 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ZevCoinIcon(size: 46, showGlow: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total coin balance',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    isLoading
                        ? Container(
                            width: 130,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          )
                        : TweenAnimationBuilder<int>(
                            tween: IntTween(begin: 0, end: summary.coinsBalance),
                            duration: const Duration(milliseconds: 450),
                            builder: (_, val, _) => Text(
                              _numFormat.format(val),
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: -1.0,
                              ),
                            ),
                          ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: ZevColors.primaryBlue.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_rounded,
                      size: 13,
                      color: ZevColors.primaryBlue,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: ZevColors.primaryBlue,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Available earnings',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ZevCurrencyService.instance
                            .formatUsdAsLocal(summary.availableEarningsUsd),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 32,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pending earnings',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ZevCurrencyService.instance
                            .formatUsdAsLocal(summary.pendingEarningsUsd),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: ZevColors.primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Prominent Withdraw / Payout button directly below the balance card.
  Widget _buildPayoutButton(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ZevColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? ZevColors.darkBorder : ZevColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _navigateToPayout(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_rounded,
                    color: isDark ? ZevColors.primaryBlue : const Color(0xFF0284C7),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Withdraw / Payout',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          color: isDark
                              ? ZevColors.darkTextPrimary
                              : ZevColors.deepNavy,
                        ),
                      ),
                      Text(
                        'Creator earnings can be withdrawn; purchased coins are for gifts.',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? ZevColors.darkTextSecondary
                              : ZevColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Dynamic Recharge Coins section fed directly from Supabase `coin_packages`.
  Widget _buildRechargeSection(bool isDark) {
    final pkgs = _wallet.packages;
    final selected = _selectedPackage;
    final activeCur = ZevCurrencyService.instance.activeCurrency;
    final displayCurrency = selected?.displayCurrency ?? activeCur.code;
    final currencyBadge = (selected != null && selected.hasLiveStorePrice)
        ? displayCurrency
        : '${activeCur.countryCode} • $displayCurrency';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Recharge coins',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (!kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.iOS ||
                    defaultTargetPlatform == TargetPlatform.android))
              TextButton(
                onPressed: _wallet.restoreStorePurchases,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text(
                  'Restore',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: ZevColors.primaryBlue,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? ZevColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? ZevColors.darkBorder : ZevColors.border,
                ),
              ),
              child: Text(
                currencyBadge,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy,
                ),
              ),
            ),
          ],
        ),
        if (_wallet.storeLoadNotice != null) ...[
          const SizedBox(height: 6),
          Text(
            _wallet.storeLoadNotice!,
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
            ),
          ),
        ],
        const SizedBox(height: 12),

        if (_wallet.isLoadingPackages && pkgs.isEmpty)
          ...List.generate(
            4,
            (_) => Container(
              height: 70,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? ZevColors.darkCard.withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          )
        else if (_wallet.packagesError != null && pkgs.isEmpty)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: isDark ? ZevColors.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? ZevColors.darkBorder : ZevColors.border,
              ),
            ),
            child: Column(
              children: [
                Text(
                  _wallet.packagesError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? ZevColors.darkTextSecondary
                        : ZevColors.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _wallet.loadCoinPackages,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ZevColors.primaryBlue,
                    foregroundColor: ZevColors.constantNavy,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          )
        else
          ...pkgs.map((pkg) => _buildPackageRow(isDark, pkg)),

        const SizedBox(height: 14),

        // Continue to payment button
        Container(
          height: 56,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: selected != null
                  ? const [ZevColors.primaryBlue, ZevColors.secondaryBlue]
                  : const [Color(0xFF94A3B8), Color(0xFF64748B)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: selected != null
                ? [
                    BoxShadow(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: selected == null ? null : _openCheckout,
              child: Center(
                child: Text(
                  selected == null
                      ? 'Select a coin package'
                      : 'Continue to payment • ${selected.displayPrice}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPackageRow(bool isDark, ZevCoinPackage pkg) {
    final isSelected = _selectedPackage?.id == pkg.id;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedPackageId = pkg.id);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? ZevColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? ZevColors.primaryBlue
                : (isDark ? ZevColors.darkBorder : ZevColors.border),
            width: isSelected ? 2.0 : 1.1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.16),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.02),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          children: [
            const ZevCoinIcon(size: 38, showGlow: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${_numFormat.format(pkg.coins)} Coins',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: isDark
                              ? ZevColors.darkTextPrimary
                              : ZevColors.deepNavy,
                        ),
                      ),
                      if (pkg.bonusCoins > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ZevColors.successGreen.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+${pkg.bonusCoins} Bonus',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: ZevColors.successGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        'ZEV Coins',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? ZevColors.darkTextSecondary
                              : ZevColors.textMuted,
                        ),
                      ),
                      if (pkg.badge != null && pkg.badge!.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            pkg.badge!,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: isDark
                                  ? ZevColors.primaryBlue
                                  : const Color(0xFF0284C7),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Text(
              pkg.displayPrice,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: isSelected
                    ? (isDark ? ZevColors.primaryBlue : const Color(0xFF0284C7))
                    : (isDark ? ZevColors.darkTextPrimary : ZevColors.deepNavy),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecurityAndSupportFooter(bool isDark) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.verified_user_rounded,
              size: 15,
              color: isDark ? ZevColors.primaryBlue : const Color(0xFF0284C7),
            ),
            const SizedBox(width: 6),
            Text(
              'Secure payments by ZEV',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: isDark ? ZevColors.darkTextSecondary : ZevColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Balances sync in real time across iOS, Android, and Web. '
          'Coins are digital goods used for gifts and tips.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? ZevColors.darkTextMuted : ZevColors.textMuted,
          ),
        ),
      ],
    );
  }
}
