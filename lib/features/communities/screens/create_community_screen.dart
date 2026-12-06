import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/widgets/zev_web_shell.dart';
import '../../main_navigation/screens/zev_main_layout.dart';

class CreateCommunityScreen extends StatefulWidget {
  const CreateCommunityScreen({super.key});

  static Future<bool?> open(BuildContext context) {
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/communities/create'),
        builder: (_) => const CreateCommunityScreen(),
      ),
    );
  }

  @override
  State<CreateCommunityScreen> createState() => _CreateCommunityScreenState();
}

class _CreateCommunityScreenState extends State<CreateCommunityScreen> {
  final _client = Supabase.instance.client;
  final _nameController = TextEditingController();
  final _descController = TextEditingController();

  String _category = 'education';
  bool _isPrivate = false;
  bool _isSubmitting = false;

  final List<Map<String, String>> _categories = [
    {'id': 'education', 'name': 'Education & Academy'},
    {'id': 'trading', 'name': 'Trading & Financial Markets'},
    {'id': 'programming', 'name': 'Programming & Dev'},
    {'id': 'technology', 'name': 'Technology & AI'},
    {'id': 'business', 'name': 'Business & Startups'},
    {'id': 'general', 'name': 'General Discussion'},
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _createCommunity() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a community name")),
      );
      return;
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    setState(() => _isSubmitting = true);

    try {
      final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
      final uniqueSlug = '${slug.isEmpty ? "comm" : slug}-${DateTime.now().millisecondsSinceEpoch % 10000}';

      final res = await _client.from('communities').insert({
        'creator_id': userId,
        'name': name,
        'slug': uniqueSlug,
        'description': _descController.text.trim(),
        'category': _category,
        'is_private': _isPrivate,
        'members_count': 1,
      }).select().single();

      // Automatically add creator as admin
      await _client.from('community_members').insert({
        'community_id': res['id'],
        'user_id': userId,
        'role': 'admin',
      });

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error creating community: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  Widget build(BuildContext context) {
    return ZevWebShell(
      activeIndex: 16,
      child: Scaffold(
      backgroundColor: _isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: _isDark ? const Color(0xFF0B0F19) : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              ZevMainLayout.switchToTab(context, 16);
            }
          },
        ),
        title: Text(
          "Create Community",
          style: TextStyle(color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            "COMMUNITY NAME",
            style: TextStyle(color: _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            style: TextStyle(color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: "e.g. Flutter Masterclass Afghan, Crypto Pro Traders",
              hintStyle: TextStyle(color: _isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8), fontSize: 13),
              filled: true,
              fillColor: _isDark ? const Color(0xFF131927) : Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), width: 1.5)),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            "CATEGORY",
            style: TextStyle(color: _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: _isDark ? const Color(0xFF131927) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _category,
                isExpanded: true,
                dropdownColor: _isDark ? const Color(0xFF131927) : Colors.white,
                iconEnabledColor: _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                style: TextStyle(color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.bold),
                items: _categories.map((c) {
                  return DropdownMenuItem<String>(
                    value: c['id'],
                    child: Text(c['name']!),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _category = val);
                },
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            "DESCRIPTION",
            style: TextStyle(color: _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descController,
            maxLines: 4,
            style: TextStyle(color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: "What is this group about? Who should join?",
              hintStyle: TextStyle(color: _isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8), fontSize: 13),
              filled: true,
              fillColor: _isDark ? const Color(0xFF131927) : Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), width: 1.5)),
            ),
          ),
          const SizedBox(height: 20),

          // Privacy Switch
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _isDark ? const Color(0xFF131927) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
              boxShadow: _isDark
                  ? []
                  : [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              children: [
                Icon(_isPrivate ? Icons.lock_rounded : Icons.public_rounded, color: _isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), size: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isPrivate ? "Private Community" : "Public Community",
                        style: TextStyle(color: _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      Text(
                        _isPrivate ? "Only approved members can view and post" : "Anyone on ZEV can find and view posts",
                        style: TextStyle(color: _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isPrivate,
                  activeThumbColor: _isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                  onChanged: (val) => setState(() => _isPrivate = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _createCommunity,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _isSubmitting
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text("Create Group", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
            ),
          ),
        ],
      ),
    ),
  );
  }
}
