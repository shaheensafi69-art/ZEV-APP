import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/navigation/navigation_observer.dart';
import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../main_navigation/screens/zev_main_layout.dart';
import '../../reels/widgets/audio_picker_sheet.dart';

/// Next-Generation 30-Second Profile Anthem Capsule.
/// Features rhythmic live sound wave equalizer, audio preview playback,
/// SharedPreferences persistence, and luxury dark/light mode aesthetics.
class ProfileAnthemCapsule extends StatefulWidget {
  final String userId;
  final bool isMyProfile;

  const ProfileAnthemCapsule({
    super.key,
    required this.userId,
    required this.isMyProfile,
  });

  /// Instantly stops any active profile anthem playing across the entire application
  static void stopActiveAnthem() {
    _ProfileAnthemCapsuleState.stopAll();
  }

  @override
  State<ProfileAnthemCapsule> createState() => _ProfileAnthemCapsuleState();
}

class _ProfileAnthemCapsuleState extends State<ProfileAnthemCapsule>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, RouteAware {
  static final Set<_ProfileAnthemCapsuleState> _activeInstances = {};

  static void stopAll() {
    for (final state in _activeInstances.toList()) {
      if (state.mounted && state._isPlaying) {
        state._stopAnthem();
      }
    }
  }

  late final AnimationController _waveController;
  AudioPlayer? _audioPlayer;

  bool _isPlaying = false;
  bool _isLoading = true;
  String? _title;
  String? _artist;
  String? _audioUrl;
  Timer? _anthemLimitTimer;
  ModalRoute<void>? _subscribedRoute;

  static const String _defaultTitle = "Viva La Vida";
  static const String _defaultArtist = "Coldplay";
  static const String _defaultAudioUrl =
      "https://cdn.pixabay.com/download/audio/2022/05/27/audio_1808fbf07a.mp3?filename=lofi-study-112191.mp3";

  String get _displayTitle {
    final raw = (_title ?? '').trim();
    if (raw.isEmpty) return "Profile Anthem";
    if (raw.toLowerCase().startsWith('reel by @') ||
        raw.toLowerCase().startsWith('reel by ') ||
        raw.toLowerCase().startsWith('video by @')) {
      return "Profile Anthem";
    }
    return raw;
  }

  String get _displayArtist {
    final raw = (_artist ?? '').trim();
    if (raw.isEmpty || raw == "Unknown Artist") return "Original Audio";
    if (raw.startsWith('@')) {
      final withoutAt = raw.substring(1).trim();
      return withoutAt.isNotEmpty ? withoutAt : "Original Audio";
    }
    return raw;
  }

  @override
  void initState() {
    super.initState();
    _activeInstances.add(this);
    WidgetsBinding.instance.addObserver(this);
    ZevMainLayout.currentTabNotifier.addListener(_onMainTabChanged);
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _loadSavedAnthem();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = modalRoute;
      if (modalRoute != null) {
        appRouteObserver.subscribe(this, modalRoute);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When the phone screen turns off, phone is locked, or app goes to background
    if (state != AppLifecycleState.resumed) {
      _stopAnthem();
    }
  }

  @override
  void didPushNext() {
    // A new route was pushed on top of this profile (e.g. Settings, Viewer, Chat, etc.)
    _stopAnthem();
    super.didPushNext();
  }

  @override
  void didPop() {
    // Profile screen was popped
    _stopAnthem();
    super.didPop();
  }

  void _onMainTabChanged() {
    // When user switches away from Profile tab (tab 4) in bottom navigation
    if (ZevMainLayout.currentTabNotifier.value != 4) {
      _stopAnthem();
    }
  }

  @override
  void dispose() {
    _activeInstances.remove(this);
    WidgetsBinding.instance.removeObserver(this);
    ZevMainLayout.currentTabNotifier.removeListener(_onMainTabChanged);
    if (_subscribedRoute != null) {
      try {
        appRouteObserver.unsubscribe(this);
      } catch (_) {}
    }
    _stopAnthem();
    _anthemLimitTimer?.cancel();
    _waveController.dispose();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    super.dispose();
  }

  Future<void> _loadSavedAnthem() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = widget.userId;
      final savedTitle = prefs.getString('zev_anthem_title_$key');
      final savedArtist = prefs.getString('zev_anthem_artist_$key');
      final savedUrl = prefs.getString('zev_anthem_url_$key');

      if (mounted) {
        setState(() {
          _title = savedTitle ?? (widget.isMyProfile ? null : _defaultTitle);
          _artist = savedArtist ?? (widget.isMyProfile ? null : _defaultArtist);
          _audioUrl = savedUrl ?? (widget.isMyProfile ? null : _defaultAudioUrl);
          _isLoading = false;
        });

        // Automatically auto-play anthem when visiting another user's profile
        if (!widget.isMyProfile && (_audioUrl ?? '').isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_isPlaying) {
              _startAnthem();
            }
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickNewAnthem() async {
    HapticFeedback.lightImpact();
    final track = await AudioPickerSheet.show(context);
    if (track == null) return;

    final prefs = await SharedPreferences.getInstance();
    final key = widget.userId;
    await prefs.setString('zev_anthem_title_$key', track.title);
    await prefs.setString('zev_anthem_artist_$key', track.artist);
    await prefs.setString('zev_anthem_url_$key', track.audioUrl);

    if (_isPlaying) {
      await _stopAnthem();
    }

    if (mounted) {
      setState(() {
        _title = track.title;
        _artist = track.artist;
        _audioUrl = track.audioUrl;
      });
    }
  }

  Future<void> _togglePlay() async {
    HapticFeedback.lightImpact();
    if (_isPlaying) {
      await _stopAnthem();
    } else {
      await _startAnthem();
    }
  }

  Future<void> _startAnthem() async {
    final url = _audioUrl ?? _defaultAudioUrl;
    if (url.isEmpty) return;

    _audioPlayer ??= AudioPlayer();
    _waveController.repeat(reverse: true);

    setState(() => _isPlaying = true);

    try {
      // Loop anthem seamlessly while user is on profile
      await _audioPlayer!.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer!.play(UrlSource(url));
    } catch (e) {
      debugPrint("Anthem audio error: $e");
      if (mounted) _stopAnthem();
    }
  }

  Future<void> _stopAnthem() async {
    _anthemLimitTimer?.cancel();
    _waveController.stop();
    _waveController.reset();
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
    if (mounted) {
      setState(() => _isPlaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const SizedBox.shrink();

    final isDark = ThemeService.instance.isDarkMode ||
        Theme.of(context).brightness == Brightness.dark;

    // If profile owner hasn't set an anthem yet
    if (_title == null || _audioUrl == null) {
      if (!widget.isMyProfile) return const SizedBox.shrink();

      return GestureDetector(
        onTap: _pickNewAnthem,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131927) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : ZevColors.border,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF6366F1)],
                  ),
                ),
                child: const Icon(
                  Icons.music_note_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "Add Profile Anthem (30s)",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.add_rounded,
                size: 16,
                color: isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131927) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isPlaying
              ? (isDark ? const Color(0xFF0284C7) : ZevColors.primaryBlue)
              : (isDark ? const Color(0xFF1E293B) : ZevColors.border),
          width: _isPlaying ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _isPlaying
                ? const Color(0xFF0284C7).withValues(alpha: isDark ? 0.25 : 0.15)
                : Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: _isPlaying ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Play / Pause Circle
          GestureDetector(
            onTap: _togglePlay,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: _isPlaying
                      ? const [Color(0xFFEC4899), Color(0xFFF43F5E)]
                      : const [Color(0xFF0284C7), Color(0xFF2563EB)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: (_isPlaying
                            ? const Color(0xFFEC4899)
                            : const Color(0xFF0284C7))
                        .withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Track Details & Animated Equalizer
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        "Anthem",
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? const Color(0xFF38BDF8) : ZevColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    // Equalizer bars
                    AnimatedBuilder(
                      animation: _waveController,
                      builder: (context, _) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(5, (index) {
                            final phase = index * 0.9;
                            final val = _isPlaying
                                ? (math.sin((_waveController.value * 2 * math.pi) + phase).abs() * 10 + 3)
                                : 3.0;
                            return Container(
                              margin: const EdgeInsets.only(right: 2.5),
                              width: 2.5,
                              height: val,
                              decoration: BoxDecoration(
                                color: _isPlaying
                                    ? const Color(0xFF0284C7)
                                    : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            );
                          }),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Owner edit button
          if (widget.isMyProfile) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _pickNewAnthem,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: isDark ? const Color(0xFF94A3B8) : ZevColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
