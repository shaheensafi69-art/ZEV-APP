import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// WhatsApp / Telegram-grade Circular Video Note Recorder.
/// Records a 1:1 circular selfie video note with an animated countdown ring,
/// hands-free lock, dynamic camera flip, and direct chat dispatch.
class CircularVideoNoteRecorder extends StatefulWidget {
  final Function(String videoPath) onVideoRecorded;

  const CircularVideoNoteRecorder({
    super.key,
    required this.onVideoRecorded,
  });

  /// Presents the circular recorder modal cleanly above the active chat screen.
  static Future<void> show(
    BuildContext context, {
    required Function(String videoPath) onVideoRecorded,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, anim1, anim2) {
        return FadeTransition(
          opacity: anim1,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(
              CurvedAnimation(parent: anim1, curve: Curves.easeOutBack),
            ),
            child: CircularVideoNoteRecorder(
              onVideoRecorded: onVideoRecorded,
            ),
          ),
        );
      },
    );
  }

  @override
  State<CircularVideoNoteRecorder> createState() =>
      _CircularVideoNoteRecorderState();
}

class _CircularVideoNoteRecorderState extends State<CircularVideoNoteRecorder>
    with SingleTickerProviderStateMixin {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _isRecording = false;
  bool _hasError = false;
  String _errorMessage = '';

  int _recordedSeconds = 0;
  Timer? _timer;
  static const int _maxDurationSeconds = 60;

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _initCamera();
  }

  @override
  void dispose() {
    _timer?.cancel();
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
      final statuses = await [Permission.camera, Permission.microphone].request();
      if (!statuses[Permission.camera]!.isGranted ||
          !statuses[Permission.microphone]!.isGranted) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _hasError = true;
            _errorMessage = 'Camera and Microphone permissions are required.';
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
            _errorMessage = 'No camera hardware found on this device.';
          });
        }
        return;
      }

      // Default to front camera for selfie video note
      int initialIndex = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      if (initialIndex < 0) initialIndex = 0;
      _selectedCameraIndex = initialIndex;

      await _setupCameraController(_cameras[_selectedCameraIndex]);
    } catch (e) {
      debugPrint('[CircularVideoNoteRecorder] Init error: $e');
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
      ResolutionPreset.medium,
      enableAudio: true,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }

      setState(() {
        _controller = ctrl;
        _isInitializing = false;
      });

      // Automatically begin recording on ready!
      _startRecording();
    } catch (e) {
      debugPrint('[CircularVideoNoteRecorder] Setup error: $e');
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _hasError = true;
          _errorMessage = 'Camera setup error: $e';
        });
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isInitializing) return;
    HapticFeedback.lightImpact();
    final nextIndex = (_selectedCameraIndex + 1) % _cameras.length;
    _selectedCameraIndex = nextIndex;
    await _setupCameraController(_cameras[nextIndex]);
  }

  Future<void> _startRecording() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isRecordingVideo) return;

    try {
      await c.startVideoRecording();
      HapticFeedback.heavyImpact();
      if (!mounted) return;

      setState(() {
        _isRecording = true;
        _recordedSeconds = 0;
      });

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() {
          _recordedSeconds += 1;
        });

        if (_recordedSeconds >= _maxDurationSeconds) {
          _stopAndSend();
        }
      });
    } catch (e) {
      debugPrint('[CircularVideoNoteRecorder] Start record error: $e');
    }
  }

  Future<void> _stopAndSend() async {
    _timer?.cancel();
    final c = _controller;
    if (c == null || !c.value.isRecordingVideo) {
      Navigator.of(context).pop();
      return;
    }

    HapticFeedback.mediumImpact();
    try {
      final XFile file = await c.stopVideoRecording();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onVideoRecorded(file.path);
    } catch (e) {
      debugPrint('[CircularVideoNoteRecorder] Stop error: $e');
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _cancelAndDiscard() async {
    _timer?.cancel();
    HapticFeedback.selectionClick();
    final c = _controller;
    if (c != null && c.value.isRecordingVideo) {
      try {
        final XFile file = await c.stopVideoRecording();
        if (!kIsWeb) {
          final f = File(file.path);
          if (await f.exists()) {
            await f.delete();
          }
        }
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop();
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    const double circleDiameter = 250.0;
    final progress = (_recordedSeconds / _maxDurationSeconds).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Backdrop dismiss tap if not locked recording
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _isRecording ? null : _cancelAndDiscard,
                child: const SizedBox.expand(),
              ),
            ),

            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Duration & Live Recording Header Pill
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _isRecording ? 1.0 : 0.0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 7,
                      ),
                      margin: const EdgeInsets.only(bottom: 24),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FadeTransition(
                            opacity: _pulseController,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_formatDuration(_recordedSeconds)} / 01:00',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 2. Centerpiece: Circular Viewfinder with Progress Ring
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      // Circular Progress Track Ring
                      SizedBox(
                        width: circleDiameter + 18,
                        height: circleDiameter + 18,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 4.5,
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF00E5FF),
                          ),
                        ),
                      ),

                      // Circular Camera Preview
                      Container(
                        width: circleDiameter,
                        height: circleDiameter,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0D1526),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.28),
                              blurRadius: 36,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: _isInitializing
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : _hasError
                                  ? Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Center(
                                        child: Text(
                                          _errorMessage,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    )
                                  : _controller != null &&
                                          _controller!.value.isInitialized
                                      ? FittedBox(
                                          fit: BoxFit.cover,
                                          child: SizedBox(
                                            width: _controller!
                                                .value.previewSize!.height,
                                            height: _controller!
                                                .value.previewSize!.width,
                                            child: CameraPreview(_controller!),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 36),

                  // 3. Hands-Free Controls Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Trash / Discard Button
                      _buildActionButton(
                        icon: Icons.delete_outline_rounded,
                        label: 'Cancel',
                        color: const Color(0xFFEF4444),
                        onTap: _cancelAndDiscard,
                      ),

                      const SizedBox(width: 32),

                      // Send Button
                      GestureDetector(
                        onTap: _stopAndSend,
                        child: Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF00C6FF),
                                Color(0xFF0072FF),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0072FF).withValues(alpha: 0.45),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),

                      const SizedBox(width: 32),

                      // Flip Camera Button
                      _buildActionButton(
                        icon: Icons.flip_camera_ios_rounded,
                        label: 'Flip',
                        color: Colors.white70,
                        onTap: _switchCamera,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.15),
              ),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
