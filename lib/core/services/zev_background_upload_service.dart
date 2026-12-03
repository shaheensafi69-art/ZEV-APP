import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloudflare_storage_service.dart';
import 'content_safety_service.dart';
import 'media_compression_service.dart';
import 'package:easy_compressor/easy_compressor.dart';

enum UploadStatus {
  idle,
  compressing,
  safetyCheck,
  uploading,
  finalizing,
  completed,
  failed,
}

class StoryUploadTask {
  final String id;
  final File file;
  final bool isVideo;
  final bool isVoice;
  final int durationSeconds;
  final String caption;
  final Map<String, dynamic>? sticker;
  final int filterIndex;
  final bool isCloseFriends;
  double progress;
  UploadStatus status;
  String? error;

  StoryUploadTask({
    required this.id,
    required this.file,
    required this.isVideo,
    this.isVoice = false,
    this.durationSeconds = 15,
    this.caption = '',
    this.sticker,
    this.filterIndex = 0,
    this.isCloseFriends = false,
    this.progress = 0.0,
    this.status = UploadStatus.idle,
    this.error,
  });
}

class FeedUploadTask {
  final String id;
  final String type; // 'post' or 'reel'
  final String title;
  final String caption;
  final List<File> mediaFiles;
  final File? thumbnailFile;
  final String category;
  final Duration? duration;
  double progress;
  UploadStatus status;
  String? error;

  FeedUploadTask({
    required this.id,
    required this.type,
    required this.title,
    required this.caption,
    required this.mediaFiles,
    this.thumbnailFile,
    this.category = 'General',
    this.duration,
    this.progress = 0.0,
    this.status = UploadStatus.idle,
    this.error,
  });
}

/// Global Background Uploading Engine for ZEV.
/// Handles non-blocking uploads for Stories, Feed Posts, and Reels.
/// Enables immediate screen dismiss so users never wait on upload screens.
class ZevBackgroundUploadService {
  ZevBackgroundUploadService._();
  static final ZevBackgroundUploadService instance =
      ZevBackgroundUploadService._();

  final ValueNotifier<StoryUploadTask?> storyUploadNotifier =
      ValueNotifier<StoryUploadTask?>(null);
  final ValueNotifier<FeedUploadTask?> feedUploadNotifier =
      ValueNotifier<FeedUploadTask?>(null);

  final _supabase = Supabase.instance.client;
  final _easyCompressor = EasyCompressor();

  /// Starts asynchronous background upload for a Story.
  void startStoryUpload({
    required File file,
    required bool isVideo,
    bool isVoice = false,
    int durationSeconds = 15,
    String caption = '',
    Map<String, dynamic>? sticker,
    int filterIndex = 0,
    bool isCloseFriends = false,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) {
    final taskId = 'story_${DateTime.now().millisecondsSinceEpoch}';
    final task = StoryUploadTask(
      id: taskId,
      file: file,
      isVideo: isVideo,
      isVoice: isVoice,
      durationSeconds: durationSeconds,
      caption: caption,
      sticker: sticker,
      filterIndex: filterIndex,
      isCloseFriends: isCloseFriends,
      status: isVoice ? UploadStatus.uploading : UploadStatus.compressing,
      progress: 0.1,
    );

    storyUploadNotifier.value = task;
    unawaited(_executeStoryUpload(task, onComplete, onError));
  }

  /// Starts asynchronous background upload for a Voice Story / Status.
  void startVoiceStoryUpload({
    required File file,
    required int durationSeconds,
    required String gradientTheme,
    bool isCloseFriends = false,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) {
    startStoryUpload(
      file: file,
      isVideo: false,
      isVoice: true,
      durationSeconds: durationSeconds,
      caption: '<!--VOICE:{"gradient":"$gradientTheme","duration":$durationSeconds}-->',
      isCloseFriends: isCloseFriends,
      onComplete: onComplete,
      onError: onError,
    );
  }

  Future<void> _executeStoryUpload(
    StoryUploadTask task,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  ) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('User not signed in');

      File processedFile = task.file;

      if (task.isVoice) {
        // Voice story - skip image/video processing
        task.status = UploadStatus.uploading;
        task.progress = 0.4;
        storyUploadNotifier.value = task;
      } else if (!task.isVideo) {
        // 1. Safety check for photos
        task.status = UploadStatus.safetyCheck;
        task.progress = 0.25;
        storyUploadNotifier.value = task;

        final safety = await ContentSafetyService.instance.checkImageSafety(
          file: processedFile,
        );
        if (!safety.isSafe) {
          throw Exception(
            safety.errorMessage ??
                'This story was flagged as inappropriate and cannot be shared.',
          );
        }

        // Compress image
        task.status = UploadStatus.compressing;
        task.progress = 0.4;
        storyUploadNotifier.value = task;

        final bytes = await processedFile.readAsBytes();
        final compressed =
            await MediaCompressionService.instance.compressImageBytes(
          bytes,
          originalContentType: 'image/jpeg',
          originalFileName: 'story.jpg',
          maxDimension: 1920,
          quality: 85,
        );
        if (compressed.wasCompressed) {
          final tempPath =
              '${Directory.systemTemp.path}/compressed_story_${DateTime.now().millisecondsSinceEpoch}.jpg';
          processedFile = await File(tempPath).writeAsBytes(compressed.bytes);
        }
      } else {
        // Video compression
        task.status = UploadStatus.compressing;
        task.progress = 0.35;
        storyUploadNotifier.value = task;

        try {
          final compResult = await _easyCompressor.compressVideo(
            processedFile.path,
            config: const CompressionConfig(quality: 75, maxHeight: 1080),
            onProgress: (p) {
              task.progress = 0.35 + (p * 0.25);
              storyUploadNotifier.value = task;
            },
          );
          if (compResult.status == CompressionStatus.success &&
              compResult.outputPath.isNotEmpty) {
            final compFile = File(compResult.outputPath);
            if (await compFile.exists()) {
              processedFile = compFile;
            }
          }
        } catch (_) {}
      }

      // 2. Upload to Cloudflare R2
      task.status = UploadStatus.uploading;
      task.progress = 0.65;
      storyUploadNotifier.value = task;

      final ext = processedFile.path.split('.').last.toLowerCase();
      final fileName = 'story_${user.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      final remoteUrl = await CloudflareStorageService.instance.upload(
        bucket: 'stories',
        path: fileName,
        file: processedFile,
        compressImage: !task.isVideo && !task.isVoice,
        onProgress: (p) {
          task.progress = 0.65 + (p * 0.25);
          storyUploadNotifier.value = task;
        },
      );

      // 3. Finalize in Supabase user_stories table
      task.status = UploadStatus.finalizing;
      task.progress = 0.95;
      storyUploadNotifier.value = task;

      final now = DateTime.now();
      final expiresAt = now.add(const Duration(hours: 24)).toIso8601String();

      final String mediaType;
      if (task.isVoice) {
        mediaType = 'voice';
      } else if (task.isVideo) {
        mediaType = 'video';
      } else {
        mediaType = 'image';
      }

      await _supabase.from('user_stories').insert({
        'user_id': user.id,
        'media_url': remoteUrl,
        'media_type': mediaType,
        'caption': task.caption,
        'duration_seconds': task.durationSeconds,
        'visibility': task.isCloseFriends ? 'close_friends' : 'public',
        'created_at': now.toIso8601String(),
        'expires_at': expiresAt,
      });

      // 4. Auto-feed into sounds_library if video story
      if (task.isVideo) {
        try {
          final profile = await _supabase
              .from('profiles')
              .select('username')
              .eq('id', user.id)
              .maybeSingle();
          final username = profile?['username'] ?? 'creator';

          await _supabase.from('sounds_library').insert({
            'title': task.caption.isNotEmpty ? task.caption : 'Original Sound',
            'artist': '@$username',
            'audio_url': remoteUrl,
            'duration': '0:15',
            'category': 'Stories',
            'is_trending': false,
            'usage_count': 1,
            'created_at': DateTime.now().toIso8601String(),
          });
        } catch (_) {}
      }

      task.status = UploadStatus.completed;
      task.progress = 1.0;
      storyUploadNotifier.value = task;

      onComplete?.call();

      // Clear after brief success display
      Future.delayed(const Duration(seconds: 2), () {
        if (storyUploadNotifier.value?.id == task.id) {
          storyUploadNotifier.value = null;
        }
      });
    } catch (e) {
      task.status = UploadStatus.failed;
      task.error = e.toString();
      storyUploadNotifier.value = task;
      onError?.call(e.toString());

      Future.delayed(const Duration(seconds: 4), () {
        if (storyUploadNotifier.value?.id == task.id) {
          storyUploadNotifier.value = null;
        }
      });
    }
  }

  /// Starts asynchronous background upload for a Feed Post or Reel.
  void startFeedUpload({
    required String type, // 'post' or 'reel'
    required String title,
    required String caption,
    required List<File> mediaFiles,
    File? thumbnailFile,
    String category = 'General',
    Duration? duration,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) {
    final taskId = '${type}_${DateTime.now().millisecondsSinceEpoch}';
    final task = FeedUploadTask(
      id: taskId,
      type: type,
      title: title,
      caption: caption,
      mediaFiles: mediaFiles,
      thumbnailFile: thumbnailFile,
      category: category,
      duration: duration,
      status: UploadStatus.compressing,
      progress: 0.1,
    );

    feedUploadNotifier.value = task;
    unawaited(_executeFeedUpload(task, onComplete, onError));
  }

  Future<void> _executeFeedUpload(
    FeedUploadTask task,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  ) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('User not signed in');

      final List<String> uploadedUrls = [];
      String? uploadedThumbnailUrl;

      // 1. Process and upload media files
      final totalItems = task.mediaFiles.length;
      for (int i = 0; i < totalItems; i++) {
        File f = task.mediaFiles[i];
        final isVid = task.type == 'reel' ||
            f.path.toLowerCase().endsWith('.mp4') ||
            f.path.toLowerCase().endsWith('.mov');

        task.status = UploadStatus.compressing;
        task.progress = 0.15 + (i / totalItems) * 0.25;
        feedUploadNotifier.value = task;

        if (isVid) {
          try {
            final comp = await _easyCompressor.compressVideo(
              f.path,
              config: const CompressionConfig(quality: 75, maxHeight: 1080),
            );
            if (comp.status == CompressionStatus.success &&
                comp.outputPath.isNotEmpty) {
              final compFile = File(comp.outputPath);
              if (await compFile.exists()) {
                f = compFile;
              }
            }
          } catch (_) {}
        } else {
          final bytes = await f.readAsBytes();
          final compressed =
              await MediaCompressionService.instance.compressImageBytes(
            bytes,
            originalContentType: 'image/jpeg',
            originalFileName: 'post_image.jpg',
            maxDimension: 1920,
            quality: 85,
          );
          if (compressed.wasCompressed) {
            final tempPath =
                '${Directory.systemTemp.path}/comp_post_${DateTime.now().millisecondsSinceEpoch}_$i.jpg';
            f = await File(tempPath).writeAsBytes(compressed.bytes);
          }
        }

        task.status = UploadStatus.uploading;
        task.progress = 0.40 + (i / totalItems) * 0.35;
        feedUploadNotifier.value = task;

        final bucketName = task.type == 'reel' ? 'reels' : 'posts';
        final ext = f.path.split('.').last.toLowerCase();
        final pathName = '${task.type}_${user.id}_${DateTime.now().millisecondsSinceEpoch}_$i.$ext';

        final url = await CloudflareStorageService.instance.upload(
          bucket: bucketName,
          path: pathName,
          file: f,
          compressImage: !isVid,
          onProgress: (p) {
            task.progress = 0.40 + ((i + p) / totalItems) * 0.35;
            feedUploadNotifier.value = task;
          },
        );
        uploadedUrls.add(url);
      }

      // 2. Upload thumbnail if present
      if (task.thumbnailFile != null && await task.thumbnailFile!.exists()) {
        final ext = task.thumbnailFile!.path.split('.').last.toLowerCase();
        final thumbPath = 'thumb_${user.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
        uploadedThumbnailUrl = await CloudflareStorageService.instance.upload(
          bucket: 'thumbnails',
          path: thumbPath,
          file: task.thumbnailFile!,
          compressImage: true,
        );
      }

      // 3. Finalize in Supabase
      task.status = UploadStatus.finalizing;
      task.progress = 0.90;
      feedUploadNotifier.value = task;

      final profile = await _supabase
          .from('profiles')
          .select('username, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      final username = profile?['username'] ?? 'creator';
      final avatarUrl = profile?['avatar_url'] ?? '';

      if (task.type == 'reel') {
        final videoUrl = uploadedUrls.first;
        final thumb = uploadedThumbnailUrl ?? (avatarUrl.isNotEmpty ? avatarUrl : videoUrl);

        final reelInsertRes = await _supabase.from('reels').insert({
          'user_id': user.id,
          'title': task.title.isNotEmpty ? task.title : 'Reel by @$username',
          'description': task.caption,
          'video_url': videoUrl,
          'thumbnail_url': thumb,
          'category': task.category,
          'duration_seconds': (task.duration?.inSeconds ?? 30) > 0
              ? task.duration!.inSeconds
              : 30,
          'is_published': true,
          'views_count': 0,
          'likes_count': 0,
          'comments_count': 0,
          'created_at': DateTime.now().toIso8601String(),
        }).select('id').maybeSingle();

        // Auto-feed sound into sounds_library & community sounds for community & Profile Anthem!
        try {
          final durSec = task.duration?.inSeconds ?? 30;
          final durStr =
              '${durSec ~/ 60}:${(durSec % 60).toString().padLeft(2, '0')}';
          final soundTitle = task.title.isNotEmpty ? task.title : 'Original Sound - $username';

          try {
            await _supabase.rpc('register_community_sound', params: {
              'p_title': soundTitle,
              'p_artist': '@$username',
              'p_audio_url': videoUrl,
              'p_cover_url': thumb,
              'p_duration': durStr,
              'p_category': task.category,
              'p_source_reel_id': reelInsertRes != null ? reelInsertRes['id'] : null,
            });
          } catch (_) {
            await _supabase.from('sounds_library').insert({
              'title': soundTitle,
              'artist': '@$username',
              'audio_url': videoUrl,
              'cover_url': thumb,
              'duration': durStr,
              'category': task.category,
              'is_trending': false,
              'usage_count': 1,
              'created_at': DateTime.now().toIso8601String(),
            });
          }
        } catch (_) {}
      } else {
        // Feed Post - Insert into discussion_posts
        final nowUtc = DateTime.now().toUtc();
        try {
          final inserted = await _supabase.from('discussion_posts').insert({
            'student_id': user.id,
            'title': task.title.isNotEmpty ? task.title : (task.caption.length > 50 ? task.caption.substring(0, 50) : task.caption),
            'content': task.caption,
            'image_url': uploadedUrls.isNotEmpty ? uploadedUrls.first : '',
            'post_type': uploadedUrls.length > 1 ? 'carousel' : (uploadedUrls.isNotEmpty ? 'image' : 'text'),
            'is_draft': false,
            'published_at': nowUtc.toIso8601String(),
            'created_at': nowUtc.toIso8601String(),
            'updated_at': nowUtc.toIso8601String(),
          }).select('id').maybeSingle();

          if (inserted != null && uploadedUrls.length > 1) {
            final mediaRows = <Map<String, dynamic>>[];
            for (int i = 0; i < uploadedUrls.length; i++) {
              mediaRows.add({
                'post_id': inserted['id'],
                'media_type': 'image',
                'media_url': uploadedUrls[i],
                'sort_order': i,
              });
            }
            await _supabase.from('post_media').insert(mediaRows);
          }
        } catch (_) {
          // Fallback to posts table
          await _supabase.from('posts').insert({
            'user_id': user.id,
            'caption': task.caption,
            'media_urls': uploadedUrls,
            'created_at': DateTime.now().toIso8601String(),
          });
        }
      }

      task.status = UploadStatus.completed;
      task.progress = 1.0;
      feedUploadNotifier.value = task;

      onComplete?.call();

      Future.delayed(const Duration(seconds: 2), () {
        if (feedUploadNotifier.value?.id == task.id) {
          feedUploadNotifier.value = null;
        }
      });
    } catch (e) {
      task.status = UploadStatus.failed;
      task.error = e.toString();
      feedUploadNotifier.value = task;
      onError?.call(e.toString());

      Future.delayed(const Duration(seconds: 4), () {
        if (feedUploadNotifier.value?.id == task.id) {
          feedUploadNotifier.value = null;
        }
      });
    }
  }
}
