import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/zev_theme.dart';
import 'apple_sign_in_button.dart';
import 'google_sign_in_button.dart';

/// Smart platform-aware social authentication section for ZEV:
/// - iOS / macOS: Sign in with Apple
/// - Android / Web: Continue with Google
class ZevSmartSocialAuthSection extends StatelessWidget {
  final ValueChanged<String>? onError;
  final VoidCallback? onSuccess;
  final bool isRegister;

  const ZevSmartSocialAuthSection({
    super.key,
    this.onError,
    this.onSuccess,
    this.isRegister = false,
  });

  bool get _isApplePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark ? ZevColors.darkBorder : ZevColors.border;
    final mutedColor = isDark ? ZevColors.darkTextMuted : ZevColors.textMuted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: Divider(color: dividerColor, thickness: 1.2)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'OR',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: mutedColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            Expanded(child: Divider(color: dividerColor, thickness: 1.2)),
          ],
        ),
        const SizedBox(height: 16),
        if (_isApplePlatform)
          AppleSignInButton(
            text: isRegister ? 'Sign up with Apple' : 'Continue with Apple',
            onSuccess: onSuccess,
            onError: onError,
          )
        else
          GoogleSignInButton(
            text: isRegister ? 'Sign up with Google' : 'Continue with Google',
            onSuccess: onSuccess,
            onError: onError,
          ),
      ],
    );
  }
}
