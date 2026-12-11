import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../widgets/chat_media_preview_sheet.dart';

/// WhatsApp-grade Camera Viewfinder Screen.
/// Matches the authentic WhatsApp camera experience:
/// - Fullscreen camera preview with top close and flash controls
/// - Horizontal thumbnail strip of recent gallery/device photos above shutter
/// - Smart shutter (tap for photo, hold for video)
/// - Lens switcher (front/back camera)
/// - Bottom mode carousel: Video | Photo | Video note
class ZevCameraScreen extends StatefulWidget {
  final String recipientName;
  final Function(XFile file, bool isVideo, String caption, bool isViewOnce)
      onMediaCaptured;
  final VoidCallback onSelectVideoNote;

  const ZevCameraScreen({
    super.key,
    required this.recipientName,
    required this.onMediaCaptured,
    required this.onSelectVideoNote,
  });

  static Future<void> open(
    BuildContext context, {
    required String recipientName,
    required Function(XFile file, bool isVideo, String caption, bool isViewOnce)
        onMediaCaptured,
    required VoidCallback onSelectVideoNote,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (ctx, anim, secAnim) => ZevCameraScreen(
          recipientName: recipientName,
          onMediaCaptured: onMediaCaptured,
          onSelectVideoNote: onSelectVideoNote,
        ),
        transitionsBuilder: (ctx, anim, secAnim, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  State<ZevCameraScreen> createState() => _ZevCameraScreenState();
}

class _ZevCameraScreenState extends State<ZevCameraScreen>
    with SingleTickerProviderStateMixin {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _hasError = false;
  String _errorMessage = '';

  FlashMode _flashMode = FlashMode.off;
  String _selectedMode = 'Photo'; // 'Video', 'Photo', 'Video note'

  bool _isRecordingVideo = false;
  int _videoRecordingSeconds = 0;
  Timer? _videoTimer;

  final ImagePicker _picker = ImagePicker();
  List<String> _recentThumbnails = [];

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _initCamera();
    _loadRecentThumbnails();
  }

  @override
  void dispose() {
    _videoTimer?.cancel();
    _pulseController.dispose();
    _disposeController();
    super.dispose();
  }

  Future<void> _disposeController() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      try {
        if (c.value.isRecordingVideo) {
          await c.stopVideoRecording();
        }
      } catch (_) {}
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _isInitializing = true;
      _hasError = false;
    });

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final statuses =
          await [Permission.camera, Permission.microphone].request();
      if (!statuses[Permission.camera]!.isGranted) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _hasError = true;
            _errorMessage = 'Camera permission is required to capture media.';
          });
        }
        return;
      }
    }

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _hasError = true;
            _errorMessage = 'No camera found on this device.';
          });
        }
        return;
      }

      // Default to rear camera if available
      int initialIndex = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      if (initialIndex < 0) initialIndex = 0;
      _selectedCameraIndex = initialIndex;

      await _setupCameraController(_cameras[_selectedCameraIndex]);
    } catch (e) {
      debugPrint('[ZevCameraScreen] Init error: $e');
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _hasError = true;
          _errorMessage = 'Failed to start camera: $e';
        });
      }
    }
  }

  Future<void> _setupCameraController(CameraDescription description) async {
    await _disposeController();

    final ctrl = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: true,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }

      await ctrl.setFlashMode(_flashMode);

      setState(() {
        _controller = ctrl;
        _isInitializing = false;
      });
    } catch (e) {
      debugPrint('[ZevCameraScreen] Setup error: $e');
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _hasError = true;
          _errorMessage = 'Camera setup error: $e';
        });
      }
    }
  }

  Future<void> _loadRecentThumbnails() async {
    if (kIsWeb) return;
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      final files = tempDir
          .listSync()
          .whereType<File>()
          .where((f) {
            final p = f.path.toLowerCase();
            return p.endsWith('.jpg') ||
                p.endsWith('.jpeg') ||
                p.endsWith('.png');
          })
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

      final paths = files.take(8).map((f) => f.path).toList();
      if (mounted) {
        setState(() {
          _recentThumbnails = paths;
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFlash() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    HapticFeedback.lightImpact();

    FlashMode nextMode;
    switch (_flashMode) {
      case FlashMode.off:
        nextMode = FlashMode.auto;
        break;
      case FlashMode.auto:
        nextMode = FlashMode.always;
        break;
      case FlashMode.always:
      case FlashMode.torch:
        nextMode = FlashMode.off;
        break;
    }

    try {
      await c.setFlashMode(nextMode);
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isInitializing) return;
    HapticFeedback.lightImpact();
    final nextIndex = (_selectedCameraIndex + 1) % _cameras.length;
    _selectedCameraIndex = nextIndex;
    await _setupCameraController(_cameras[nextIndex]);
  }

  Future<void> _takePhoto() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) return;
    HapticFeedback.heavyImpact();

    try {
      final XFile photo = await c.takePicture();
      if (!mounted) return;
      await _previewAndSend(photo, isVideo: false);
    } catch (e) {
      debugPrint('[ZevCameraScreen] Take photo error: $e');
    }
  }

  Future<void> _startVideoRecording() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isRecordingVideo) return;
    HapticFeedback.heavyImpact();

    try {
      await c.startVideoRecording();
      if (!mounted) return;
      setState(() {
        _isRecordingVideo = true;
        _videoRecordingSeconds = 0;
      });

      _videoTimer?.cancel();
      _videoTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _videoRecordingSeconds += 1);
        if (_videoRecordingSeconds >= 120) {
          _stopVideoRecording();
        }
      });
    } catch (e) {
      debugPrint('[ZevCameraScreen] Start video error: $e');
    }
  }

  Future<void> _stopVideoRecording() async {
    _videoTimer?.cancel();
    final c = _controller;
    if (c == null || !c.value.isRecordingVideo) return;
    HapticFeedback.mediumImpact();

    try {
      final XFile video = await c.stopVideoRecording();
      if (!mounted) return;
      setState(() => _isRecordingVideo = false);
      await _previewAndSend(video, isVideo: true);
    } catch (e) {
      debugPrint('[ZevCameraScreen] Stop video error: $e');
      if (mounted) setState(() => _isRecordingVideo = false);
    }
  }

  Future<void> _pickFromGallery() async {
    HapticFeedback.lightImpact();
    try {
      final XFile? picked = await _picker.pickMedia();
      if (picked == null || !mounted) return;
      final pathLower = picked.path.toLowerCase();
      final isVideo = pathLower.endsWith('.mp4') ||
          pathLower.endsWith('.mov') ||
          pathLower.endsWith('.m4v') ||
          (picked.mimeType != null && picked.mimeType!.startsWith('video/'));

      await _previewAndSend(picked, isVideo: isVideo);
    } catch (e) {
      debugPrint('[ZevCameraScreen] Gallery pick error: $e');
    }
  }

  Future<void> _previewAndSend(XFile file, {required bool isVideo}) async {
    Uint8List? bytes;
    File? nativeFile;
    if (kIsWeb) {
      bytes = await file.readAsBytes();
    } else {
      nativeFile = File(file.path);
    }

    if (!mounted) return;

    final options = await ChatMediaPreviewSheet.show(
      context,
      file: nativeFile,
      xFile: file,
      fileBytes: bytes,
      isVideo: isVideo,
      recipientName: widget.recipientName,
    );

    if (options != null && mounted) {
      Navigator.of(context).pop();
      widget.onMediaCaptured(
        file,
        isVideo,
        options.caption,
        options.isViewOnce,
      );
    }
  }

  String _formatTimer(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  IconData _getFlashIcon() {
    switch (_flashMode) {
      case FlashMode.off:
        return Icons.flash_off_rounded;
      case FlashMode.auto:
        return Icons.flash_auto_rounded;
      case FlashMode.always:
      case FlashMode.torch:
        return Icons.flash_on_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Camera Viewfinder or Loading
          if (_controller != null && _controller!.value.isInitialized)
            Center(
              child: CameraPreview(_controller!),
            )
          else if (_hasError)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.white54,
                      size: 56,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00A884),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onPressed: _pickFromGallery,
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Open Gallery'),
                    ),
                  ],
                ),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF00A884),
              ),
            ),

          // 2. Top Bar (Close, Flash, Video Timer)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Close (X)
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),

                    // Recording indicator (if recording video)
                    if (_isRecordingVideo)
                      FadeTransition(
                        opacity: _pulseController,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _formatTimer(_videoRecordingSeconds),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),

                    // Flash Toggle
                    GestureDetector(
                      onTap: _toggleFlash,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _flashMode != FlashMode.off
                              ? const Color(0xFF00A884).withValues(alpha: 0.4)
                              : Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _getFlashIcon(),
                          color: _flashMode != FlashMode.off
                              ? const Color(0xFF00A884)
                              : Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 3. Bottom Controls Area (Recent Strip + Shutter Row + Modes)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.only(top: 8, bottom: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.88),
                    Colors.black.withValues(alpha: 0.45),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top Drag Handle
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Horizontal Gallery Thumbnails Strip
                    _buildGalleryThumbnailsStrip(),

                    const SizedBox(height: 16),

                    // Shutter Row (Gallery, Capture Shutter, Flip Camera)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Left: Gallery Button
                          GestureDetector(
                            onTap: _pickFromGallery,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 1.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.photo_library_outlined,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ),

                          // Center: Capture Shutter
                          GestureDetector(
                            onTap: () {
                              if (_selectedMode == 'Video') {
                                if (_isRecordingVideo) {
                                  _stopVideoRecording();
                                } else {
                                  _startVideoRecording();
                                }
                              } else {
                                _takePhoto();
                              }
                            },
                            onLongPressStart: (_) {
                              if (_selectedMode == 'Photo') {
                                _startVideoRecording();
                              }
                            },
                            onLongPressEnd: (_) {
                              if (_selectedMode == 'Photo' &&
                                  _isRecordingVideo) {
                                _stopVideoRecording();
                              }
                            },
                            child: Container(
                              width: 78,
                              height: 78,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 4,
                                ),
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                decoration: BoxDecoration(
                                  color: _isRecordingVideo
                                      ? const Color(0xFFEF4444)
                                      : Colors.white,
                                  shape: _isRecordingVideo
                                      ? BoxShape.rectangle
                                      : BoxShape.circle,
                                  borderRadius: _isRecordingVideo
                                      ? BorderRadius.circular(12)
                                      : null,
                                ),
                              ),
                            ),
                          ),

                          // Right: Flip Camera
                          GestureDetector(
                            onTap: _switchCamera,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 1.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.sync_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Mode Switcher: Video | Photo | Video note
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildModeItem('Video'),
                        const SizedBox(width: 16),
                        _buildModeItem('Photo'),
                        const SizedBox(width: 16),
                        _buildModeItem('Video note'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGalleryThumbnailsStrip() {
    return SizedBox(
      height: 66,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: 1 + _recentThumbnails.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (ctx, index) {
          if (index == 0) {
            // First item: Quick Open Gallery Card
            return GestureDetector(
              onTap: _pickFromGallery,
              child: Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: const Color(0xFF1F2C34),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1.2,
                  ),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.photo_library_rounded,
                      color: Color(0xFF00A884),
                      size: 24,
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Gallery',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final thumbPath = _recentThumbnails[index - 1];
          return GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              _previewAndSend(XFile(thumbPath), isVideo: false);
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 66,
                height: 66,
                color: const Color(0xFF1F2C34),
                child: Image.file(
                  File(thumbPath),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white24,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildModeItem(String mode) {
    final isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        if (mode == 'Video note') {
          Navigator.of(context).pop();
          widget.onSelectVideoNote();
          return;
        }
        setState(() => _selectedMode = mode);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF202C33)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          mode,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}
