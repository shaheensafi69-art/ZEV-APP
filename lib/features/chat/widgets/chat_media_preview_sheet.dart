import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/zev_theme.dart';

/// Send configuration chosen by the user in the media preview editor.
class ChatMediaSendOptions {
  final String caption;
  final bool isViewOnce;

  const ChatMediaSendOptions({
    required this.caption,
    required this.isViewOnce,
  });
}

/// WhatsApp/Telegram-style full-screen preview editor for photos and videos
/// before sending them into the chat. Allows adding a caption and toggling View-Once.
class ChatMediaPreviewSheet extends StatefulWidget {
  final File? file;
  final XFile? xFile;
  final Uint8List? fileBytes;
  final bool isVideo;
  final String recipientName;

  const ChatMediaPreviewSheet({
    super.key,
    this.file,
    this.xFile,
    this.fileBytes,
    this.isVideo = false,
    required this.recipientName,
  });

  static Future<ChatMediaSendOptions?> show(
    BuildContext context, {
    File? file,
    XFile? xFile,
    Uint8List? fileBytes,
    bool isVideo = false,
    required String recipientName,
  }) {
    return Navigator.of(context).push<ChatMediaSendOptions>(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: false,
        pageBuilder: (ctx, anim, secAnim) => ChatMediaPreviewSheet(
          file: file,
          xFile: xFile,
          fileBytes: fileBytes,
          isVideo: isVideo,
          recipientName: recipientName,
        ),
        transitionsBuilder: (ctx, anim, secAnim, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  State<ChatMediaPreviewSheet> createState() => _ChatMediaPreviewSheetState();
}

class _ChatMediaPreviewSheetState extends State<ChatMediaPreviewSheet> {
  final TextEditingController _captionCtrl = TextEditingController();
  bool _isViewOnce = false;

  @override
  void dispose() {
    _captionCtrl.dispose();
    super.dispose();
  }

  void _onConfirmSend() {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(
      ChatMediaSendOptions(
        caption: _captionCtrl.text.trim(),
        isViewOnce: _isViewOnce,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Media Preview
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 3.5,
              child: widget.isVideo
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          color: const Color(0xFF111827),
                          child: const Center(
                            child: Icon(
                              Icons.movie_creation_outlined,
                              color: Colors.white54,
                              size: 72,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 48,
                          ),
                        ),
                      ],
                    )
                  : (kIsWeb && widget.fileBytes != null
                      ? Image.memory(
                          widget.fileBytes!,
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                        )
                      : (kIsWeb && widget.xFile != null
                          ? Image.network(
                              widget.xFile!.path,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                            )
                          : (widget.file != null
                              ? Image.file(
                                  widget.file!,
                                  fit: BoxFit.contain,
                                  width: double.infinity,
                                  height: double.infinity,
                                )
                              : const SizedBox.shrink()))),
            ),
          ),

          // 2. Top App Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.75),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                      tooltip: 'Cancel',
                      onPressed: () => Navigator.of(context).pop(null),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.recipientName.isNotEmpty ? widget.recipientName : 'Send Media',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            widget.isVideo ? 'Video Preview' : 'Photo Preview',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 3. Bottom Caption & Send Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B).withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              // View Once Button (1x)
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _isViewOnce = !_isViewOnce);
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _isViewOnce
                                        ? ZevColors.primaryBlue
                                        : Colors.white.withValues(alpha: 0.12),
                                    border: Border.all(
                                      color: _isViewOnce
                                          ? Colors.white
                                          : Colors.white.withValues(alpha: 0.3),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Text(
                                    '1',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),

                              // Caption Input
                              Expanded(
                                child: TextField(
                                  controller: _captionCtrl,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: 'Add a caption...',
                                    hintStyle: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 14.5,
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                                  ),
                                  maxLines: 4,
                                  minLines: 1,
                                  textCapitalization: TextCapitalization.sentences,
                                ),
                              ),

                              const SizedBox(width: 8),

                              // Send Button
                              GestureDetector(
                                onTap: _onConfirmSend,
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: const BoxDecoration(
                                    gradient: ZevColors.brandGradient,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.arrow_upward_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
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
            ),
          ),
        ],
      ),
    );
  }
}
