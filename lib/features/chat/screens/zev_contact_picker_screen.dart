import 'package:fast_contacts/fast_contacts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_web_shell.dart';

/// Next-Generation Device Contact Picker for ZEV.
/// Reads real native contacts from device address book using `fast_contacts`.
/// Fully respects runtime permissions and supports multi-number selection.
class ZevContactPickerScreen extends StatefulWidget {
  const ZevContactPickerScreen({super.key});

  static Future<Map<String, String>?> pickContact(BuildContext context) {
    HapticFeedback.lightImpact();
    return Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/select-contact'),
        builder: (_) => const ZevContactPickerScreen(),
      ),
    );
  }

  @override
  State<ZevContactPickerScreen> createState() => _ZevContactPickerScreenState();
}

class _ZevContactPickerScreenState extends State<ZevContactPickerScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<Contact> _allContacts = [];
  List<Contact> _filteredContacts = [];
  bool _isLoading = true;
  bool _permissionDenied = false;

  final List<List<Color>> _avatarGradients = [
    [const Color(0xFF00D4FF), const Color(0xFF536DFE)],
    [const Color(0xFF10B981), const Color(0xFF059669)],
    [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
    [const Color(0xFFF59E0B), const Color(0xFFD97706)],
    [const Color(0xFFEC4899), const Color(0xFFBE185D)],
    [const Color(0xFF06B6D4), const Color(0xFF0284C7)],
  ];

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    _requestAndLoadContacts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _requestAndLoadContacts() async {
    setState(() {
      _isLoading = true;
      _permissionDenied = false;
    });

    final status = await Permission.contacts.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _permissionDenied = true;
        });
      }
      return;
    }

    try {
      final contacts = await FastContacts.getAllContacts();
      // Filter only contacts with at least one phone number
      final validContacts = contacts.where((c) {
        return c.phones.isNotEmpty && c.phones.any((p) => p.number.trim().isNotEmpty);
      }).toList();

      // Sort alphabetically by display name
      validContacts.sort((a, b) {
        final nameA = a.displayName.trim();
        final nameB = b.displayName.trim();
        if (nameA.isEmpty) return 1;
        if (nameB.isEmpty) return -1;
        return nameA.toLowerCase().compareTo(nameB.toLowerCase());
      });

      if (mounted) {
        setState(() {
          _allContacts = validContacts;
          _filteredContacts = validContacts;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ZevContactPicker] Error loading contacts: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _onSearchChanged() {
    final query = _searchCtrl.text.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() => _filteredContacts = _allContacts);
      return;
    }

    setState(() {
      _filteredContacts = _allContacts.where((c) {
        final nameMatch = c.displayName.toLowerCase().contains(query);
        final phoneMatch = c.phones.any((p) => p.number.replaceAll(RegExp(r'\s+'), '').contains(query));
        return nameMatch || phoneMatch;
      }).toList();
    });
  }

  void _selectContact(Contact contact) {
    HapticFeedback.selectionClick();
    final validPhones = contact.phones
        .map((p) => p.number.trim())
        .where((n) => n.isNotEmpty)
        .toList();

    if (validPhones.isEmpty) return;

    final displayName = contact.displayName.trim().isNotEmpty
        ? contact.displayName.trim()
        : 'Contact';

    if (validPhones.length == 1) {
      Navigator.pop(context, {
        'name': displayName,
        'phone': validPhones.first,
      });
      return;
    }

    // Multiple numbers: show selector sheet
    _showNumberPickerSheet(displayName, contact.phones);
  }

  void _showNumberPickerSheet(String name, List<Phone> phones) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Choose Phone Number',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : ZevColors.deepNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Select which number to share for $name',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 14),
              ...phones.map((phone) {
                final label = phone.label.trim().isNotEmpty ? phone.label.trim() : 'Phone';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.phone_rounded, color: Color(0xFF0284C7), size: 18),
                  ),
                  title: Text(
                    phone.number,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : ZevColors.deepNavy,
                    ),
                  ),
                  subtitle: Text(
                    label.toUpperCase(),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF0284C7), fontWeight: FontWeight.w700),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF94A3B8)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    Navigator.pop(context, {
                      'name': name,
                      'phone': phone.number.trim(),
                    });
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;

    return ZevWebShell(
      activeIndex: 5,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: isDark ? Colors.white : ZevColors.deepNavy,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Select Contact',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: isDark ? Colors.white : ZevColors.deepNavy,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              color: isDark ? Colors.white70 : ZevColors.deepNavy,
            ),
            onPressed: _requestAndLoadContacts,
            tooltip: 'Refresh Contacts',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131927) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchCtrl,
                style: TextStyle(
                  color: isDark ? Colors.white : ZevColors.deepNavy,
                  fontSize: 14.5,
                ),
                decoration: InputDecoration(
                  hintText: 'Search contacts by name or number...',
                  hintStyle: TextStyle(
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    fontSize: 13.5,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    size: 20,
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ),
          ),

          // Total Count Badge
          if (!_isLoading && !_permissionDenied)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Text(
                    '${_filteredContacts.length} Contacts',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),

          // Body Content
          Expanded(child: _buildBody(isDark)),
        ],
      ),
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 2.8,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF00D4FF)),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Reading device contacts...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.contacts_rounded,
                  color: Color(0xFFEF4444),
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Permission Required',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : ZevColors.deepNavy,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Allow ZEV to access your contacts to share them with friends directly in chat.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () async {
                  await openAppSettings();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D4FF),
                  foregroundColor: const Color(0xFF080D1A),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const Text(
                  'Open Settings',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredContacts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_search_rounded,
                size: 56,
                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              ),
              const SizedBox(height: 12),
              Text(
                'No Contacts Found',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white70 : ZevColors.deepNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Try searching with a different name or number.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      itemCount: _filteredContacts.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      ),
      itemBuilder: (ctx, index) {
        final contact = _filteredContacts[index];
        final name = contact.displayName.trim().isNotEmpty
            ? contact.displayName.trim()
            : 'Unnamed Contact';
        final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
        final primaryPhone = contact.phones.first.number;
        final hasMultiple = contact.phones.length > 1;
        final gradient = _avatarGradients[index % _avatarGradients.length];

        return ListTile(
          onTap: () => _selectContact(contact),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: gradient.first.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
          ),
          title: Text(
            name,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
              letterSpacing: -0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Row(
            children: [
              Text(
                primaryPhone,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              if (hasMultiple) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '+${contact.phones.length - 1} more',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ),
              ],
            ],
          ),
          trailing: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A2234) : const Color(0xFFF1F5F9),
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
              ),
            ),
            child: const Icon(
              Icons.send_rounded,
              color: Color(0xFF00D4FF),
              size: 15,
            ),
          ),
        );
      },
    );
  }
}
