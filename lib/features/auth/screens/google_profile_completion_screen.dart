import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/age_gate_service.dart';
import '../../../core/services/auth_helper.dart';
import '../../../core/services/auth_session_manager.dart';
import '../../../core/services/cloudflare_storage_service.dart';
import '../../../core/services/multi_account_service.dart';
import '../../../core/services/zev_country_detector_service.dart';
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
  ZevDetectedLocation? _detectedLocation;

  bool _isCheckingUsername = false;
  bool? _isUsernameAvailable;
  String? _usernameError;
  Timer? _usernameDebounce;
  List<String> _usernameSuggestions = [];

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
    _firstNameCtrl.addListener(_onNameChanged);
    _lastNameCtrl.addListener(_onNameChanged);

    _generateSuggestions();
    _detectCountryFromIp();

    // Initial check for pre-filled username
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUsernameAvailability(_usernameCtrl.text.trim());
    });
  }

  Future<void> _detectCountryFromIp() async {
    final existingCountry = widget.existingProfile?['country']?.toString();
    if (existingCountry != null && existingCountry.trim().isNotEmpty) {
      return; // Keep existing country if user had one
    }
    setState(() => _isDetectingCountry = true);
    try {
      final loc = await ZevCountryDetectorService.instance.detectLocation();
      if (mounted) {
        setState(() {
          _detectedLocation = loc;
          _selectedCountry = loc.country.name;
          _isDetectingCountry = false;
          if (_phoneCtrl.text.trim().isEmpty && loc.country.dial.isNotEmpty) {
            _phoneCtrl.text = '${loc.country.dial} ';
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isDetectingCountry = false);
    }
  }

  void _onNameChanged() {
    _generateSuggestions();
  }

  void _generateSuggestions() {
    final f = _firstNameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final l = _lastNameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final emailPrefix = (widget.user.email ?? '')
        .split('@')
        .first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');

    final Set<String> candidates = {};

    if (f.isNotEmpty && l.isNotEmpty) {
      candidates.add('${f}_$l');
      candidates.add('${f}_${l.substring(0, 1)}');
      candidates.add('${f.substring(0, 1)}_$l');
      candidates.add('${f}_${l}01');
    } else if (f.isNotEmpty) {
      candidates.add('${f}_official');
      candidates.add('${f}_zev');
      candidates.add('${f}01');
    }

    if (emailPrefix.isNotEmpty && !candidates.contains(emailPrefix)) {
      candidates.add(emailPrefix);
    }

    final valid = candidates
        .where((s) => s.length >= 3 && !s.startsWith('user_'))
        .take(4)
        .toList();

    if (mounted) {
      setState(() => _usernameSuggestions = valid);
    } else {
      _usernameSuggestions = valid;
    }
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _usernameCtrl.removeListener(_onUsernameChanged);
    _firstNameCtrl.removeListener(_onNameChanged);
    _lastNameCtrl.removeListener(_onNameChanged);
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
        setState(() {
          _isCheckingUsername = false;
          _isUsernameAvailable = res == null;
          _usernameError = res != null ? "This @username is already taken" : null;
        });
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
    final lastDate = AgeGateService.maxAllowedBirthDate(now: now);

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

    if (!AgeGateService.isAtLeastMinimumAge(_dob!)) {
      HapticFeedback.heavyImpact();
      setState(() => _errorMsg = AgeGateService.minimumAgeErrorMessage);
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
          );
        } catch (uploadErr) {
          debugPrint("Custom avatar upload notice: $uploadErr");
        }
      }

      final dobString = DateFormat('yyyy-MM-dd').format(_dob!);

      // 2. Upsert completed profile with active status
      await supabase.from('profiles').upsert({
        'id': widget.user.id,
        'email': widget.user.email ?? '',
        'first_name': firstName,
        'last_name': lastName,
        'username': username,
        'avatar_url': finalAvatarUrl,
        'date_of_birth': dobString,
        'country': _selectedCountry,
        'phone_number': _phoneCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'account_status': 'active',
        'is_phone_hidden': false,
        'is_dob_hidden': false,
        'updated_at': DateTime.now().toIso8601String(),
      });

      // 3. Mark user logged in locally and sync FCM
      await AuthHelper.markUserLoggedIn(
        userId: widget.user.id,
        role: 'user',
      );
      unawaited(
        AuthSessionManager.instance.recordSecurityEvent(
          userId: widget.user.id,
          eventType: 'google_profile_completed',
        ),
      );

      // 4. Save into multi-account manager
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
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ZevTextField(
                        label: "Choose Username (@)",
                        hint: "username",
                        controller: _usernameCtrl,
                        prefixIcon: Icons.alternate_email_rounded,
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
                              const SizedBox(width: 4),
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
                      ] else if (_isUsernameAvailable == true) ...[
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 4),
                              const Text(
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

                      // Smart Username Suggestions
                      if (_usernameSuggestions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 6),
                          child: Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: _isDark ? ZevColors.darkSecondaryBlue : ZevColors.secondaryBlue,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                "Suggested usernames:",
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _textSecColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: _usernameSuggestions.map((suggestion) {
                            final isSelected = _usernameCtrl.text.trim().toLowerCase() == suggestion.toLowerCase();
                            return InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _usernameCtrl.text = suggestion;
                                _checkUsernameAvailability(suggestion);
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? ZevColors.primaryBlue.withValues(alpha: 0.15)
                                      : (_isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? ZevColors.primaryBlue
                                        : (_isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  '@$suggestion',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                    color: isSelected
                                        ? ZevColors.primaryBlue
                                        : (_isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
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
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Country",
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _textColor,
                              ),
                            ),
                            if (_isDetectingCountry)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.6,
                                      color: ZevColors.primaryBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "Detecting location...",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: ZevColors.primaryBlue,
                                    ),
                                  ),
                                ],
                              )
                            else if (_detectedLocation != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.location_on_rounded,
                                    size: 13,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _detectedLocation!.summary,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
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
                              if (_isDetectingCountry)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: ZevColors.primaryBlue,
                                  ),
                                )
                              else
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
                  Builder(
                    builder: (context) {
                      final bool isUsernameBlocked = _isUsernameAvailable == false || _usernameCtrl.text.trim().length < 3;
                      final bool isSubmitDisabled = _isLoading || _isCheckingUsername || isUsernameBlocked;

                      return SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: isSubmitDisabled
                                ? LinearGradient(
                                    colors: [
                                      ZevColors.primaryBlue.withValues(alpha: 0.35),
                                      const Color(0xFF4F46E5).withValues(alpha: 0.35),
                                    ],
                                  )
                                : ZevColors.brandGradientHorizontal,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: isSubmitDisabled
                                ? null
                                : [
                                    BoxShadow(
                                      color: ZevColors.primaryBlue.withValues(alpha: 0.35),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                          ),
                          child: ElevatedButton(
                            onPressed: isSubmitDisabled ? null : _submitProfile,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              disabledBackgroundColor: Colors.transparent,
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
                                : Text(
                                    isUsernameBlocked
                                        ? "Choose an Available Username"
                                        : "Complete Profile & Enter ZEV",
                                    style: TextStyle(
                                      color: isSubmitDisabled ? Colors.white60 : Colors.white,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                          ),
                        ),
                      );
                    },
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
