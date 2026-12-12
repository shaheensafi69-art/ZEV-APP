import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/game_model.dart';
import '../services/game_service.dart';
import '../widgets/game_iframe_view.dart';

/// Fullscreen HTML5 game launcher screen supporting Web (responsive iframe)
/// and Android/iOS (high-performance WKWebView/Android WebView),
/// strictly preserving partner CLID tracking and handling device orientation.
class GameLauncherScreen extends StatefulWidget {
  final GameModel game;
  final String? roomCode;
  final String? externalRoomUrl;
  final String? peerName;
  final bool isHost;

  const GameLauncherScreen({
    super.key,
    required this.game,
    this.roomCode,
    this.externalRoomUrl,
    this.peerName,
    this.isHost = false,
  });

  @override
  State<GameLauncherScreen> createState() => _GameLauncherScreenState();
}

class _GameLauncherScreenState extends State<GameLauncherScreen> {
  WebViewController? _webViewController;
  bool _isLoading = true;
  int _loadingProgress = 0;
  bool _isFullscreen = false;
  bool _isMatchGuideExpanded = false;
  bool _isBarVisible = true;

  @override
  void initState() {
    super.initState();
    _applyOrientationLock();
    _initWebView();
    GameService.instance.recordGamePlayed(widget.game.id);

    // Auto-copy room code to clipboard immediately so user can paste in-game with 1 tap
    if (widget.roomCode != null && widget.roomCode!.trim().isNotEmpty) {
      Clipboard.setData(ClipboardData(text: widget.roomCode!.trim()));
    }
  }

  void _applyOrientationLock() {
    if (kIsWeb) return;

    if (widget.game.orientation == GameOrientation.landscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else if (widget.game.orientation == GameOrientation.portrait) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  void _initWebView() {
    if (kIsWeb) {
      setState(() => _isLoading = false);
      return;
    }

    final targetUrl = (widget.externalRoomUrl != null &&
            widget.externalRoomUrl!.isNotEmpty)
        ? widget.externalRoomUrl!
        : widget.game.buildInviteUrl(roomCode: widget.roomCode);

    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) {
              setState(() {
                _loadingProgress = progress;
                if (progress >= 95) _isLoading = false;
              });
            }
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() {
                _isLoading = false;
                _loadingProgress = 100;
              });
              _injectAutoJoinScript();
            }
          },
          onWebResourceError: (error) {
            debugPrint('Game WebView error: ${error.description}');
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(targetUrl));
  }

  /// Injects automated in-game access script into the HTML5 game WebView
  /// to communicate with Playgama Bridge SDK multiplayer room APIs and
  /// auto-fill room code inputs in HTML5 games.
  void _injectAutoJoinScript() {
    if (kIsWeb || _webViewController == null) return;
    if (widget.roomCode == null || widget.roomCode!.trim().isEmpty) return;

    final safeCode = widget.roomCode!
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll("'", r"\'");

    final script = '''
(function() {
  try {
    window.ZEV_ROOM_CODE = '$safeCode';
    console.log('[ZEV Games] Active Room Code initialized:', window.ZEV_ROOM_CODE);

    // 1. Hook Playgama Bridge Multiplayer API if available
    function checkBridgeMultiplayer() {
      if (window.bridge && window.bridge.multiplayer) {
        try {
          console.log('[ZEV Games] Playgama Bridge detected. Attempting joinRoom...');
          window.bridge.multiplayer.joinRoom({
            roomId: window.ZEV_ROOM_CODE,
            code: window.ZEV_ROOM_CODE
          }).then(function() {
            console.log('[ZEV Games] bridge.multiplayer.joinRoom succeeded!');
          }).catch(function(err) {
            console.log('[ZEV Games] bridge.multiplayer.joinRoom note:', err);
          });
        } catch(e) {
          console.log('[ZEV Games] Bridge join error:', e);
        }
      }
    }

    checkBridgeMultiplayer();
    var bridgeInterval = setInterval(checkBridgeMultiplayer, 1500);
    setTimeout(function() { clearInterval(bridgeInterval); }, 15000);

    // 2. DOM Room Code Auto-Filler for in-game HTML5 input fields
    function autoFillRoomInputs(targetDoc) {
      if (!targetDoc) return;
      try {
        var inputs = targetDoc.querySelectorAll('input[type="text"], input[type="number"], input:not([type])');
        for (var i = 0; i < inputs.length; i++) {
          var inp = inputs[i];
          var placeholder = (inp.placeholder || '').toLowerCase();
          var name = (inp.name || '').toLowerCase();
          var id = (inp.id || '').toLowerCase();
          var cls = (inp.className || '').toLowerCase();
          var isRoomField = placeholder.includes('room') || placeholder.includes('code') || placeholder.includes('lobby') ||
                            name.includes('room') || name.includes('code') || id.includes('room') || cls.includes('room');
          if (isRoomField && (!inp.value || inp.value.trim() === '')) {
            inp.value = window.ZEV_ROOM_CODE;
            inp.dispatchEvent(new Event('input', { bubbles: true }));
            inp.dispatchEvent(new Event('change', { bubbles: true }));
            console.log('[ZEV Games] Auto-filled room code into input element:', inp);
          }
        }
      } catch(e) {}
    }

    autoFillRoomInputs(document);
    var domInterval = setInterval(function() {
      autoFillRoomInputs(document);
      try {
        var iframes = document.querySelectorAll('iframe');
        for (var j = 0; j < iframes.length; j++) {
          try {
            autoFillRoomInputs(iframes[j].contentDocument || iframes[j].contentWindow.document);
          } catch(ex) {}
        }
      } catch(e) {}
    }, 2000);
    setTimeout(function() { clearInterval(domInterval); }, 30000);

    // 3. PostMessage Handler for iframe-to-parent room inquiries
    window.addEventListener('message', function(ev) {
      if (!ev.data) return;
      try {
        if (ev.data.type === 'ZEV_GET_ROOM_CODE' || ev.data === 'get_room_code') {
          ev.source.postMessage({ type: 'ZEV_ROOM_CODE_RESPONSE', roomCode: window.ZEV_ROOM_CODE }, '*');
        }
      } catch(e) {}
    });
  } catch(globalErr) {
    console.log('[ZEV Games] AutoJoin Script error:', globalErr);
  }
})();
''';

    _webViewController!.runJavaScript(script).catchError((e) {
      debugPrint('[ZEV Games] JavaScript injection error: $e');
    });
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      // Restore default orientations and system chrome
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    if (!kIsWeb) {
      if (_isFullscreen) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    }
  }

  Future<bool> _onWillPop() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.exit_to_app_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Exit Game?', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Text(
          'Are you sure you want to leave ${widget.game.title}? Any unsaved in-game progress will be lost.',
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Playing'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    return confirm ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final targetUrl = (widget.externalRoomUrl != null &&
            widget.externalRoomUrl!.isNotEmpty)
        ? widget.externalRoomUrl!
        : widget.game.buildInviteUrl(roomCode: widget.roomCode);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          top: !_isFullscreen,
          bottom: false,
          child: Stack(
            children: [
              // 1. The Game Content
              Positioned.fill(
                child: kIsWeb
                    ? GameIframeView(
                        gameUrl: targetUrl,
                        viewId: 'pg_game_${widget.game.id}',
                        onLoaded: () => setState(() => _isLoading = false),
                      )
                    : (_webViewController != null
                        ? WebViewWidget(controller: _webViewController!)
                        : const SizedBox.shrink()),
              ),

              // 2. Loading Indicator & Tips
              if (_isLoading)
                Positioned.fill(
                  child: Container(
                    color: const Color(0xFF0F172A),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              gradient: const LinearGradient(
                                colors: [Color(0xFF2563EB), Color(0xFF8B5CF6)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF2563EB).withValues(alpha: 0.5),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.sports_esports_rounded, size: 40, color: Colors.white),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            widget.game.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Loading Game Assets...',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: 180,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: _loadingProgress > 0 ? _loadingProgress / 100 : null,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation(Color(0xFF3B82F6)),
                                minHeight: 6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 3. Floating In-Game Controls (Unified Collapsible Bar or Mini Floating Pill)
              if (_isBarVisible)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: _buildUnifiedFloatingBar(context),
                )
              else
                Positioned(
                  top: 12,
                  left: 12,
                  child: _buildCollapsedControlsPill(),
                ),

              // 4. Floating 1v1 Dedicated Match Assistant Card (Positioned safely below bar)
              if (_isBarVisible &&
                  _isMatchGuideExpanded &&
                  widget.roomCode != null &&
                  widget.roomCode!.isNotEmpty)
                Positioned(
                  top: 68,
                  right: 12,
                  child: _buildMatchAssistantCard(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Unified in-game controls bar. Avoids colliding or overlapping with game headers
  /// and provides quick access to exit, fullscreen, room code, 1v1 guide, and hide/collapse.
  Widget _buildUnifiedFloatingBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Back/Close button
            IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
              tooltip: 'Exit Game',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () async {
                final shouldExit = await _onWillPop();
                if (shouldExit && context.mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),

            const SizedBox(width: 4),

            // 2. Game Title (Constrained with ellipsis)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                widget.game.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

            const SizedBox(width: 6),

            // 3. Room code badge if available
            if (widget.roomCode != null && widget.roomCode!.isNotEmpty) ...[
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Clipboard.setData(ClipboardData(text: widget.roomCode!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Room Code ${widget.roomCode} copied to clipboard!'),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.copy_rounded, color: Colors.white, size: 12),
                      const SizedBox(width: 4),
                      Text(
                        'Room: ${widget.roomCode!}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // 4. 1v1 Guide Pill
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() => _isMatchGuideExpanded = !_isMatchGuideExpanded);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _isMatchGuideExpanded
                        ? const Color(0xFF8B5CF6).withValues(alpha: 0.35)
                        : Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.6),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isMatchGuideExpanded
                            ? Icons.help_rounded
                            : Icons.help_outline_rounded,
                        size: 13,
                        color: const Color(0xFFA78BFA),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        '1v1 Guide',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 4),
            ],

            // 5. Fullscreen toggle
            IconButton(
              icon: Icon(
                _isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                color: Colors.white,
                size: 20,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: 'Toggle Fullscreen',
              onPressed: _toggleFullscreen,
            ),

            // 6. Collapse/Hide Button
            IconButton(
              icon: const Icon(
                Icons.keyboard_arrow_up_rounded,
                color: Color(0xFF94A3B8),
                size: 22,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: 'Hide Controls / پنهان کردن',
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _isBarVisible = false;
                  _isMatchGuideExpanded = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Controls hidden. Tap the corner icon anytime to show.'),
                    duration: Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Compact floating mini-pill shown when controls are collapsed.
  /// Occupies minimal screen real estate and leaves in-game buttons unobstructed.
  Widget _buildCollapsedControlsPill() {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() => _isBarVisible = true);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A).withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 16),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 16),
            if (widget.roomCode != null && widget.roomCode!.isNotEmpty) ...[
              const SizedBox(width: 4),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                widget.roomCode!,
                style: const TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 1v1 Dedicated Match Assistant overlay card.
  Widget _buildMatchAssistantCard() {
    final code = widget.roomCode!;
    final opponent = widget.peerName != null && widget.peerName!.isNotEmpty
        ? widget.peerName!
        : 'Opponent';

    return Container(
      width: 250,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF8B5CF6), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.sports_esports_rounded,
                      size: 16, color: Color(0xFF8B5CF6)),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      '1v1 Match vs $opponent',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => setState(() => _isMatchGuideExpanded = false),
                child: const Icon(Icons.close_rounded,
                    size: 18, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Code: $code',
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Room code $code copied!'),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: const Row(
                    children: [
                      Icon(Icons.copy_rounded, size: 12, color: Colors.white70),
                      SizedBox(width: 3),
                      Text('Copy',
                          style: TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.isHost
                ? '👑 You are Host:\n1. Choose "Private Room" in game.\n2. Use code $code so $opponent joins you!'
                : '🎯 You are Guest:\n1. Choose "Join Room" in game.\n2. Paste code $code to join $opponent!',
            style: const TextStyle(
              color: Color(0xFFE2E8F0),
              fontSize: 11,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
