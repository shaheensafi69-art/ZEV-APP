import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_compressor/easy_compressor.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../../core/services/restriction_service.dart';
import '../../../core/services/zev_background_upload_service.dart';
import '../../../core/widgets/zev_web_shell.dart';
import '../../../core/navigation/zev_web_router.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/utils/text_direction_helper.dart';
import '../models/reel_item.dart';
import '../services/reel_video_cache_manager.dart';
import '../widgets/audio_picker_sheet.dart';
import '../widgets/reel_player_item.dart';

/// Flagship Instagram/TikTok-Grade Reel Creation Studio for ZEV.
/// Fully designed in serene Light Mode matching official ZEV branding (#00D4FF / #080D1A).
/// Features dual-mode [Editor | Live Preview], local video playback preview,
/// custom audio track selector, topic taxonomy, Cloudflare R2 upload, and Supabase integration.
class CreateReelScreen extends StatefulWidget {
  final VoidCallback? onReelCreated;
  final AudioTrackItem? preselectedAudio;
  final String? duetVideoUrl;
  final String? duetAuthorUsername;

  const CreateReelScreen({
    super.key,
    this.onReelCreated,
    this.preselectedAudio,
    this.duetVideoUrl,
    this.duetAuthorUsername,
  });

  static Future<void> open(
    BuildContext context, {
    VoidCallback? onReelCreated,
    AudioTrackItem? preselectedAudio,
    String? duetVideoUrl,
    String? duetAuthorUsername,
  }) async {
    final allowed = await RestrictionService.instance.checkAndEnforce(
      context,
      actionName: 'publishing Reels',
    );
    if (!allowed) return;

    if (!context.mounted) return;
    ReelVideoCacheManager().pauseAll();
    await Navigator.of(context).push(
      PageRouteBuilder(
        settings: const RouteSettings(name: '/create-reel'),
        pageBuilder: (context, animation, secondaryAnimation) =>
            CreateReelScreen(
          onReelCreated: onReelCreated,
          preselectedAudio: preselectedAudio,
          duetVideoUrl: duetVideoUrl,
          duetAuthorUsername: duetAuthorUsername,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          const curve = Curves.easeOutCubic;
          final tween = Tween(
            begin: begin,
            end: end,
          ).chain(CurveTween(curve: curve));
          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );
  }

  @override
  State<CreateReelScreen> createState() => _CreateReelScreenState();
}

class _CreateReelScreenState extends State<CreateReelScreen> {
  final supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();

  // Mode: 0 = Editor, 1 = Live Preview
  int _activeMode = 0;

  File? _selectedVideo;
  VideoPlayerController? _videoPreviewCtrl;
  bool _isVideoInitialized = false;
  Duration _videoDuration = Duration.zero;

  // Duet Mode state
  VideoPlayerController? _duetPreviewCtrl;
  bool _isDuetInitialized = false;

  // Instagram-style Cover / Thumbnail state
  File? _customCoverImage;
  String? _generatedPreviewCoverPath;
  int _coverPositionMs = 500;
  Uint8List? _selectedCoverBytes;
  List<Uint8List?> _coverStripFrames = [];
  bool _isLoadingCoverStrip = false;
  Timer? _coverPreviewDebounce;

  bool _isPublishing = false;
  final double _uploadProgress = 0.0;
  final String _uploadStage = '';
  String? _errorMessage;

  // Author details
  String _authorUsername = 'user';
  String _authorFullName = 'ZEV Creator';
  String _authorAvatar = '';
  bool _isVerified = false;

  // Metadata Controllers
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _captionCtrl = TextEditingController();
  final TextEditingController _audioCtrl = TextEditingController();

  // Categories
  String _selectedCategory = "Explore";
  final List<String> _categories = [
    "Analysis",
    "Education",
    "Explore",
    "Trading",
    "Tech",
    "Community",
    "Design",
  ];

  // Quick Trending Hashtags
  final List<String> _quickTags = [
    "#reels",
    "#zev",
    "#viral",
    "#trending",
    "#crypto",
    "#tech",
    "#education",
  ];

  @override
  void initState() {
    super.initState();
    ReelVideoCacheManager().pauseAll();
    if (widget.preselectedAudio != null) {
      _audioCtrl.text =
          '${widget.preselectedAudio!.title} • ${widget.preselectedAudio!.artist}';
    }
    if (widget.duetVideoUrl != null && widget.duetVideoUrl!.isNotEmpty) {
      if (widget.duetAuthorUsername != null) {
        _captionCtrl.text = '#duet with @${widget.duetAuthorUsername} ';
      }
      _initDuetVideo(widget.duetVideoUrl!);
    }
    _loadUserProfile();
    _captionCtrl.addListener(() => setState(() {}));
    _titleCtrl.addListener(() => setState(() {}));
  }

  Future<void> _initDuetVideo(String url) async {
    try {
      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(url),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(0.6);
      ctrl.play();
      if (mounted) {
        setState(() {
          _duetPreviewCtrl = ctrl;
          _isDuetInitialized = true;
        });
      }
    } catch (e) {
      debugPrint("Duet video init error: $e");
    }
  }

  @override
  void dispose() {
    _coverPreviewDebounce?.cancel();
    _titleCtrl.dispose();
    _captionCtrl.dispose();
    _audioCtrl.dispose();
    _videoPreviewCtrl?.dispose();
    _duetPreviewCtrl?.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('profiles')
          .select('username, first_name, last_name, avatar_url, is_verified')
          .eq('id', user.id)
          .maybeSingle();

      if (res != null && mounted) {
        final fn = res['first_name'] ?? '';
        final ln = res['last_name'] ?? '';
        final full = "$fn $ln".trim();
        setState(() {
          _authorUsername =
              res['username'] ?? (full.isNotEmpty ? full : 'user');
          _authorFullName = full.isNotEmpty ? full : 'ZEV Creator';
          _authorAvatar = res['avatar_url'] ?? '';
          _isVerified = res['is_verified'] == true;
          if (widget.preselectedAudio == null && _audioCtrl.text.isEmpty) {
            _audioCtrl.text = "Original Audio - $_authorUsername";
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _pickVideo(ImageSource source) async {
    HapticFeedback.lightImpact();
    ReelVideoCacheManager().pauseAll();
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: 120),
      );
      if (picked != null) {
        final file = File(picked.path);
        _initializePickedVideo(file);
      }
    } catch (e) {
      debugPrint("Reel video pick notice: $e");
    }
  }

  Future<void> _initializePickedVideo(File file) async {
    _coverPreviewDebounce?.cancel();
    _videoPreviewCtrl?.dispose();
    setState(() {
      _selectedVideo = file;
      _isVideoInitialized = false;
      _errorMessage = null;
      _customCoverImage = null;
      _generatedPreviewCoverPath = null;
      _selectedCoverBytes = null;
      _coverStripFrames = [];
      _coverPositionMs = 500;
    });

    try {
      final ctrl = VideoPlayerController.file(file);
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(1.0);
      ctrl.play();

      if (mounted) {
        final dur = ctrl.value.duration;
        final initialPos = dur.inMilliseconds > 0
            ? 500.clamp(0, (dur.inMilliseconds - 50).clamp(0, dur.inMilliseconds))
            : 0;
        setState(() {
          _videoPreviewCtrl = ctrl;
          _isVideoInitialized = true;
          _videoDuration = dur;
          _coverPositionMs = initialPos;
        });
        unawaited(_loadCoverFrameAt(file, initialPos));
        unawaited(_generateCoverStrip(file, dur));
      } else {
        await ctrl.dispose();
      }
    } catch (e) {
      debugPrint("Video preview init warning: $e");
      unawaited(_loadCoverFrameAt(file, 0));
    }
  }

  Future<void> _loadCoverFrameAt(File videoFile, int positionMs) async {
    try {
      Uint8List? bytes = await EasyCompressor().getThumbnail(
        videoFile.path,
        position: Duration(milliseconds: positionMs),
        quality: 80,
        maxHeight: 540,
      );
      if ((bytes == null || bytes.isEmpty) && positionMs > 0) {
        bytes = await EasyCompressor().getThumbnail(
          videoFile.path,
          position: Duration.zero,
          quality: 80,
          maxHeight: 540,
        );
      }
      if (bytes != null && bytes.isNotEmpty && mounted && _selectedVideo?.path == videoFile.path) {
        String? previewPath;
        try {
          final tempDir = await getTemporaryDirectory();
          final previewFile = File(
            '${tempDir.path}/zev_reel_cover_preview_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
          await previewFile.writeAsBytes(bytes, flush: false);
          previewPath = previewFile.path;
        } catch (_) {}

        if (mounted && _selectedVideo?.path == videoFile.path) {
          setState(() {
            _selectedCoverBytes = bytes;
            if (previewPath != null) _generatedPreviewCoverPath = previewPath;
          });
        }
      }
    } catch (e) {
      debugPrint("Cover frame preview notice: $e");
    }
  }

  Future<void> _generateCoverStrip(File videoFile, Duration duration) async {
    const int stripCount = 6;
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return;

    if (mounted) setState(() => _isLoadingCoverStrip = true);
    final frames = List<Uint8List?>.filled(stripCount, null);

    try {
      for (int i = 0; i < stripCount; i++) {
        if (!mounted || _selectedVideo?.path != videoFile.path) break;
        final posMs = ((totalMs * (i + 0.5)) / stripCount).round().clamp(
          0,
          (totalMs - 30).clamp(0, totalMs),
        );
        final bytes = await EasyCompressor().getThumbnail(
          videoFile.path,
          position: Duration(milliseconds: posMs),
          quality: 60,
          maxHeight: 180,
        );
        frames[i] = bytes;
        if (mounted && _selectedVideo?.path == videoFile.path) {
          setState(() {
            _coverStripFrames = List<Uint8List?>.of(frames);
            _selectedCoverBytes ??= bytes;
          });
        }
      }
    } catch (e) {
      debugPrint("Cover strip generation notice: $e");
    } finally {
      if (mounted && _selectedVideo?.path == videoFile.path) {
        setState(() => _isLoadingCoverStrip = false);
      }
    }
  }

  Future<void> _pickCustomCoverImage() async {
    HapticFeedback.selectionClick();
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1920,
        imageQuality: 88,
      );
      if (picked != null && mounted) {
        final file = File(picked.path);
        final bytes = await file.readAsBytes();
        if (mounted) {
          setState(() {
            _customCoverImage = file;
            _selectedCoverBytes = bytes;
          });
        }
      }
    } catch (e) {
      debugPrint("Custom cover pick notice: $e");
    }
  }

  void _onCoverSliderChanged(double value) {
    final posMs = value.round();
    setState(() {
      _customCoverImage = null;
      _coverPositionMs = posMs;
    });
    final video = _selectedVideo;
    if (video == null) return;
    _coverPreviewDebounce?.cancel();
    _coverPreviewDebounce = Timer(const Duration(milliseconds: 140), () {
      if (mounted && _selectedVideo?.path == video.path) {
        unawaited(_loadCoverFrameAt(video, posMs));
      }
    });
  }

  void _insertHashtag(String tag) {
    HapticFeedback.selectionClick();
    final currentText = _captionCtrl.text;
    final space = currentText.isNotEmpty && !currentText.endsWith(' ')
        ? ' '
        : '';
    _captionCtrl.text = "$currentText$space$tag ";
    _captionCtrl.selection = TextSelection.fromPosition(
      TextPosition(offset: _captionCtrl.text.length),
    );
  }

  Future<void> _publishReel() async {
    if (_selectedVideo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a video for your Reel.")),
      );
      return;
    }

    final user = supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please sign in to publish reels.")),
      );
      return;
    }

    final allowed = await RestrictionService.instance.checkAndEnforce(
      context,
      actionName: 'publishing Reels',
    );
    if (!allowed) {
      setState(() => _isPublishing = false);
      return;
    }

    HapticFeedback.mediumImpact();

    // Instant Background Uploading for published reels
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final callback = widget.onReelCreated;
    final videoFile = _selectedVideo!;
    final thumbFile = _customCoverImage ??
        (_generatedPreviewCoverPath != null
            ? File(_generatedPreviewCoverPath!)
            : null);
    final title = _titleCtrl.text.trim();
    final caption = _captionCtrl.text.trim();
    final category = _selectedCategory;
    final duration = _videoDuration;

    ZevBackgroundUploadService.instance.startFeedUpload(
      type: 'reel',
      title: title.isNotEmpty ? title : 'Reel',
      caption: caption,
      mediaFiles: [videoFile],
      thumbnailFile: thumbFile,
      category: category,
      duration: duration,
      onComplete: () {
        callback?.call();
      },
    );

    nav.pop(true);
    messenger.showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.movie_creation_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text("Posting reel in background..."),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        backgroundColor: const Color(0xFF0284C7),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _canvasColor => _isDark ? const Color(0xFF0B0F19) : ZevColors.white;
  Color get _cardColor => _isDark ? const Color(0xFF131927) : ZevColors.white;
  Color get _innerColor => _isDark ? const Color(0xFF1A2234) : ZevColors.softSurface;
  Color get _borderColor => _isDark ? const Color(0xFF1E293B) : ZevColors.border;
  Color get _textColor => _isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy;
  Color get _textSecColor => _isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary;
  Color get _textMutedColor => _isDark ? const Color(0xFF64748B) : ZevColors.textMuted;

  void _showDiscardDialog() {
    if (_selectedVideo == null && _captionCtrl.text.isEmpty) {
      Navigator.pop(context);
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Discard Reel?",
          style: TextStyle(
            color: _textColor,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          "If you leave now, your selected video and edits will be lost.",
          style: TextStyle(color: _textSecColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Keep Editing",
              style: TextStyle(color: _textMutedColor),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                ZevWebRouter.navigateToTab(context, 3);
              }
            },
            child: const Text(
              "Discard",
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _canPublish => _selectedVideo != null;

  @override
  Widget build(BuildContext context) {
    return ZevWebShell(
      activeIndex: 3,
      isReels: true,
      child: Scaffold(
        backgroundColor: _canvasColor,
      appBar: AppBar(
        backgroundColor: _canvasColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.close_rounded,
            color: _textColor,
            size: 26,
          ),
          onPressed: _showDiscardDialog,
        ),
        centerTitle: true,
        // Segmented Toggle: [ Editor | Preview ] (Responsive Scaledown)
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _innerColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _borderColor, width: 1.0),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSegmentTab(
                  index: 0,
                  label: "Editor",
                  icon: Icons.tune_rounded,
                ),
                _buildSegmentTab(
                  index: 1,
                  label: "Preview",
                  icon: Icons.remove_red_eye_rounded,
                ),
              ],
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: _isPublishing
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ZevColors.primaryBlue,
                      ),
                    ),
                  )
                : ElevatedButton(
                    onPressed: _canPublish ? _publishReel : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _canPublish
                          ? ZevColors.primaryBlue
                          : _innerColor,
                      foregroundColor: _canPublish
                          ? ZevColors.deepNavy
                          : _textMutedColor,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      "Share",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _activeMode == 0
              ? _buildEditorView()
              : _buildLiveReelPreviewView(),
        ),
      ),
    ),
  );
  }

  Widget _buildSegmentTab({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _activeMode == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _activeMode = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? _cardColor : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: _isDark ? 0.3 : 0.06,
                    ),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? _textColor : _textMutedColor,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? _textColor : _textMutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 1. Editor View
  Widget _buildEditorView() {
    final isRtl = TextDirectionHelper.isRtl(_captionCtrl.text);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author Header
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: _innerColor,
                backgroundImage: _authorAvatar.isNotEmpty
                    ? NetworkImage(_authorAvatar)
                    : null,
                child: _authorAvatar.isEmpty
                    ? Icon(Icons.person, color: _textMutedColor)
                    : null,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _authorUsername,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _textColor,
                        ),
                      ),
                      if (_isVerified) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          size: 15,
                          color: ZevColors.primaryBlue,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _innerColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _borderColor, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.public_rounded,
                          size: 12,
                          color: ZevColors.primaryBlue,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "Public Reel",
                          style: TextStyle(
                            fontSize: 11,
                            color: _textMutedColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Video Selection Box
          Text(
            "REEL VIDEO ATTACHMENT",
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _textMutedColor,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),

          if (widget.duetVideoUrl != null && widget.duetAuthorUsername != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0284C7), Color(0xFF2563EB)],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.people_alt_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Duet with @${widget.duetAuthorUsername} • Record or select your reaction video",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_selectedVideo != null)
            Container(
              width: double.infinity,
              height: 260,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_isVideoInitialized && _videoPreviewCtrl != null)
                      SizedBox.expand(
                        child: _duetPreviewCtrl != null && _isDuetInitialized
                            ? Row(
                                children: [
                                  // Left side: original video
                                  Expanded(
                                    child: Stack(
                                      children: [
                                        SizedBox.expand(
                                          child: FittedBox(
                                            fit: BoxFit.cover,
                                            child: SizedBox(
                                              width: _duetPreviewCtrl!.value.size.width > 0
                                                  ? _duetPreviewCtrl!.value.size.width
                                                  : 1,
                                              height: _duetPreviewCtrl!.value.size.height > 0
                                                  ? _duetPreviewCtrl!.value.size.height
                                                  : 1,
                                              child: VideoPlayer(_duetPreviewCtrl!),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 8,
                                          left: 8,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black54,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              "@${widget.duetAuthorUsername ?? 'original'}",
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(width: 2, color: Colors.white38),
                                  // Right side: user reaction video
                                  Expanded(
                                    child: SizedBox.expand(
                                      child: FittedBox(
                                        fit: BoxFit.cover,
                                        child: SizedBox(
                                          width: _videoPreviewCtrl!.value.size.width,
                                          height: _videoPreviewCtrl!.value.size.height,
                                          child: VideoPlayer(_videoPreviewCtrl!),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _videoPreviewCtrl!.value.size.width,
                                  height: _videoPreviewCtrl!.value.size.height,
                                  child: VideoPlayer(_videoPreviewCtrl!),
                                ),
                              ),
                      )
                    else
                      const Center(
                        child: CircularProgressIndicator(
                          color: ZevColors.primaryBlue,
                          strokeWidth: 2,
                        ),
                      ),

                    // Duration Badge
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              color: ZevColors.primaryBlue,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "${_videoDuration.inMinutes.toString().padLeft(2, '0')}:${(_videoDuration.inSeconds % 60).toString().padLeft(2, '0')}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Remove video button
                    Positioned(
                      top: 10,
                      right: 10,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _coverPreviewDebounce?.cancel();
                          _videoPreviewCtrl?.dispose();
                          setState(() {
                            _selectedVideo = null;
                            _videoPreviewCtrl = null;
                            _isVideoInitialized = false;
                            _customCoverImage = null;
                            _generatedPreviewCoverPath = null;
                            _selectedCoverBytes = null;
                            _coverStripFrames = [];
                            _coverPositionMs = 500;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Colors.black87,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ),

                    // Change video button
                    Positioned(
                      bottom: 10,
                      left: 10,
                      child: GestureDetector(
                        onTap: () => _pickVideo(ImageSource.gallery),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_horiz_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              SizedBox(width: 6),
                              Text(
                                "Change video",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: _buildMediaPickerCard(
                    icon: Icons.video_library_rounded,
                    title: "Gallery Video",
                    subtitle: "Choose from device",
                    onTap: () => _pickVideo(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMediaPickerCard(
                    icon: Icons.videocam_rounded,
                    title: "Record Reel",
                    subtitle: "Camera recorder",
                    onTap: () => _pickVideo(ImageSource.camera),
                  ),
                ),
              ],
            ),

          if (_selectedVideo != null) ...[
            const SizedBox(height: 18),
            _buildCoverThumbnailPicker(),
          ],

          const SizedBox(height: 20),

          // Audio Track Input
          Text(
            "AUDIO TRACK",
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _textMutedColor,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: _innerColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.music_note_rounded,
                  color: ZevColors.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _audioCtrl,
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: "Audio track name...",
                      hintStyle: TextStyle(
                        color: _textMutedColor,
                        fontSize: 13.5,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    final picked = await AudioPickerSheet.show(context);
                    if (picked != null) {
                      setState(() {
                        _audioCtrl.text = '${picked.title} • ${picked.artist}';
                      });
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: ZevColors.brandGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.library_music_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Trending',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Category Pills
          Text(
            "SELECT REEL CATEGORY",
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _textMutedColor,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final cat = _categories[i];
                final isSelected = cat == _selectedCategory;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _selectedCategory = cat);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? ZevColors.primaryBlue
                          : _innerColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected
                            ? ZevColors.primaryBlue
                            : _borderColor,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isSelected
                              ? ZevColors.deepNavy
                              : _textSecColor,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Caption
          Text(
            "CAPTION & HASHTAGS",
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _textMutedColor,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _innerColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor),
            ),
            child: TextField(
              controller: _captionCtrl,
              maxLines: 4,
              textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
              textAlign: isRtl ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: 14.5,
                color: _textColor,
                height: 1.4,
              ),
              decoration: InputDecoration(
                hintText: "Write a captivating caption for your Reel...",
                hintStyle: TextStyle(fontSize: 14, color: _textMutedColor),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Quick Hashtags Strip
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _quickTags.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final tag = _quickTags[i];
                return GestureDetector(
                  onTap: () => _insertHashtag(tag),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _isDark
                            ? const Color(0xFF38BDF8)
                            : ZevColors.secondaryBlue,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          if (_isPublishing) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _innerColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _uploadStage.isNotEmpty ? _uploadStage : 'Uploading Reel...',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _textColor,
                        ),
                      ),
                      Text(
                        '${(_uploadProgress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _isDark
                              ? const Color(0xFF38BDF8)
                              : ZevColors.secondaryBlue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _uploadProgress > 0 ? _uploadProgress : null,
                      minHeight: 6,
                      backgroundColor: _cardColor,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        ZevColors.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _isPublishing ? null : _publishReel,
                    style: TextButton.styleFrom(
                      backgroundColor: _cardColor,
                      foregroundColor: _textColor,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Retry',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 60),
        ],
      ),
    );
  }

  Widget _buildCoverThumbnailPicker() {
    final totalMs = _videoDuration.inMilliseconds > 0
        ? _videoDuration.inMilliseconds
        : 1000;
    final sliderValue = _coverPositionMs.clamp(0, totalMs).toDouble();
    final hasCustom = _customCoverImage != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _innerColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _borderColor, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.photo_library_outlined,
                color: ZevColors.primaryBlue,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "REEL COVER & THUMBNAIL",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _textMutedColor,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _pickCustomCoverImage,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 14,
                        color: ZevColors.primaryBlue,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasCustom ? "Change Photo" : "Add from Gallery",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 9:16 Cover Preview Thumbnail
              Container(
                width: 64,
                height: 104,
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: ZevColors.primaryBlue.withValues(alpha: 0.65),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: _isDark ? 0.3 : 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10.5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_customCoverImage != null)
                        Image.file(_customCoverImage!, fit: BoxFit.cover)
                      else if (_selectedCoverBytes != null)
                        Image.memory(
                          _selectedCoverBytes!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      else
                        const Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: ZevColors.primaryBlue,
                            ),
                          ),
                        ),
                      Positioned(
                        left: 4,
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            "COVER",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasCustom
                          ? "Custom gallery cover selected"
                          : "Slide to pick a cover frame (${(_coverPositionMs / 1000).toStringAsFixed(1)}s)",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _textColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Filmstrip with frame scrub overlay
                    SizedBox(
                      height: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _cardColor,
                                  border: Border.all(color: _borderColor),
                                ),
                                child: _coverStripFrames.isEmpty
                                    ? Center(
                                        child: Text(
                                          _isLoadingCoverStrip
                                              ? "Extracting frames..."
                                              : "Frame strip",
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: _textMutedColor,
                                          ),
                                        ),
                                      )
                                    : Row(
                                        children: _coverStripFrames.map((f) {
                                          return Expanded(
                                            child: f != null
                                                ? Image.memory(
                                                    f,
                                                    height: 48,
                                                    fit: BoxFit.cover,
                                                    gaplessPlayback: true,
                                                  )
                                                : Container(
                                                    color: _innerColor,
                                                  ),
                                          );
                                        }).toList(),
                                      ),
                              ),
                            ),
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 4,
                              activeTrackColor:
                                  ZevColors.primaryBlue.withValues(alpha: 0.85),
                              inactiveTrackColor: Colors.transparent,
                              thumbColor: _isDark ? ZevColors.primaryBlue : ZevColors.white,
                              overlayColor:
                                  ZevColors.primaryBlue.withValues(alpha: 0.2),
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 9,
                              ),
                            ),
                            child: Slider(
                              value: sliderValue,
                              min: 0,
                              max: totalMs.toDouble(),
                              onChanged: _onCoverSliderChanged,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasCustom) ...[
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _customCoverImage = null);
                          if (_selectedVideo != null) {
                            unawaited(
                              _loadCoverFrameAt(_selectedVideo!, _coverPositionMs),
                            );
                          }
                        },
                        child: Text(
                          "Use video frame instead",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _isDark
                                ? const Color(0xFF38BDF8)
                                : ZevColors.secondaryBlue,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMediaPickerCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
        decoration: BoxDecoration(
          color: _innerColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _borderColor, width: 1.2),
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: ZevColors.primaryBlue.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: ZevColors.primaryBlue, size: 24),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _textColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11.5,
                color: _textMutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 2. THE SHOWSTOPPER: Live Full-Screen Reel Preview
  Widget _buildLiveReelPreviewView() {
    if (_selectedVideo == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.video_camera_back_outlined,
              color: _textMutedColor,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              "Select a video first to preview your Reel.",
              style: TextStyle(color: _textSecColor, fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _pickVideo(ImageSource.gallery),
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.primaryBlue,
                foregroundColor: ZevColors.deepNavy,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text("Select Video"),
            ),
          ],
        ),
      );
    }

    final previewReel = ReelItem(
      id: 'preview_reel',
      userId: supabase.auth.currentUser?.id ?? 'preview_user',
      authorUsername: _authorUsername,
      authorFullName: _authorFullName,
      authorAvatar: _authorAvatar,
      isVerified: _isVerified,
      videoUrl: _selectedVideo!.path,
      thumbnailUrl: _customCoverImage?.path ?? _generatedPreviewCoverPath,
      title: _titleCtrl.text.trim().isNotEmpty
          ? _titleCtrl.text.trim()
          : "Preview Reel",
      description: _captionCtrl.text.trim().isNotEmpty
          ? _captionCtrl.text.trim()
          : "Your reel description and hashtags will appear here.",
      category: _selectedCategory,
      durationSeconds: _videoDuration.inSeconds > 0
          ? _videoDuration.inSeconds
          : 30,
      viewsCount: 0,
      likesCount: 0,
      isLikedByMe: false,
      commentsCount: 0,
      isBookmarkedByMe: false,
      isAuthorFollowed: true, // Don't show follow on own reel
      createdAt: DateTime.now(),
    );

    return Stack(
      children: [
        // Real ReelPlayerItem
        Positioned.fill(
          child: ReelPlayerItem(
            reel: previewReel,
            isActive: true,
            isGlobalMuted: false,
            onToggleMute: () {},
          ),
        ),

        // Floating Top Live Banner
        Positioned(
          top: 10,
          left: 14,
          right: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _cardColor.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: ZevColors.primaryBlue,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Live Reel Preview: Exactly how viewers will watch and interact.",
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Instant Bottom Publish Action Button
        Positioned(
          bottom: 20,
          left: 16,
          right: 76, // Leaves room for the right column actions
          child: SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: _isPublishing ? null : _publishReel,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text(
                "Looks Amazing! Publish Reel",
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: ZevColors.primaryBlue,
                foregroundColor: ZevColors.deepNavy,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(23),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
