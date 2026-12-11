import 'package:flutter/material.dart';
import 'game_iframe_stub.dart'
    if (dart.library.html) 'game_iframe_web.dart' as platform_iframe;

/// Platform-agnostic game iframe renderer for Flutter Web.
class GameIframeView extends StatelessWidget {
  final String gameUrl;
  final String viewId;
  final VoidCallback? onLoaded;

  const GameIframeView({
    super.key,
    required this.gameUrl,
    required this.viewId,
    this.onLoaded,
  });

  @override
  Widget build(BuildContext context) {
    return platform_iframe.buildGameIframe(
      gameUrl: gameUrl,
      viewId: viewId,
      onLoaded: onLoaded,
    );
  }
}
