import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_web_shell.dart';
import '../../../core/navigation/zev_web_router.dart';
import '../../feed/screens/post_detail_screen.dart';
import '../../reels/models/reel_item.dart';
import '../../reels/widgets/reel_player_item.dart';

/// Screen displaying Shared Media, Documents, Links, and Reels/Feed for a chat conversation.
class ChatSharedMediaScreen extends StatefulWidget {
  final String conversationId;
  final String peerName;
  final int initialTabIndex;

  const ChatSharedMediaScreen({
    super.key,
    required this.conversationId,
    required this.peerName,
    this.initialTabIndex = 0,
  });

  static Future<void> open(
    BuildContext context, {
    required String conversationId,
    required String peerName,
    int initialTabIndex = 0,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        settings: RouteSettings(
          name: conversationId.isNotEmpty
              ? '/messages?id=$conversationId'
              : '/messages',
        ),
        builder: (_) => ChatSharedMediaScreen(
          conversationId: conversationId,
          peerName: peerName,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  @override
  State<ChatSharedMediaScreen> createState() => _ChatSharedMediaScreenState();
}

class _ChatSharedMediaScreenState extends State<ChatSharedMediaScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _supabase = Supabase.instance.client;

  bool _isLoading = true;
  List<Map<String, dynamic>> _mediaItems = [];
  List<Map<String, dynamic>> _docItems = [];
  List<Map<String, dynamic>> _linkItems = [];
  List<Map<String, dynamic>> _reelsAndPosts = [];

  static final RegExp _urlRegex = RegExp(
    r'(https?:\/\/[^\s]+|www\.[^\s]+)',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 3),
    );
    _loadAllSharedContent();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllSharedContent() async {
    if (widget.conversationId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final rows = await _supabase
          .from('direct_messages')
          .select(
            'id, sender_id, message_text, attachment_url, attachment_type, file_name, file_size, message_type, mime_type, created_at',
          )
          .eq('conversation_id', widget.conversationId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false)
          .limit(400);

      final List<Map<String, dynamic>> rawList =
          List<Map<String, dynamic>>.from(rows as List);

      final List<Map<String, dynamic>> media = [];
      final List<Map<String, dynamic>> docs = [];
      final List<Map<String, dynamic>> links = [];
      final List<Map<String, dynamic>> reelsPosts = [];

      for (final item in rawList) {
        final text = (item['message_text']?.toString() ?? '').trim();
        final url = (item['attachment_url']?.toString() ?? '').trim();
        final type = (item['attachment_type']?.toString() ??
                item['message_type']?.toString() ??
                '')
            .toLowerCase();

        // 1. Shared Reels & Feed Posts
        if (type == 'reel_share' ||
            type == 'post_share' ||
            (item['file_name'] != null &&
                (type.contains('share') || type.contains('reel') || type.contains('post')))) {
          reelsPosts.add(item);
          continue;
        }

        // 2. Photos & Videos
        if (url.isNotEmpty &&
            (type == 'image' ||
                type == 'video' ||
                url.endsWith('.jpg') ||
                url.endsWith('.jpeg') ||
                url.endsWith('.png') ||
                url.endsWith('.webp') ||
                url.endsWith('.mp4') ||
                url.endsWith('.mov'))) {
          media.add(item);
        }

        // 3. Documents & Files
        if (type == 'file' ||
            (url.isNotEmpty &&
                type != 'image' &&
                type != 'video' &&
                type != 'audio' &&
                type != 'sticker' &&
                type != 'location' &&
                type != 'contact' &&
                !url.endsWith('.jpg') &&
                !url.endsWith('.png') &&
                !url.endsWith('.webp') &&
                !url.endsWith('.mp4'))) {
          docs.add(item);
        }

        // 4. Web Links inside message text
        if (text.isNotEmpty && _urlRegex.hasMatch(text)) {
          final matches = _urlRegex.allMatches(text);
          for (final m in matches) {
            final extractedUrl = m.group(0) ?? '';
            if (extractedUrl.isNotEmpty) {
              links.add({
                ...item,
                'extracted_url': extractedUrl.startsWith('www.')
                    ? 'https://$extractedUrl'
                    : extractedUrl,
              });
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _mediaItems = media;
          _docItems = docs;
          _linkItems = links;
          _reelsAndPosts = reelsPosts;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ChatSharedMediaScreen] _loadAllSharedContent error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openImageFullscreen(String imageUrl) {
    if (imageUrl.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4.0,
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSharedTarget(Map<String, dynamic> item) async {
    final targetId = (item['file_name']?.toString() ?? '').trim();
    if (targetId.isEmpty) return;
    final type = (item['attachment_type']?.toString() ??
            item['message_type']?.toString() ??
            '')
        .toLowerCase();
    final isReel = type == 'reel_share';

    if (!isReel) {
      PostDetailScreen.open(context, postId: targetId);
      return;
    }

    try {
      final res = await _supabase
          .from('reels')
          .select(
            'id, user_id, title, description, video_url, thumbnail_url, views_count, likes_count, comments_count, created_at',
          )
          .eq('id', targetId)
          .maybeSingle();

      if (res != null && mounted) {
        final reel = ReelItem(
          id: res['id'].toString(),
          userId: res['user_id']?.toString() ?? '',
          authorUsername: item['mime_type']?.toString() ?? 'creator',
          authorFullName: '',
          authorAvatar: '',
          isVerified: false,
          videoUrl: res['video_url']?.toString() ?? '',
          thumbnailUrl: res['thumbnail_url']?.toString(),
          title: res['title']?.toString() ?? '',
          description: res['description']?.toString() ?? '',
          viewsCount: (res['views_count'] as num?)?.toInt() ?? 0,
          likesCount: (res['likes_count'] as num?)?.toInt() ?? 0,
          commentsCount: (res['comments_count'] as num?)?.toInt() ?? 0,
          createdAt: DateTime.tryParse(res['created_at']?.toString() ?? '') ??
              DateTime.now(),
        );
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                title: Text(reel.title.isNotEmpty ? reel.title : 'Reel'),
              ),
              body: ReelPlayerItem(
                reel: reel,
                isActive: true,
                isGlobalMuted: false,
                onToggleMute: () {},
              ),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('[ChatSharedMediaScreen] _openSharedTarget reel error: $e');
    }
  }

  Future<void> _launchUrlString(String urlStr) async {
    try {
      final uri = Uri.parse(urlStr);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatBytes(dynamic size) {
    if (size == null) return '';
    final bytes = (size is num) ? size.toInt() : int.tryParse(size.toString()) ?? 0;
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDate(dynamic dateStr) {
    if (dateStr == null) return '';
    final dt = DateTime.tryParse(dateStr.toString())?.toLocal();
    if (dt == null) return '';
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Widget _buildGlassCard({
    required Widget child,
    required bool isDark,
    EdgeInsetsGeometry? margin,
    EdgeInsetsGeometry? padding,
  }) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: padding ?? const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF131D2E).withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.75),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ZevWebShell(
      activeIndex: 5,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: isDark
              ? const Color(0xFF0C1322).withValues(alpha: 0.75)
              : const Color(0xFFF8FAFC).withValues(alpha: 0.82),
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: isDark ? Colors.white : ZevColors.deepNavy,
          centerTitle: false,
          flexibleSpace: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(color: Colors.transparent),
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.of(context).pop();
              } else {
                ZevWebRouter.navigateToTab(context, 5);
              }
            },
          ),
        title: Text(
          widget.peerName.isNotEmpty ? widget.peerName : 'Shared Content',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              height: 44,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF142033).withValues(alpha: 0.6)
                    : const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.75),
                  width: 1,
                ),
              ),
              child: TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: ZevColors.primaryBlue,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.38),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: Colors.white,
                unselectedLabelColor: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  Tab(text: 'Media (${_mediaItems.length})'),
                  Tab(text: 'Docs (${_docItems.length})'),
                  Tab(text: 'Links (${_linkItems.length})'),
                  Tab(text: 'Reels (${_reelsAndPosts.length})'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
          gradient: isDark
              ? const RadialGradient(
                  center: Alignment(0, -0.75),
                  radius: 1.35,
                  colors: [
                    Color(0xFF142138),
                    Color(0xFF0C1220),
                    Color(0xFF080D17),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFEFF6FF),
                    Color(0xFFF8FAFC),
                  ],
                ),
        ),
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildMediaTab(isDark),
                  _buildDocsTab(isDark),
                  _buildLinksTab(isDark),
                  _buildReelsAndPostsTab(isDark),
                ],
              ),
      ),
    ),
  );
  }

  // ==================== 1. Media Tab (Photos & Videos) ====================
  Widget _buildMediaTab(bool isDark) {
    if (_mediaItems.isEmpty) {
      return _buildEmptyState(
        icon: Icons.photo_library_outlined,
        title: 'No Shared Media',
        subtitle: 'Photos and videos shared in this chat will appear here.',
        isDark: isDark,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAllSharedContent,
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 6,
          mainAxisSpacing: 6,
        ),
        itemCount: _mediaItems.length,
        itemBuilder: (context, index) {
          final item = _mediaItems[index];
          final url = item['attachment_url']?.toString() ?? '';
          final type = (item['attachment_type']?.toString() ??
                  item['message_type']?.toString() ??
                  '')
              .toLowerCase();
          final isVid = type == 'video' || url.endsWith('.mp4') || url.endsWith('.mov');

          return GestureDetector(
            onTap: () {
              if (url.isNotEmpty && !isVid) {
                _openImageFullscreen(url);
              } else if (url.isNotEmpty && isVid) {
                _launchUrlString(url);
              }
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.04),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(
                        color: isDark
                            ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                            : const Color(0xFFE2E8F0),
                      ),
                      errorWidget: (_, _, _) => Container(
                        color: isDark
                            ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                            : const Color(0xFFE2E8F0),
                        child: const Icon(Icons.broken_image_rounded, size: 24),
                      ),
                    ),
                    if (isVid) ...[
                      // Frosted glass play icon in center
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3),
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Video pill badge at bottom right
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              color: Colors.black.withValues(alpha: 0.45),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.videocam_rounded, color: Colors.white, size: 11),
                                  SizedBox(width: 2),
                                  Text(
                                    'Video',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==================== 2. Docs Tab (Documents & Files) ====================
  Widget _buildDocsTab(bool isDark) {
    if (_docItems.isEmpty) {
      return _buildEmptyState(
        icon: Icons.insert_drive_file_outlined,
        title: 'No Shared Documents',
        subtitle: 'Documents and files sent in this chat will appear here.',
        isDark: isDark,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAllSharedContent,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: _docItems.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = _docItems[index];
          final name = item['file_name']?.toString() ?? 'Document';
          final sizeStr = _formatBytes(item['file_size']);
          final dateStr = _formatDate(item['created_at']);
          final url = item['attachment_url']?.toString() ?? '';

          IconData iconData = Icons.insert_drive_file_rounded;
          Color iconColor = const Color(0xFF64748B);
          final lowerName = name.toLowerCase();
          if (lowerName.endsWith('.pdf')) {
            iconData = Icons.picture_as_pdf_rounded;
            iconColor = const Color(0xFFEF4444);
          } else if (lowerName.endsWith('.doc') || lowerName.endsWith('.docx')) {
            iconData = Icons.description_rounded;
            iconColor = const Color(0xFF3B82F6);
          } else if (lowerName.endsWith('.zip') || lowerName.endsWith('.rar')) {
            iconData = Icons.folder_zip_rounded;
            iconColor = const Color(0xFFF59E0B);
          }

          return _buildGlassCard(
            isDark: isDark,
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: iconColor.withValues(alpha: 0.28),
                      width: 1,
                    ),
                  ),
                  child: Icon(iconData, color: iconColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [if (sizeStr.isNotEmpty) sizeStr, if (dateStr.isNotEmpty) dateStr]
                            .join(' • '),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                if (url.isNotEmpty)
                  GestureDetector(
                    onTap: () => _launchUrlString(url),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ZevColors.primaryBlue.withValues(alpha: 0.12),
                        border: Border.all(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: const Icon(
                        Icons.download_rounded,
                        size: 18,
                        color: ZevColors.primaryBlue,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ==================== 3. Links Tab (Web Links) ====================
  Widget _buildLinksTab(bool isDark) {
    if (_linkItems.isEmpty) {
      return _buildEmptyState(
        icon: Icons.link_rounded,
        title: 'No Shared Links',
        subtitle: 'Web links and URLs shared in this chat will appear here.',
        isDark: isDark,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAllSharedContent,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: _linkItems.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = _linkItems[index];
          final link = item['extracted_url']?.toString() ?? '';
          final text = item['message_text']?.toString() ?? '';
          final dateStr = _formatDate(item['created_at']);

          String host = '';
          try {
            host = Uri.parse(link).host;
          } catch (_) {}
          if (host.isEmpty) host = link;

          return _buildGlassCard(
            isDark: isDark,
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: ZevColors.primaryBlue.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.language_rounded,
                            size: 13,
                            color: ZevColors.primaryBlue,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            host,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: ZevColors.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (dateStr.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          dateStr,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? const Color(0xFF64748B)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    GestureDetector(
                      onTap: () => _copyToClipboard(link, 'Link'),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                        ),
                        child: Icon(
                          Icons.copy_rounded,
                          size: 15,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => _launchUrlString(link),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          link,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF38BDF8),
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 14,
                        color: Color(0xFF38BDF8),
                      ),
                    ],
                  ),
                ),
                if (text.isNotEmpty && text != link) ...[
                  const SizedBox(height: 6),
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF475569),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ==================== 4. Reels & Posts Tab ====================
  Widget _buildReelsAndPostsTab(bool isDark) {
    if (_reelsAndPosts.isEmpty) {
      return _buildEmptyState(
        icon: Icons.video_collection_outlined,
        title: 'No Reels or Posts',
        subtitle: 'Reels and feed posts shared in this chat will appear here.',
        isDark: isDark,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAllSharedContent,
      child: GridView.builder(
        padding: const EdgeInsets.all(12),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.75,
        ),
        itemCount: _reelsAndPosts.length,
        itemBuilder: (context, index) {
          final item = _reelsAndPosts[index];
          final type = (item['attachment_type']?.toString() ??
                  item['message_type']?.toString() ??
                  '')
              .toLowerCase();
          final isReel = type == 'reel_share';
          final thumbnail = item['attachment_url']?.toString() ?? '';
          final title = item['message_text']?.toString() ??
              (isReel ? 'Shared Reel' : 'Shared Post');
          final author = item['mime_type']?.toString() ?? '';

          return GestureDetector(
            onTap: () => _openSharedTarget(item),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131D2E) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.75),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumbnail.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: thumbnail,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => Container(
                          color: isDark
                              ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                              : const Color(0xFFE2E8F0),
                        ),
                        errorWidget: (_, _, _) => Container(
                          color: isDark
                              ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                              : const Color(0xFFE2E8F0),
                          child: Icon(
                            isReel ? Icons.movie_creation_rounded : Icons.image_rounded,
                            size: 32,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      )
                    else
                      Container(
                        color: isDark
                            ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                            : const Color(0xFFE2E8F0),
                        child: Icon(
                          isReel ? Icons.movie_creation_rounded : Icons.image_rounded,
                          size: 36,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    // Frosted Type Badge Top-Left
                    Positioned(
                      top: 8,
                      left: 8,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isReel ? Icons.play_arrow_rounded : Icons.auto_awesome_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isReel ? 'Reel' : 'Post',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Bottom gradient caption
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 24, 10, 8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.88),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (author.isNotEmpty)
                              Text(
                                '@$author',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF38BDF8),
                                ),
                              ),
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==================== Empty State ====================
  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF131D2E).withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.75),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: ZevColors.primaryBlue.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ZevColors.primaryBlue.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Icon(icon, size: 32, color: ZevColors.primaryBlue),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : ZevColors.deepNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
