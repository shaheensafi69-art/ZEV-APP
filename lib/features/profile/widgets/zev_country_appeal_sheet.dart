import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/cloudflare_storage_service.dart';
import '../../../core/services/zev_country_lock_service.dart';
import '../../../core/widgets/zev_country_picker.dart';

/// Clearmorphic Bottom Sheet for managing account country locks,
/// viewing 60-day presence streak status, and submitting Country Change Appeals.
class ZevCountryAppealSheet extends StatefulWidget {
  final CountryStanding? currentStanding;
  final VoidCallback? onAppealSubmitted;

  const ZevCountryAppealSheet({
    super.key,
    this.currentStanding,
    this.onAppealSubmitted,
  });

  static Future<void> show(BuildContext context, {CountryStanding? standing, VoidCallback? onSubmitted}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ZevCountryAppealSheet(
        currentStanding: standing,
        onAppealSubmitted: onSubmitted,
      ),
    );
  }

  @override
  State<ZevCountryAppealSheet> createState() => _ZevCountryAppealSheetState();
}

class _ZevCountryAppealSheetState extends State<ZevCountryAppealSheet> {
  final TextEditingController _reasonCtrl = TextEditingController();
  final TextEditingController _explanationCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  ZevCountry? _selectedTargetCountry;
  File? _supportingDocFile;
  bool _isSubmitting = false;
  bool _isLoadingAppeals = true;
  String? _errorMessage;
  List<CountryAppealItem> _pastAppeals = [];

  final List<String> _quickReasons = [
    'Permanent Relocation / Immigration',
    'Working Abroad / Work Visa',
    'Higher Education / University Student',
    'Long-Term Travel (> 6 Months)',
    'Family Reunion',
    'Incorrect Initial Registration Country',
  ];

  @override
  void initState() {
    super.initState();
    _loadAppeals();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _explanationCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAppeals() async {
    setState(() => _isLoadingAppeals = true);
    final appeals = await ZevCountryLockService.instance.fetchUserAppeals();
    if (!mounted) return;
    setState(() {
      _pastAppeals = appeals;
      _isLoadingAppeals = false;
    });
  }

  Future<void> _pickDocument() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() {
          _supportingDocFile = File(picked.path);
        });
      }
    } catch (e) {
      debugPrint('Error picking document: $e');
    }
  }

  Future<void> _submitAppeal() async {
    if (_selectedTargetCountry == null) {
      setState(() => _errorMessage = 'Please select your destination country.');
      return;
    }

    final reason = _reasonCtrl.text.trim();
    if (reason.length < 10) {
      setState(() => _errorMessage = 'Please provide a clear reason (minimum 10 characters).');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    String? uploadedDocUrl;
    try {
      if (_supportingDocFile != null) {
        final ts = DateTime.now().millisecondsSinceEpoch;
        final ext = _supportingDocFile!.path.split('.').last.toLowerCase();
        uploadedDocUrl = await CloudflareStorageService.instance.upload(
          bucket: 'temp',
          path: 'country_appeal_$ts.$ext',
          file: _supportingDocFile!,
        );
      }

      final res = await ZevCountryLockService.instance.submitAppeal(
        requestedCountry: _selectedTargetCountry!.name,
        reason: reason,
        explanation: _explanationCtrl.text.trim().isNotEmpty ? _explanationCtrl.text.trim() : null,
        documentUrl: uploadedDocUrl,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        HapticFeedback.heavyImpact();
        final messenger = ScaffoldMessenger.of(context);
        widget.onAppealSubmitted?.call();
        await _loadAppeals();
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _reasonCtrl.clear();
          _explanationCtrl.clear();
          _supportingDocFile = null;
          _selectedTargetCountry = null;
        });
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Country Change Appeal submitted successfully! Our moderation team will review it.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      } else {
        setState(() {
          _isSubmitting = false;
          _errorMessage = res['error']?.toString() ?? 'Failed to submit appeal.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final standing = widget.currentStanding;
    final boundCountryName = standing?.boundCountry ?? 'Unknown';
    final boundCountry = ZevCountry.findByNameOrCode(boundCountryName);
    final hasActiveAppeal = _pastAppeals.any((a) => a.isPending);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(3),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.public_rounded,
                    color: Color(0xFF2563EB),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account Country & Appeal',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Country binding policy & formal change request',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(
                    Icons.close_rounded,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Content Scrollable
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // 1. Bound Country Card
                _buildBoundCountryCard(isDark, boundCountry, standing),

                const SizedBox(height: 18),

                // 2. 60-Day Presence Streak Banner
                _buildStreakStatusCard(isDark, standing),

                const SizedBox(height: 20),

                // 3. Past or Active Appeals History
                if (_isLoadingAppeals)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (_pastAppeals.isNotEmpty) ...[
                  Text(
                    'Appeals History',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._pastAppeals.map((appeal) => _buildAppealCard(isDark, appeal)),
                  const SizedBox(height: 16),
                ],

                // 4. Submit Appeal Form
                if (hasActiveAppeal)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Color(0xFFD97706), size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'You currently have a Country Change Appeal under review. Our moderation team will update you shortly.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    'Submit Country Change Appeal',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Account country is locked to prevent abuse and adhere to local terms. To update before 60 consecutive days, provide a legitimate explanation.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Destination Country Selector
                  GestureDetector(
                    onTap: () async {
                      final picked = await ZevCountry.show(
                        context,
                        selected: _selectedTargetCountry,
                      );
                      if (picked != null) {
                        setState(() => _selectedTargetCountry = picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (_selectedTargetCountry != null) ...[
                            ZevCountry.buildCircularFlag(
                              _selectedTargetCountry!.code,
                              size: 26,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _selectedTargetCountry!.name,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                          ] else ...[
                            const Icon(Icons.travel_explore_rounded, color: Color(0xFF3B82F6), size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Select Destination Country',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Quick Reason Chips
                  Text(
                    'Quick Reason Selection',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickReasons.map((r) {
                      final isSelected = _reasonCtrl.text == r;
                      return ChoiceChip(
                        label: Text(r),
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                        ),
                        selected: isSelected,
                        selectedColor: const Color(0xFF2563EB),
                        backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                        onSelected: (_) {
                          setState(() {
                            _reasonCtrl.text = r;
                          });
                        },
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 14),

                  // Reason text field
                  TextField(
                    controller: _reasonCtrl,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Describe why your country changed...',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Document Upload (Proof)
                  GestureDetector(
                    onTap: _pickDocument,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _supportingDocFile != null
                                ? Icons.check_circle_rounded
                                : Icons.upload_file_rounded,
                            color: _supportingDocFile != null
                                ? const Color(0xFF10B981)
                                : const Color(0xFF3B82F6),
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _supportingDocFile != null
                                      ? 'Proof Document Attached'
                                      : 'Attach Proof (Optional)',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  _supportingDocFile != null
                                      ? _supportingDocFile!.path.split('/').last
                                      : 'ID, Visa, Residence Permit, or Utility Bill',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (_supportingDocFile != null)
                            IconButton(
                              onPressed: () => setState(() => _supportingDocFile = null),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                        ],
                      ),
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Submit Button
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitAppeal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectanglePlatform.isIos
                          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
                          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Submit Country Change Appeal',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoundCountryCard(bool isDark, ZevCountry country, CountryStanding? standing) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          ZevCountry.buildCircularFlag(
            country.code,
            size: 42,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      country.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_rounded, size: 10, color: Color(0xFF059669)),
                          SizedBox(width: 3),
                          Text(
                            'LOCKED',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Officially bound to this account',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreakStatusCard(bool isDark, CountryStanding? standing) {
    final isAbroad = standing?.isAbroad ?? false;
    final streakDays = standing?.streakDays ?? 0;
    final daysRemaining = standing?.daysRemaining ?? 60;
    final detectedCountry = standing?.detectedCountry ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isAbroad
            ? const Color(0xFF3B82F6).withValues(alpha: 0.08)
            : const Color(0xFF10B981).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isAbroad
              ? const Color(0xFF3B82F6).withValues(alpha: 0.25)
              : const Color(0xFF10B981).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isAbroad ? Icons.flight_takeoff_rounded : Icons.verified_user_rounded,
                color: isAbroad ? const Color(0xFF2563EB) : const Color(0xFF059669),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isAbroad
                      ? 'Detected in $detectedCountry'
                      : 'Verified in Bound Country',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (isAbroad)
                Text(
                  '$streakDays/60 Days',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2563EB),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (isAbroad) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (streakDays / 60.0).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                valueColor: const AlwaysStoppedAnimation(Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Continuous presence rule: If you remain active in $detectedCountry for 60 consecutive days ($daysRemaining days left), your account will auto-switch without manual review.',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                height: 1.35,
              ),
            ),
          ] else ...[
            Text(
              'Your detected device IP corresponds to your account country. Everything is in sync.',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAppealCard(bool isDark, CountryAppealItem appeal) {
    Color badgeColor;
    String badgeText;
    IconData badgeIcon;

    switch (appeal.status) {
      case 'approved':
        badgeColor = const Color(0xFF10B981);
        badgeText = 'Approved';
        badgeIcon = Icons.check_circle_rounded;
        break;
      case 'rejected':
        badgeColor = const Color(0xFFEF4444);
        badgeText = 'Rejected';
        badgeIcon = Icons.cancel_rounded;
        break;
      case 'under_review':
        badgeColor = const Color(0xFFF59E0B);
        badgeText = 'Under Review';
        badgeIcon = Icons.search_rounded;
        break;
      default:
        badgeColor = const Color(0xFF6366F1);
        badgeText = 'Pending Review';
        badgeIcon = Icons.schedule_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${appeal.currentCountry} ➔ ${appeal.requestedCountry}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(badgeIcon, size: 11, color: badgeColor),
                    const SizedBox(width: 4),
                    Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            appeal.reason,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
            ),
          ),
          if (appeal.adminResponse != null && appeal.adminResponse!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Admin: ${appeal.adminResponse}',
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class RoundedRectanglePlatform {
  static bool get isIos => false;
}
