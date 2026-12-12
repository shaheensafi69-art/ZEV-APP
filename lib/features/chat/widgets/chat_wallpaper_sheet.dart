import 'dart:io';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_toast.dart';
import '../models/chat_theme_model.dart';
import '../services/chat_theme_service.dart';
import '../services/chat_wallpaper_service.dart';

/// Modal bottom sheet allowing users to pick a wallpaper for the chat conversation.
/// Supports 21 built-in wallpapers, gallery upload, and instant full preview.
class ChatWallpaperSheet extends StatefulWidget {
  final String conversationId;
  final String? peerId;
  final ValueChanged<String?>? onWallpaperSelected;
  final int initialTabIndex;

  const ChatWallpaperSheet({
    super.key,
    required this.conversationId,
    this.peerId,
    this.onWallpaperSelected,
    this.initialTabIndex = 0,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    String? peerId,
    ValueChanged<String?>? onWallpaperSelected,
    int initialTabIndex = 0,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => ChatWallpaperSheet(
        conversationId: conversationId,
        peerId: peerId,
        onWallpaperSelected: onWallpaperSelected,
        initialTabIndex: initialTabIndex,
      ),
    );
  }

  @override
  State<ChatWallpaperSheet> createState() => _ChatWallpaperSheetState();
}

class _ChatWallpaperSheetState extends State<ChatWallpaperSheet> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  String? _activeWallpaper;
  String? _activeThemeId;
  int _selectedTab = 0; // 0: Themes (21), 1: Wallpapers (21)

  String get _effectiveKey => widget.conversationId.isNotEmpty
      ? widget.conversationId
      : (widget.peerId != null && widget.peerId!.isNotEmpty
          ? 'direct_${widget.peerId}'
          : '');

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTabIndex;
    _activeWallpaper = ChatWallpaperService.instance.getWallpaper(
      _effectiveKey,
      peerId: widget.peerId,
    );
    _activeThemeId = ChatThemeService.instance.getTheme(
      _effectiveKey,
      peerId: widget.peerId,
    ).id;
  }

  Future<void> _selectTheme(ChatThemeModel theme) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _activeThemeId = theme.id;
    });
    await ChatThemeService.instance.setTheme(
      conversationId: _effectiveKey,
      peerId: widget.peerId,
      themeId: theme.id,
      syncMatchingWallpaper: false,
    );
    if (!mounted) return;
    ZevToast.showSuccess(
      context,
      'Applied theme: ${theme.name}',
      icon: Icons.palette_rounded,
    );
  }

  Future<void> _resetThemeToDefault() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _activeThemeId = 'theme_21';
    });
    await ChatThemeService.instance.setTheme(
      conversationId: _effectiveKey,
      peerId: widget.peerId,
      themeId: 'default',
      syncMatchingWallpaper: false,
    );
    if (!mounted) return;
    ZevToast.showInfo(
      context,
      'Theme reset to system light/dark',
      icon: Icons.brightness_auto_rounded,
    );
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 88,
      );
      if (picked == null || !mounted) return;

      setState(() => _isUploading = true);

      final url = await ChatWallpaperService.instance
          .uploadAndSetCustomWallpaper(
        conversationId: _effectiveKey,
        imageFile: File(picked.path),
      );

      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _activeWallpaper = url;
      });

      widget.onWallpaperSelected?.call(url);
      Navigator.pop(context);

      ZevToast.showSuccess(
        context,
        'Chat wallpaper updated!',
        icon: Icons.wallpaper_rounded,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ZevToast.showError(
        context,
        'Failed to set custom wallpaper: $e',
      );
    }
  }

  Future<void> _selectBuiltin(String assetPath) async {
    HapticFeedback.selectionClick();
    _previewWallpaper(assetPath);
  }

  void _previewWallpaper(String wallpaperPath) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _WallpaperPreviewScreen(
          conversationId: _effectiveKey,
          wallpaperPath: wallpaperPath,
          onApply: () async {
            await ChatWallpaperService.instance.setWallpaper(
              conversationId: _effectiveKey,
              peerId: widget.peerId,
              wallpaperUrl: wallpaperPath,
            );
            if (mounted) {
              setState(() => _activeWallpaper = wallpaperPath);
              widget.onWallpaperSelected?.call(wallpaperPath);
              Navigator.pop(context); // close preview
              Navigator.pop(context); // close sheet
              ZevToast.showSuccess(
                context,
                'Chat wallpaper set!',
                icon: Icons.wallpaper_rounded,
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _removeWallpaper() async {
    HapticFeedback.mediumImpact();
    await ChatWallpaperService.instance.setWallpaper(
      conversationId: _effectiveKey,
      peerId: widget.peerId,
      wallpaperUrl: null,
    );
    if (!mounted) return;
    setState(() => _activeWallpaper = null);
    widget.onWallpaperSelected?.call(null);
    Navigator.pop(context);
    ZevToast.showInfo(
      context,
      'Wallpaper reset to default.',
      icon: Icons.refresh_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final builtin = ChatWallpaperService.builtinWallpapers;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.82,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.97),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.white.withValues(alpha: 0.9),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pull bar
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title and Actions Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          gradient: ZevColors.brandGradient,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.wallpaper_rounded,
                            color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chat Appearance & Themes',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                            ),
                          ),
                          Text(
                            '21 Custom Themes, Bubbles & Wallpapers',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : ZevColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_activeWallpaper != null)
                    TextButton.icon(
                      onPressed: _removeWallpaper,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Reset', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(
                        foregroundColor: ZevColors.errorRed,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Dual Tabs: Themes (21) vs Wallpapers (21)
              Row(
                children: [
                  Expanded(
                    child: _buildTabPill(
                      label: '🎨 Themes & Bubbles (21)',
                      index: 0,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildTabPill(
                      label: '🖼 Wallpapers (21)',
                      index: 1,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_selectedTab == 0) ...[
                // Default System Theme Quick Action
                _buildActionCard(
                  icon: Icons.brightness_auto_rounded,
                  label: 'Default Theme (System Light / Dark)',
                  gradient: isDark
                      ? const LinearGradient(
                          colors: [Color(0xFF1E293B), Color(0xFF334155)],
                        )
                      : const LinearGradient(
                          colors: [Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
                        ),
                  textColor: isDark ? Colors.white : ZevColors.deepNavy,
                  iconColor: isDark ? Colors.white : ZevColors.deepNavy,
                  onTap: _resetThemeToDefault,
                ),
                const SizedBox(height: 12),

                // Themes Grid (21 themes with live bubble previews)
                Expanded(
                  child: GridView.builder(
                    physics: const BouncingScrollPhysics(),
                    itemCount: ChatThemeModel.allThemes.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.88,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemBuilder: (context, index) {
                      final theme = ChatThemeModel.allThemes[index];
                      final isSelected = _activeThemeId == theme.id;
                      return _buildThemeCard(theme, isSelected, isDark);
                    },
                  ),
                ),
              ] else ...[
                // Action Options (Gallery & Default)
                Row(
                  children: [
                    Expanded(
                      child: _buildActionCard(
                        icon: Icons.photo_library_rounded,
                        label: 'Choose from Gallery',
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                        ),
                        isLoading: _isUploading,
                        onTap: _pickFromGallery,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildActionCard(
                        icon: Icons.palette_outlined,
                        label: 'Default Theme',
                        gradient: isDark
                            ? const LinearGradient(
                                colors: [Color(0xFF1E293B), Color(0xFF334155)],
                              )
                            : const LinearGradient(
                                colors: [Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
                              ),
                        textColor: isDark ? Colors.white : ZevColors.deepNavy,
                        iconColor: isDark ? Colors.white : ZevColors.deepNavy,
                        onTap: _removeWallpaper,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Text(
                  'WALLPAPER COLLECTION (${builtin.length})',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : ZevColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),

                // Wallpapers Grid
                Expanded(
                  child: GridView.builder(
                    physics: const BouncingScrollPhysics(),
                    itemCount: builtin.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 0.62,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemBuilder: (context, index) {
                      final path = builtin[index];
                      final isSelected = _activeWallpaper == path;

                      return GestureDetector(
                        onTap: () => _selectBuiltin(path),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? ZevColors.secondaryBlue
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : const Color(0xFFE2E8F0)),
                              width: isSelected ? 2.5 : 1,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: ZevColors.secondaryBlue
                                          .withValues(alpha: 0.35),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.asset(
                                  path,
                                  fit: BoxFit.cover,
                                ),
                                if (isSelected)
                                  Container(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    child: const Center(
                                      child: CircleAvatar(
                                        radius: 14,
                                        backgroundColor: ZevColors.secondaryBlue,
                                        child: Icon(
                                          Icons.check_rounded,
                                          color: Colors.white,
                                          size: 18,
                                        ),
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
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String label,
    required Gradient gradient,
    Color textColor = Colors.white,
    Color iconColor = Colors.white,
    bool isLoading = false,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabPill({
    required String label,
    required int index,
    required bool isDark,
  }) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedTab = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? ZevColors.primaryBlue
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? ZevColors.primaryBlue
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : const Color(0xFFE2E8F0)),
            width: 1.2,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isSelected
                  ? Colors.white
                  : (isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B)),
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeCard(ChatThemeModel theme, bool isSelected, bool isDark) {
    return GestureDetector(
      onTap: () => _selectTheme(theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131927) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? theme.primaryAccent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : const Color(0xFFE2E8F0)),
            width: isSelected ? 2.2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: theme.primaryAccent.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Subtle thematic ambient background gradient
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.primaryAccent.withValues(alpha: isDark ? 0.12 : 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),

              // Mini Chat Bubble Previews inside the card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Incoming preview bubble
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: isDark ? theme.incomingBgDark : theme.incomingBgLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? theme.bubbleBorderDark : theme.bubbleBorderLight,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          'Hey there! ✨',
                          style: TextStyle(
                            color: isDark
                                ? theme.incomingTextColorDark
                                : theme.incomingTextColorLight,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Outgoing preview bubble
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: isDark
                              ? theme.outgoingGradientDark
                              : theme.outgoingGradientLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? theme.bubbleBorderDark : theme.bubbleBorderLight,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          'Looks great! 💫',
                          style: TextStyle(
                            color: isDark
                                ? theme.outgoingTextColorDark
                                : theme.outgoingTextColorLight,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const Spacer(),

                    // Theme Name & Color Dots
                    Row(
                      children: [
                        // Accent color dot
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: theme.primaryAccent,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: theme.primaryAccent.withValues(alpha: 0.5),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            theme.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isDark ? Colors.white : ZevColors.deepNavy,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (isSelected)
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: theme.primaryAccent,
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full screen wallpaper preview with simulated chat bubbles
class _WallpaperPreviewScreen extends StatelessWidget {
  final String conversationId;
  final String wallpaperPath;
  final VoidCallback onApply;

  const _WallpaperPreviewScreen({
    required this.conversationId,
    required this.wallpaperPath,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Wallpaper
          wallpaperPath.startsWith('http')
              ? CachedNetworkImage(
                  imageUrl: wallpaperPath,
                  fit: BoxFit.cover,
                )
              : Image.asset(
                  wallpaperPath,
                  fit: BoxFit.cover,
                ),

          // Subtle Darkening for chat readability
          Container(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.1),
          ),

          // Dummy Chat preview bubbles
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 70),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF131927)
                            : Colors.white.withValues(alpha: 0.95),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                          bottomLeft: Radius.circular(4),
                          bottomRight: Radius.circular(16),
                        ),
                      ),
                      child: Text(
                        'This is how your chat wallpaper will look! ✨',
                        style: TextStyle(
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        gradient: ZevColors.brandGradient,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                          bottomLeft: Radius.circular(16),
                          bottomRight: Radius.circular(4),
                        ),
                      ),
                      child: const Text(
                        'Looks absolutely amazing! 🔥',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Top Back Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Text(
                      'Preview Wallpaper',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Action Bar: "Set Wallpaper"
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ElevatedButton(
                  onPressed: onApply,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ZevColors.primaryBlue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    elevation: 6,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 20),
                      SizedBox(width: 10),
                      Text(
                        'Set for this Chat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
