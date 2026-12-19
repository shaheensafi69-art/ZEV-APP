import 'package:flutter/material.dart';
import '../theme/zev_theme.dart';

/// Official ZEV Coin Emblem widget rendering `assets/Glossy ZEV Coin Emblem.png`.
/// Replaces all legacy coin emojis across the wallet, packages, checkout, and history.
class ZevCoinIcon extends StatelessWidget {
  final double size;
  final bool showGlow;

  const ZevCoinIcon({
    super.key,
    this.size = 28,
    this.showGlow = false,
  });

  static const String assetPath = 'assets/Glossy ZEV Coin Emblem.png';

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => Icon(
        Icons.monetization_on_rounded,
        size: size,
        color: ZevColors.primaryBlue,
      ),
    );

    if (!showGlow) return image;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: ZevColors.primaryBlue.withValues(alpha: 0.28),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: image,
    );
  }
}
