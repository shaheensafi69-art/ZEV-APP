import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/auth_helper.dart';
import '../../../core/services/auth_session_manager.dart';
import '../../../core/services/cloudflare_storage_service.dart';
import '../../../core/services/geo_ip_service.dart';
import '../../../core/services/multi_account_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_country_picker.dart';
import '../../../core/widgets/zev_text_field.dart';
import '../../main_navigation/screens/zev_main_layout.dart';

/// Dedicated Onboarding / Profile Setup Screen for users signing in via Google.
/// Captures all necessary ZEV profile information that Google OAuth does not provide:
/// - Unique @username (with live debounce availability checker)
/// - Date of Birth (with interactive date picker)
/// - Country
/// - Phone Number
/// - Bio / About me
/// - Avatar customizer (pre-filled with Google photo)
class GoogleProfileCompletionScreen extends StatefulWidget {
  final User user;
  final Map<String, dynamic>? existingProfile;

  const GoogleProfileCompletionScreen({
    super.key,
    required this.user,
    this.existingProfile,
  });

  @override
  State<GoogleProfileCompletionScreen> createState() =>
      _GoogleProfileCompletionScreenState();
}

class _GoogleProfileCompletionScreenState
    extends State<GoogleProfileCompletionScreen> {
  final supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();

  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _bioCtrl;

  String _avatarUrl = '';
  File? _customAvatarFile;
  Uint8List? _customAvatarBytes;
  DateTime? _dob;
  String _selectedCountry = 'United States';
  bool _isDetectingCountry = false;
  bool _isCountryAutoDetected = false;

  bool _isCheckingUsername = false;
  bool? _isUsernameAvailable;
  String? _usernameError;
  Timer? _usernameDebounce;
  List<String> _suggestedUsernames = [];
  bool _isLoadingSuggestions = false;

  bool _isLoading = false;
  String? _errorMsg;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _canvasColor => _isDark ? const Color(0xFF0B0F19) : ZevColors.white;
  Color get _cardColor => _isDark ? const Color(0xFF131927) : ZevColors.white;
  Color get _innerColor => _isDark ? const Color(0xFF1A2234) : ZevColors.softSurface;
  Color get _borderColor => _isDark ? const Color(0xFF1E293B) : ZevColors.border;
  Color get _textColor => _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy;
  Color get _textSecColor => _isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary;
  Color get _textMutedColor => _isDark ? const Color(0xFF64748B) : ZevColors.textMuted;

  @override
  void initState() {
    super.initState();
    final meta = widget.user.userMetadata ?? {};
    final existing = widget.existingProfile ?? {};

    // 1. Resolve names
    String firstName = existing['first_name']?.toString() ?? '';
    String lastName = existing['last_name']?.toString() ?? '';

    if (firstName.isEmpty) {
      firstName = (meta['given_name'] ?? meta['first_name'] ?? '').toString();
    }
    if (lastName.isEmpty) {
      lastName = (meta['family_name'] ?? meta['last_name'] ?? '').toString();
    }

    if (firstName.isEmpty && meta['full_name'] != null) {
      final parts = meta['full_name'].toString().trim().split(' ');
      firstName = parts.first;
      if (parts.length > 1) {
        lastName = parts.sublist(1).join(' ');
      }
    }

    // 2. Resolve avatar
    _avatarUrl = existing['avatar_url']?.toString() ??
        meta['avatar_url']?.toString() ??
        meta['picture']?.toString() ??
        '';

    // 3. Resolve username suggestion
    String suggestedUsername = existing['username']?.toString() ?? '';
    if (suggestedUsername.isEmpty || suggestedUsername.startsWith('user_')) {
      final emailPrefix = (widget.user.email ?? '')
          .split('@')
          .first
          .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
          .toLowerCase();
      suggestedUsername = emailPrefix.isNotEmpty ? emailPrefix : 'user';
    }

    _firstNameCtrl = TextEditingController(text: firstName);
    _lastNameCtrl = TextEditingController(text: lastName);
    _usernameCtrl = TextEditingController(text: suggestedUsername);
    _phoneCtrl = TextEditingController(
      text: existing['phone_number']?.toString() ?? '',
    );
    _bioCtrl = TextEditingController(text: existing['bio']?.toString() ?? '');

    if (existing['country'] != null && existing['country'].toString().isNotEmpty) {
      _selectedCountry = existing['country'].toString();
    }

    if (existing['date_of_birth'] != null) {
      _dob = DateTime.tryParse(existing['date_of_birth'].toString());
    }

    _usernameCtrl.addListener(_onUsernameChanged);

    // Initial check for pre-filled username, country IP detection & suggestions
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _detectCountryFromIp();
      _checkUsernameAvailability(_usernameCtrl.text.trim());
      _generateSuggestions();
    });
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _usernameCtrl.removeListener(_onUsernameChanged);
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  void _onUsernameChanged() {
    final raw = _usernameCtrl.text.trim().toLowerCase();
    _usernameDebounce?.cancel();

    if (raw.length < 3) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = false;
        _usernameError = "Username must be at least 3 characters";
      });
      return;
    }

    if (!RegExp(r'^[a-z0-9_.]+$').hasMatch(raw)) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = false;
        _usernameError = "Letters, numbers, and underscores only";
      });
      return;
    }

    _usernameDebounce = Timer(const Duration(milliseconds: 350), () {
      _checkUsernameAvailability(raw);
    });
  }

  Future<void> _detectCountryFromIp() async {
    final existingCountry = widget.existingProfile?['country']?.toString() ?? '';
    if (existingCountry.isNotEmpty) return;

    setState(() => _isDetectingCountry = true);
    try {
      final detected = await GeoIpService.instance.detectCountry();
      if (mounted) {
        setState(() {
          _selectedCountry = detected.name;
          _isCountryAutoDetected = true;
          _isDetectingCountry = false;
          if (_phoneCtrl.text.trim().isEmpty && detected.dial.isNotEmpty) {
            _phoneCtrl.text = '${detected.dial} ';
          }
        });
      }
    } catch (e) {
      debugPrint("IP Country detection notice: $e");
      if (mounted) {
        setState(() => _isDetectingCountry = false);
      }
    }
  }

  Future<void> _generateSuggestions() async {
    final first = _firstNameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final last = _lastNameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final emailPrefix = (widget.user.email ?? '')
        .split('@')
        .first
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_')
        .toLowerCase();

    final candidates = <String>{};
    if (first.isNotEmpty && last.isNotEmpty) {
      candidates.add('${first}_$last');
      candidates.add('$first.$last');
      candidates.add('$first$last');
      candidates.add('${first}_${last[0]}');
      candidates.add('${first[0]}_$last');
    } else if (first.isNotEmpty) {
      candidates.add('${first}_zev');
      candidates.add('${first}99');
    }

    if (emailPrefix.isNotEmpty) {
      candidates.add(emailPrefix);
      candidates.add('${emailPrefix}_official');
      candidates.add('${emailPrefix}1');
    }

    final current = _usernameCtrl.text.trim().toLowerCase();
    final validCandidates = candidates
        .where((c) => c.length >= 3 && c != current && RegExp(r'^[a-z0-9_.]+$').hasMatch(c))
        .take(8)
        .toList();

    if (validCandidates.isEmpty) return;

    setState(() => _isLoadingSuggestions = true);
    try {
      final res = await supabase
          .from('profiles')
          .select('username')
          .inFilter('username', validCandidates);

      final taken = (res as List)
          .map((r) => r['username']?.toString().toLowerCase())
          .toSet();

      final available = validCandidates
          .where((c) => !taken.contains(c.toLowerCase()))
          .take(4)
          .toList();

      if (mounted) {
        setState(() {
          _suggestedUsernames = available;
          _isLoadingSuggestions = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _suggestedUsernames = validCandidates.take(4).toList();
          _isLoadingSuggestions = false;
        });
      }
    }
  }

  Future<void> _checkUsernameAvailability(String username) async {
    final clean = username.trim().toLowerCase();
    if (clean.length < 3) return;

    setState(() {
      _isCheckingUsername = true;
      _usernameError = null;
    });

    try {
      final res = await supabase
          .from('profiles')
          .select('id')
          .ilike('username', clean)
          .neq('id', widget.user.id)
          .maybeSingle();

      if (mounted) {
        final isTaken = res != null;
        setState(() {
          _isCheckingUsername = false;
          _isUsernameAvailable = !isTaken;
          _usernameError = isTaken ? "This @username is already taken" : null;
        });
        if (isTaken && _suggestedUsernames.isEmpty) {
          _generateSuggestions();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCheckingUsername = false;
          _isUsernameAvailable = true;
        });
      }
    }
  }

  Future<void> _pickCustomAvatar() async {
    HapticFeedback.lightImpact();
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 88,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _customAvatarBytes = bytes;
          if (!kIsWeb) {
            _customAvatarFile = File(picked.path);
          }
        });
      }
    } catch (e) {
      debugPrint("Avatar picker notice: $e");
    }
  }

  Future<void> _selectDateOfBirth() async {
    HapticFeedback.lightImpact();
    final now = DateTime.now();
    final initialDate = _dob ?? DateTime(now.year - 18, now.month, now.day);
    final firstDate = DateTime(1930);
    final lastDate = DateTime(now.year - 10, now.month, now.day);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: _isDark
                ? const ColorScheme.dark(
                    primary: ZevColors.primaryBlue,
                    onPrimary: Colors.white,
                    surface: Color(0xFF131927),
                    onSurface: Color(0xFFF8FAFC),
                  )
                : const ColorScheme.light(
                    primary: ZevColors.primaryBlue,
                    onPrimary: ZevColors.deepNavy,
                    surface: Colors.white,
                    onSurface: ZevColors.deepNavy,
                  ),
            dialogTheme: DialogThemeData(
              backgroundColor: _isDark ? const Color(0xFF131927) : Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _dob = picked);
    }
  }

  Future<void> _submitProfile() async {
    final firstName = _firstNameCtrl.text.trim();
    final lastName = _lastNameCtrl.text.trim();
    final username = _usernameCtrl.text.trim().toLowerCase();

    if (firstName.isEmpty || lastName.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _errorMsg = "Please enter your first and last name.");
      return;
    }

    if (username.length < 3 || _isUsernameAvailable == false) {
      HapticFeedback.heavyImpact();
      setState(() => _errorMsg = "Please choose a valid and available username.");
      return;
    }

    if (_dob == null) {
      HapticFeedback.heavyImpact();
      setState(() => _errorMsg = "Please select your date of birth.");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      String finalAvatarUrl = _avatarUrl;

      // 1. Upload custom avatar if chosen
      if (_customAvatarBytes != null || _customAvatarFile != null) {
        final fileName =
            'avatar_${widget.user.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        try {
          finalAvatarUrl = await CloudflareStorageService.instance.upload(
            bucket: 'avatars',
            path: fileName,
            bytes: _customAvatarBytes,
            file: kIsWeb ? null : _customAvatarFile,
          ).timeout(const Duration(seconds: 15));
        } catch (uploadErr) {
          debugPrint("Custom avatar upload notice: $uploadErr");
        }
      }

      final dobString = DateFormat('yyyy-MM-dd').format(_dob!);

      final profilePayload = {
        'email': widget.user.email ?? '',
        'first_name': firstName,
        'last_name': lastName,
        'username': username,
        'avatar_url': finalAvatarUrl,
        'date_of_birth': dobString,
        'country': _selectedCountry,
        'phone_number': _phoneCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'is_phone_hidden': false,
        'is_dob_hidden': false,
        'updated_at': DateTime.now().toIso8601String(),
      };

      // 2. Try direct update first (safe with Postgres column triggers), fallback to upsert
      try {
        await supabase
            .from('profiles')
            .update(profilePayload)
            .eq('id', widget.user.id)
            .timeout(const Duration(seconds: 10));
      } catch (updateErr) {
        debugPrint("Update attempt notice: $updateErr, trying upsert fallback");
        await supabase
            .from('profiles')
            .upsert({
              'id': widget.user.id,
              ...profilePayload,
            })
            .timeout(const Duration(seconds: 10));
      }

      // 3. Mark profile completed locally to prevent any startup loops
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('profile_completed_${widget.user.id}', true);
      } catch (prefErr) {
        debugPrint("Local preference save notice: $prefErr");
      }

      // 4. Mark user logged in locally and sync FCM
      await AuthHelper.markUserLoggedIn(
        userId: widget.user.id,
        role: 'user',
      ).timeout(const Duration(seconds: 6));

      unawaited(
        AuthSessionManager.instance.recordSecurityEvent(
          userId: widget.user.id,
          eventType: 'google_profile_completed',
        ),
      );

      // 5. Save into multi-account manager
      await MultiAccountService.saveCurrentAccount(
        overrideUsername: username,
        overrideFullName: '$firstName $lastName'.trim(),
        overrideAvatar: finalAvatarUrl,
      );

      if (!mounted) return;

      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Welcome to ZEV, @$username! Profile completed.",
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: ZevColors.deepNavy,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ZevMainLayout()),
        (route) => false,
      );
    } catch (e) {
      debugPrint("Profile submit error: $e");
      if (mounted) {
        setState(() {
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorMsg ?? "An error occurred. Please try again."),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = widget.user.email ?? '';

    return Scaffold(
      backgroundColor: _canvasColor,
      appBar: AppBar(
        backgroundColor: _canvasColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          "Complete Your Profile",
          style: TextStyle(
            color: _textColor,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 1. Google Connected Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: _innerColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/icon/google_logo.png',
                          width: 17,
                          height: 17,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.account_circle_rounded,
                            size: 17,
                            color: _isDark ? ZevColors.darkSecondaryBlue : ZevColors.secondaryBlue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          userEmail,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _textColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: Color(0xFF10B981),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 2. Avatar with Change Camera overlay
                  GestureDetector(
                    onTap: _pickCustomAvatar,
                    child: Stack(
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: ZevColors.primaryBlue,
                              width: 3.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: _customAvatarBytes != null
                                ? Image.memory(_customAvatarBytes!, fit: BoxFit.cover)
                                : (_customAvatarFile != null && !kIsWeb
                                    ? Image.file(_customAvatarFile!, fit: BoxFit.cover)
                                    : (_avatarUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                        imageUrl: _avatarUrl,
                                        fit: BoxFit.cover,
                                        placeholder: (_, _) => const Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: ZevColors.primaryBlue,
                                          ),
                                        ),
                                        errorWidget: (_, _, _) => Image.asset(
                                          'assets/icon/icon-192x192.png',
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    : Image.asset(
                                        'assets/icon/icon-192x192.png',
                                        fit: BoxFit.cover,
                                      ))),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _cardColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: _borderColor, width: 2),
                            ),
                            child: Center(
                              child: Icon(
                                Icons.camera_alt_rounded,
                                color: _textColor,
                                size: 15,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                  Text(
                    "Set Profile Picture",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _isDark ? ZevColors.darkSecondaryBlue : ZevColors.secondaryBlue,
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Error Banner
                  if (_errorMsg != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: _isDark ? const Color(0xFF450A0A).withValues(alpha: 0.5) : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: Color(0xFFDC2626),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMsg!,
                              style: TextStyle(
                                color: _isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 3. First Name & Last Name in Row
                  Row(
                    children: [
                      Expanded(
                        child: ZevTextField(
                          label: "First Name",
                          hint: "First name",
                          controller: _firstNameCtrl,
                          prefixIcon: Icons.badge_outlined,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ZevTextField(
                          label: "Last Name",
                          hint: "Last name",
                          controller: _lastNameCtrl,
                          prefixIcon: Icons.badge_outlined,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // 4. Unique Username
                  Builder(
                    builder: (context) {
                      Color? usernameBorderColor;
                      Color? usernameFocusedBorderColor;
                      if (_usernameError != null || _isUsernameAvailable == false) {
                        usernameBorderColor = const Color(0xFFDC2626);
                        usernameFocusedBorderColor = const Color(0xFFDC2626);
                      } else if (_isUsernameAvailable == true && _usernameCtrl.text.trim().length >= 3) {
                        usernameBorderColor = const Color(0xFF10B981);
                        usernameFocusedBorderColor = const Color(0xFF10B981);
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ZevTextField(
                            label: "Choose Username (@)",
                            hint: "username",
                            controller: _usernameCtrl,
                            prefixIcon: Icons.alternate_email_rounded,
                            borderColor: usernameBorderColor,
                            focusedBorderColor: usernameFocusedBorderColor,
                            suffixIcon: _isCheckingUsername
                                ? const Padding(
                                    padding: EdgeInsets.all(12.0),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: ZevColors.primaryBlue,
                                      ),
                                    ),
                                  )
                                : (_isUsernameAvailable != null
                                    ? Icon(
                                        _isUsernameAvailable!
                                            ? Icons.check_circle_rounded
                                            : Icons.cancel_rounded,
                                        color: _isUsernameAvailable!
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFDC2626),
                                        size: 20,
                                      )
                                    : null),
                          ),
                          if (_usernameError != null) ...[
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.cancel_rounded,
                                    size: 14,
                                    color: Color(0xFFDC2626),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      _usernameError!,
                                      style: const TextStyle(
                                        color: Color(0xFFDC2626),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else if (_isUsernameAvailable == true && _usernameCtrl.text.trim().length >= 3) ...[
                            const SizedBox(height: 6),
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 14,
                                    color: Color(0xFF10B981),
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    "Username is available!",
                                    style: TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // Suggested Usernames Chips
                          if (_suggestedUsernames.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 13,
                                    color: _isDark
                                        ? ZevColors.darkSecondaryBlue
                                        : ZevColors.secondaryBlue,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    "Suggested Usernames:",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _textSecColor,
                                    ),
                                  ),
                                  if (_isLoadingSuggestions) ...[
                                    const SizedBox(width: 6),
                                    const SizedBox(
                                      width: 10,
                                      height: 10,
                                      child: CircularProgressIndicator(strokeWidth: 1.5),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _suggestedUsernames.map((suggested) {
                                final isCurrent =
                                    _usernameCtrl.text.trim().toLowerCase() == suggested;
                                return Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      _usernameCtrl.text = suggested;
                                      _checkUsernameAvailability(suggested);
                                    },
                                    borderRadius: BorderRadius.circular(20),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCurrent
                                            ? ZevColors.primaryBlue.withValues(alpha: 0.18)
                                            : (_isDark
                                                ? const Color(0xFF1E293B)
                                                : const Color(0xFFF1F5F9)),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: isCurrent
                                              ? ZevColors.primaryBlue
                                              : (_isDark
                                                  ? const Color(0xFF334155)
                                                  : const Color(0xFFCBD5E1)),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            "@$suggested",
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: isCurrent
                                                  ? ZevColors.primaryBlue
                                                  : (_isDark
                                                      ? const Color(0xFFE2E8F0)
                                                      : ZevColors.deepNavy),
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Icon(
                                            isCurrent
                                                ? Icons.check_circle_rounded
                                                : Icons.add_rounded,
                                            size: 14,
                                            color: isCurrent
                                                ? ZevColors.primaryBlue
                                                : _textSecColor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  // 5. Date of Birth Picker
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 6),
                        child: Text(
                          "Date of Birth",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _textColor,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: _selectDateOfBirth,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: _innerColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _borderColor, width: 1.2),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cake_outlined,
                                color: _textSecColor,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                _dob != null
                                    ? DateFormat('MMMM dd, yyyy').format(_dob!)
                                    : "Select your date of birth",
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: _dob != null
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _dob != null
                                      ? _textColor
                                      : _textMutedColor,
                                ),
                              ),
                              const Spacer(),
                              const Icon(
                                Icons.calendar_month_rounded,
                                color: ZevColors.primaryBlue,
                                size: 19,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // 6. Country Selector
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 6),
                        child: Row(
                          children: [
                            Text(
                              "Country",
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _textColor,
                              ),
                            ),
                            if (_isDetectingCountry) ...[
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 11,
                                height: 11,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.6,
                                  color: ZevColors.primaryBlue,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                "Detecting IP...",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _textMutedColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ] else if (_isCountryAutoDetected) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      size: 11,
                                      color: Color(0xFF10B981),
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      "Auto-detected",
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF10B981),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () async {
                          final current = ZevCountry.findByNameOrCode(_selectedCountry);
                          final picked = await ZevCountry.show(context, selected: current);
                          if (picked != null) {
                            setState(() {
                              _selectedCountry = picked.name;
                              _isCountryAutoDetected = false;
                              if (_phoneCtrl.text.isEmpty && picked.dial.isNotEmpty) {
                                _phoneCtrl.text = '${picked.dial} ';
                              }
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: _innerColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _borderColor, width: 1.2),
                          ),
                          child: Row(
                            children: [
                              ZevCountry.buildCircularFlag(
                                ZevCountry.findByNameOrCode(_selectedCountry).code,
                                size: 26,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _selectedCountry,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _textColor,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: _textColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // 7. Phone Number
                  ZevTextField(
                    label: "Phone Number",
                    hint: "+1 234 567 8900",
                    controller: _phoneCtrl,
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                  ),

                  const SizedBox(height: 18),

                  // 8. Bio
                  ZevTextField(
                    label: "Bio (Optional)",
                    hint: "Write something about yourself...",
                    controller: _bioCtrl,
                    prefixIcon: Icons.info_outline_rounded,
                    maxLines: 3,
                    maxLength: 200,
                  ),

                  const SizedBox(height: 32),

                  // 9. Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: ZevColors.brandGradientHorizontal,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _submitProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                "Complete Profile & Enter ZEV",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.2,
                                ),
                              ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
