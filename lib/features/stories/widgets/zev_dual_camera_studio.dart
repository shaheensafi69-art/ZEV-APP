import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// BeReal-Style Dual Camera Creation Studio for ZEV Stories & Reels.
/// Captures primary view and secondary selfie, merging them into an iconic
/// Picture-in-Picture (PIP) dual-perspective composition.
class ZevDualCameraStudio extends StatefulWidget {
  const ZevDualCameraStudio({super.key});

  static Future<File?> open(BuildContext context) {
    return Navigator.of(context).push<File?>(
      MaterialPageRoute(
        builder: (_) => const ZevDualCameraStudio(),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<ZevDualCameraStudio> createState() => _ZevDualCameraStudioState();
}

class _ZevDualCameraStudioState extends State<ZevDualCameraStudio>
    with SingleTickerProviderStateMixin {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _activeCameraIndex = 0;
  bool _isInitializing = true;
  bool _isCapturing = false;
  String _captureStep = '';
  FlashMode _flashMode = FlashMode.off;

  // Draggable PIP Position
  Alignment _pipAlignment = Alignment.topRight;

  // Primary is back camera by default
  bool _primaryIsBack = true;

  @override
  void initState() {
    super.initState();
    _initCameras();
  }

  Future<void> _initCameras() async {
    if (!kIsWeb) {
      final statuses = await [Permission.camera].request();
      if (!statuses[Permission.camera]!.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Camera permission is required for Dual Camera.'),
            ),
          );
          Navigator.pop(context);
        }
        return;
      }
    }

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) Navigator.pop(context);
        return;
      }

      // Start with back camera if available
      int initialIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      if (initialIdx < 0) initialIdx = 0;
      _activeCameraIndex = initialIdx;
      _primaryIsBack = _cameras[initialIdx].lensDirection == CameraLensDirection.back;

      await _startController(_cameras[_activeCameraIndex]);
    } catch (e) {
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _startController(CameraDescription description) async {
    final old = _controller;
    _controller = null;
    await old?.dispose();

    final c = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await c.initialize();
      await c.setFlashMode(_flashMode);
      if (mounted) {
        setState(() {
          _controller = c;
          _isInitializing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isInitializing = false);
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    HapticFeedback.lightImpact();
    setState(() => _isInitializing = true);

    final nextIndex = (_activeCameraIndex + 1) % _cameras.length;
    _activeCameraIndex = nextIndex;
    _primaryIsBack = _cameras[nextIndex].lensDirection == CameraLensDirection.back;

    await _startController(_cameras[nextIndex]);
  }

  Future<void> _toggleFlash() async {
    final c = _controller;
    if (c == null) return;
    HapticFeedback.selectionClick();

    final nextMode = _flashMode == FlashMode.off ? FlashMode.torch : FlashMode.off;
    try {
      await c.setFlashMode(nextMode);
      setState(() => _flashMode = nextMode);
    } catch (_) {}
  }

  void _cyclePipCorner() {
    HapticFeedback.lightImpact();
    setState(() {
      if (_pipAlignment == Alignment.topRight) {
        _pipAlignment = Alignment.topLeft;
      } else if (_pipAlignment == Alignment.topLeft) {
        _pipAlignment = Alignment.bottomLeft;
      } else if (_pipAlignment == Alignment.bottomLeft) {
        _pipAlignment = Alignment.bottomRight;
      } else {
        _pipAlignment = Alignment.topRight;
      }
    });
  }

  Future<void> _captureDual() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _isCapturing) return;

    HapticFeedback.heavyImpact();
    setState(() {
      _isCapturing = true;
      _captureStep = 'Capturing primary view...';
    });

    try {
      // 1. Capture primary frame
      final file1 = await c.takePicture();

      // 2. Switch to secondary camera
      if (_cameras.length > 1) {
        setState(() => _captureStep = 'Capturing selfie view...');
        final secondaryIndex = (_activeCameraIndex + 1) % _cameras.length;
        await _startController(_cameras[secondaryIndex]);
        await Future.delayed(const Duration(milliseconds: 350));

        final file2 = await _controller!.takePicture();

        // 3. Composite both images
        setState(() => _captureStep = 'Blending Dual Camera...');
        final composited = await _compositeDualPhotos(
          mainPath: file1.path,
          pipPath: file2.path,
          pipAlign: _pipAlignment,
        );

        if (mounted) {
          Navigator.pop(context, composited);
        }
      } else {
        // Single camera fallback
        if (mounted) {
          Navigator.pop(context, File(file1.path));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCapturing = false;
          _captureStep = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dual capture failed: $e')),
        );
      }
    }
  }

  Future<File> _compositeDualPhotos({
    required String mainPath,
    required String pipPath,
    required Alignment pipAlign,
  }) async {
    final mainBytes = await File(mainPath).readAsBytes();
    final pipBytes = await File(pipPath).readAsBytes();

    final mainCodec = await ui.instantiateImageCodec(mainBytes);
    final mainFrame = await mainCodec.getNextFrame();
    final mainImg = mainFrame.image;

    final pipCodec = await ui.instantiateImageCodec(pipBytes);
    final pipFrame = await pipCodec.getNextFrame();
    final pipImg = pipFrame.image;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final width = mainImg.width.toDouble();
    final height = mainImg.height.toDouble();

    // 1. Draw Main Background Photo
    final mainPaint = Paint()..isAntiAlias = true;
    canvas.drawImageRect(
      mainImg,
      Rect.fromLTWH(0, 0, width, height),
      Rect.fromLTWH(0, 0, width, height),
      mainPaint,
    );

    // 2. Draw PIP Window
    final pipWidth = width * 0.32;
    final pipHeight = pipWidth * (4.0 / 3.0);
    final marginX = width * 0.05;
    final marginY = height * 0.06;

    double left = marginX;
    double top = marginY;

    if (pipAlign == Alignment.topRight) {
      left = width - pipWidth - marginX;
      top = marginY;
    } else if (pipAlign == Alignment.topLeft) {
      left = marginX;
      top = marginY;
    } else if (pipAlign == Alignment.bottomLeft) {
      left = marginX;
      top = height - pipHeight - (height * 0.12);
    } else {
      left = width - pipWidth - marginX;
      top = height - pipHeight - (height * 0.12);
    }

    final pipRect = Rect.fromLTWH(left, top, pipWidth, pipHeight);
    final rrect = RRect.fromRectAndRadius(pipRect, const Radius.circular(28));

    // Shadow
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
    canvas.drawRRect(rrect.shift(const Offset(0, 8)), shadowPaint);

    // Clip rounded rectangle for PIP
    canvas.save();
    canvas.clipRRect(rrect);

    canvas.drawImageRect(
      pipImg,
      Rect.fromLTWH(0, 0, pipImg.width.toDouble(), pipImg.height.toDouble()),
      pipRect,
      Paint()..isAntiAlias = true,
    );
    canvas.restore();

    // Outer Border
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, borderPaint);

    final picture = recorder.endRecording();
    final finalImg = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await finalImg.toByteData(format: ui.ImageByteFormat.png);

    final tempDir = await getTemporaryDirectory();
    final outPath =
        '${tempDir.path}/zev_dual_${DateTime.now().millisecondsSinceEpoch}.png';
    final outFile = File(outPath);
    await outFile.writeAsBytes(byteData!.buffer.asUint8List());

    return outFile;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Camera Preview
          if (!_isInitializing && _controller != null && _controller!.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: 1 / _controller!.value.aspectRatio,
                child: CameraPreview(_controller!),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Color(0xFF00D4FF)),
            ),

          // 2. Picture-in-Picture (PIP) Simulated Viewfinder
          Align(
            alignment: _pipAlignment,
            child: GestureDetector(
              onTap: _cyclePipCorner,
              child: Container(
                margin: const EdgeInsets.only(top: 60, left: 20, right: 20, bottom: 120),
                width: 110,
                height: 145,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white, width: 2.5),
                  color: Colors.black.withValues(alpha: 0.4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17.5),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        color: Colors.black87,
                        child: Center(
                          child: Icon(
                            _primaryIsBack
                                ? Icons.face_rounded
                                : Icons.landscape_rounded,
                            color: Colors.white70,
                            size: 32,
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _primaryIsBack ? 'Selfie 2nd' : 'Front 2nd',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Top Controls Bar
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Close button
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                      onPressed: () => Navigator.pop(context),
                    ),

                    // Title Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF00D4FF).withValues(alpha: 0.6),
                          width: 1.2,
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.flip_camera_ios_rounded, color: Color(0xFF00D4FF), size: 16),
                          SizedBox(width: 6),
                          Text(
                            'DUAL CAMERA',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Flash Toggle
                    IconButton(
                      icon: Icon(
                        _flashMode == FlashMode.off
                            ? Icons.flash_off_rounded
                            : Icons.flash_on_rounded,
                        color: _flashMode == FlashMode.off ? Colors.white : const Color(0xFFFBBF24),
                        size: 26,
                      ),
                      onPressed: _toggleFlash,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Capture In-Progress Shimmer Overlay
          if (_isCapturing)
            Container(
              color: Colors.black.withValues(alpha: 0.72),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF00D4FF)),
                    const SizedBox(height: 18),
                    Text(
                      _captureStep,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 5. Bottom Controls Bar
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24, left: 32, right: 32),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // PIP Position Swap Button
                    IconButton(
                      icon: const Icon(Icons.touch_app_outlined, color: Colors.white, size: 28),
                      tooltip: 'Change PIP position',
                      onPressed: _cyclePipCorner,
                    ),

                    // Shutter Button
                    GestureDetector(
                      onTap: _captureDual,
                      child: Container(
                        width: 82,
                        height: 82,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF00D4FF),
                            width: 3.5,
                          ),
                        ),
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_rounded,
                            color: Colors.black,
                            size: 34,
                          ),
                        ),
                      ),
                    ),

                    // Camera Switch (Primary <-> Secondary)
                    IconButton(
                      icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 28),
                      tooltip: 'Swap primary camera',
                      onPressed: _toggleCamera,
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
}
