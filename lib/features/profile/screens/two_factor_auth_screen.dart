import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/zev_web_shell.dart';
import '../../../core/navigation/zev_web_router.dart';

class TwoFactorAuthScreen extends StatefulWidget {
  const TwoFactorAuthScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/settings/2fa'),
        builder: (_) => const TwoFactorAuthScreen(),
      ),
    );
  }

  @override
  State<TwoFactorAuthScreen> createState() => _TwoFactorAuthScreenState();
}

class _TwoFactorAuthScreenState extends State<TwoFactorAuthScreen> {
  final _client = Supabase.instance.client;
  bool _isLoading = true;
  bool _isEnabled = false;
  List<String> _backupCodes = [];

  @override
  void initState() {
    super.initState();
    _load2FAStatus();
  }

  Future<void> _load2FAStatus() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      setState(() => _isLoading = true);

      final res = await _client
          .from('user_two_factor_auth')
          .select('is_enabled, backup_codes')
          .eq('user_id', userId)
          .maybeSingle();

      if (res != null) {
        setState(() {
          _isEnabled = res['is_enabled'] == true;
          _backupCodes = (res['backup_codes'] as List?)?.cast<String>() ?? [];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('[TwoFactorAuthScreen] error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSetPinDialog() {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorMsg;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text(
              "Set Security PIN",
              style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Enter a 4 to 8 digit secondary PIN. This PIN will be required whenever you sign in on an unrecognized device.",
                  style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    labelText: "Security PIN",
                    labelStyle: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), width: 1.5)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    labelText: "Confirm PIN",
                    labelStyle: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), width: 1.5)),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errorMsg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text("Cancel", style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))),
              ),
              ElevatedButton(
                onPressed: () async {
                  final p1 = pinController.text.trim();
                  final p2 = confirmController.text.trim();

                  if (p1.length < 4 || p1.length > 8) {
                    setDialogState(() => errorMsg = "PIN must be 4 to 8 digits");
                    return;
                  }
                  if (p1 != p2) {
                    setDialogState(() => errorMsg = "PINs do not match");
                    return;
                  }

                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(ctx);
                  try {
                    final res = await _client.rpc('setup_two_factor_pin', params: {'p_pin': p1});
                    if (!mounted) return;
                    if (res is Map) {
                      setState(() {
                        _isEnabled = true;
                        _backupCodes = (res['backup_codes'] as List?)?.cast<String>() ?? [];
                      });
                      messenger.showSnackBar(
                        SnackBar(content: const Text("Two-Step Verification Enabled!"), backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A)),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF00D4FF) : const Color(0xFF0284C7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text("Enable", style: TextStyle(color: isDark ? const Color(0xFF0B0F19) : Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDisableDialog() {
    final pinController = TextEditingController();
    String? errorMsg;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text("Disable Two-Step Verification?", style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w900)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Enter your current Security PIN to disable 2FA. This will remove the secondary verification code on new sign-ins.",
                  style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    labelText: "Security PIN or Recovery Code",
                    labelStyle: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1A2234) : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5)),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errorMsg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text("Cancel", style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))),
              ),
              ElevatedButton(
                onPressed: () async {
                  final pin = pinController.text.trim();
                  if (pin.isEmpty) return;

                  final nav = Navigator.of(ctx);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await _client.rpc('disable_two_factor', params: {'p_pin': pin});
                    if (!mounted) return;
                    nav.pop();
                    setState(() {
                      _isEnabled = false;
                      _backupCodes.clear();
                    });
                    messenger.showSnackBar(
                      SnackBar(content: const Text("Two-Step Verification Disabled"), backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A)),
                    );
                  } catch (e) {
                    setDialogState(() => errorMsg = "Invalid PIN or recovery code");
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text("Disable 2FA", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ZevWebShell(
      activeIndex: 13,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF131927) : Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), size: 20),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                ZevWebRouter.navigateToTab(context, 13);
              }
            },
          ),
        title: Text(
          "Two-Step Verification",
          style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7)))
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              children: [
                // Hero Status Banner
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _isEnabled
                          ? [const Color(0xFF0284C7), const Color(0xFF0369A1)]
                          : (isDark
                              ? [const Color(0xFF1E293B), const Color(0xFF131927)]
                              : [const Color(0xFFF1F5F9), const Color(0xFFE2E8F0)]),
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: _isEnabled
                            ? const Color(0xFF0284C7).withValues(alpha: isDark ? 0.35 : 0.25)
                            : Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isEnabled
                              ? Colors.white.withValues(alpha: 0.2)
                              : (isDark ? const Color(0xFF131927) : Colors.white),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isEnabled ? Icons.verified_user_rounded : Icons.shield_outlined,
                          color: _isEnabled ? Colors.white : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isEnabled ? "Two-Step Verification is ON" : "Protect Your ZEV Account",
                              style: TextStyle(
                                color: _isEnabled ? Colors.white : (isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A)),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _isEnabled
                                  ? "Account is secured with a secondary PIN code."
                                  : "Add an extra layer of defense against unauthorized logins.",
                              style: TextStyle(
                                color: _isEnabled ? const Color(0xFFE0F2FE) : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Action Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131927) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                    boxShadow: isDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.pin_rounded, color: Color(0xFF0284C7), size: 22),
                        ),
                        title: Text(
                          "Security PIN Password",
                          style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                        subtitle: Text(
                          _isEnabled ? "PIN is configured and active" : "Require a secondary PIN on new devices",
                          style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 12),
                        ),
                        trailing: ElevatedButton(
                          onPressed: _isEnabled ? _showDisableDialog : _showSetPinDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isEnabled
                                ? (isDark ? const Color(0xFF3B1219) : const Color(0xFFFEF2F2))
                                : (isDark ? const Color(0xFF00D4FF) : const Color(0xFF0284C7)),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                          child: Text(
                            _isEnabled ? "Disable" : "Turn On",
                            style: TextStyle(
                              color: _isEnabled ? const Color(0xFFEF4444) : (isDark ? const Color(0xFF0B0F19) : Colors.white),
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Recovery Codes (if enabled)
                if (_isEnabled && _backupCodes.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Icon(Icons.key_rounded, color: Color(0xFFF59E0B), size: 16),
                      const SizedBox(width: 8),
                      Text(
                        "ONE-TIME RECOVERY CODES",
                        style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.copy_rounded, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), size: 16),
                        tooltip: "Copy All Codes",
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _backupCodes.join('\n')));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Recovery codes copied to clipboard")),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF261805) : const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: isDark ? const Color(0xFF78350F) : const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Save these emergency recovery codes in a safe place. You can use each code once if you ever forget your PIN:",
                          style: TextStyle(color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E), fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: _backupCodes.map((code) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF131927) : Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: isDark ? const Color(0xFFB45309) : const Color(0xFFFCD34D)),
                              ),
                              child: Text(
                                code,
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    ),
  );
  }
}
