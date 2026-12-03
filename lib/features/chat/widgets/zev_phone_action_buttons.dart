import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Interactive Action Buttons for phone numbers in Chat bubbles and Contact cards.
/// Provides direct one-tap calling, WhatsApp, Telegram, Viber, IMO, and SMS.
/// Respects user condition: checks whether third-party apps (Viber, IMO) are installed
/// before displaying their buttons.
class ZevPhoneActionButtons extends StatefulWidget {
  final String phoneNumber;
  final bool isDark;
  final bool isMine;

  const ZevPhoneActionButtons({
    super.key,
    required this.phoneNumber,
    required this.isDark,
    this.isMine = false,
  });

  @override
  State<ZevPhoneActionButtons> createState() => _ZevPhoneActionButtonsState();
}

class _ZevPhoneActionButtonsState extends State<ZevPhoneActionButtons> {
  bool _viberInstalled = false;
  bool _imoInstalled = false;

  @override
  void initState() {
    super.initState();
    _checkAppAvailability();
  }

  Future<void> _checkAppAvailability() async {
    if (kIsWeb) return;

    final clean = widget.phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final cleanDigits = clean.replaceAll('+', '');

    try {
      final viberUri = Uri.parse('viber://chat?number=$cleanDigits');
      final viberOk = await canLaunchUrl(viberUri);
      if (mounted && viberOk) {
        setState(() => _viberInstalled = true);
      }
    } catch (_) {}

    try {
      final imoUri = Uri.parse('imo://chat?phone=$cleanDigits');
      final imoOk = await canLaunchUrl(imoUri);
      if (mounted && imoOk) {
        setState(() => _imoInstalled = true);
      }
    } catch (_) {}
  }

  Future<void> _launchApp(String primaryScheme, String webFallback) async {
    HapticFeedback.lightImpact();
    try {
      final uri = Uri.parse(primaryScheme);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}

    try {
      final fallbackUri = Uri.parse(webFallback);
      if (await canLaunchUrl(fallbackUri)) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('[PhoneActions] launch error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final clean = widget.phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final cleanDigits = clean.replaceAll('+', '');

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        // 1. Direct Call
        _buildActionPill(
          icon: Icons.phone_rounded,
          label: 'Call',
          color: const Color(0xFF0284C7),
          onTap: () => _launchApp('tel:$clean', 'tel:$clean'),
        ),

        // 2. WhatsApp
        _buildActionPill(
          icon: Icons.chat_bubble_rounded,
          label: 'WhatsApp',
          color: const Color(0xFF16A34A),
          onTap: () => _launchApp(
            'whatsapp://send?phone=$cleanDigits',
            'https://wa.me/$cleanDigits',
          ),
        ),

        // 3. Telegram
        _buildActionPill(
          icon: Icons.send_rounded,
          label: 'Telegram',
          color: const Color(0xFF0088CC),
          onTap: () => _launchApp(
            'tg://resolve?phone=$cleanDigits',
            'https://t.me/+$cleanDigits',
          ),
        ),

        // 4. Viber (Shown only if installed or supported)
        if (_viberInstalled)
          _buildActionPill(
            icon: Icons.phone_in_talk_rounded,
            label: 'Viber',
            color: const Color(0xFF7360F2),
            onTap: () => _launchApp(
              'viber://chat?number=$cleanDigits',
              'viber://chat?number=$cleanDigits',
            ),
          ),

        // 5. IMO (Shown only if installed or supported)
        if (_imoInstalled)
          _buildActionPill(
            icon: Icons.forum_rounded,
            label: 'IMO',
            color: const Color(0xFF00A3E0),
            onTap: () => _launchApp(
              'imo://chat?phone=$cleanDigits',
              'imo://chat?phone=$cleanDigits',
            ),
          ),

        // 6. Direct SMS
        _buildActionPill(
          icon: Icons.sms_rounded,
          label: 'SMS',
          color: const Color(0xFFD97706),
          onTap: () => _launchApp('sms:$clean', 'sms:$clean'),
        ),
      ],
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final pillBg = widget.isMine
        ? Colors.white.withValues(alpha: 0.92)
        : (widget.isDark
            ? color.withValues(alpha: 0.20)
            : color.withValues(alpha: 0.12));

    final pillBorder = widget.isMine
        ? Border.all(color: Colors.white, width: 1.2)
        : Border.all(
            color: color.withValues(alpha: widget.isDark ? 0.45 : 0.28),
            width: 1,
          );

    final pillTextColor = widget.isMine
        ? color
        : (widget.isDark ? color : color);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(10),
            border: pillBorder,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: widget.isMine ? 0.10 : 0.04),
                blurRadius: 4,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: pillTextColor),
              const SizedBox(width: 4.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: pillTextColor,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
