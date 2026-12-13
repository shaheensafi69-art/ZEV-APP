// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:js' as js;

StreamSubscription? _popStateSub;

void listenToPopState(void Function(String url) callback) {
  try {
    _popStateSub?.cancel();
    _popStateSub = html.window.onPopState.listen((event) {
      final path = html.window.location.pathname ?? '/';
      final search = html.window.location.search ?? '';
      callback('$path$search');
    });
  } catch (_) {}
}

void removePopStateListener() {
  try {
    _popStateSub?.cancel();
    _popStateSub = null;
  } catch (_) {}
}

void setBrowserUrl(String url) {
  try {
    html.window.history.pushState(null, '', url);
  } catch (_) {}
}

void replaceBrowserUrl(String url) {
  try {
    html.window.history.replaceState(null, '', url);
  } catch (_) {}
}

String getBrowserUrl() {
  try {
    return html.window.location.href;
  } catch (_) {
    return '';
  }
}

String getBrowserPath() {
  try {
    return html.window.location.pathname ?? '';
  } catch (_) {
    return '';
  }
}

String getBrowserSearch() {
  try {
    return html.window.location.search ?? '';
  } catch (_) {
    return '';
  }
}

Map<String, String> getBrowserQueryParams() {
  try {
    final uri = Uri.parse(html.window.location.href);
    return uri.queryParameters;
  } catch (_) {
    return {};
  }
}

void forceReleaseWebMediaHardware() {
  try {
    final elements = html.document.querySelectorAll('video, audio');
    for (final el in elements) {
      if (el is html.MediaElement && el.srcObject != null) {
        final stream = el.srcObject;
        if (stream is html.MediaStream) {
          for (final track in stream.getTracks()) {
            try {
              track.stop();
            } catch (_) {}
          }
        }
        el.srcObject = null;
      }
    }
    try {
      js.context.callMethod('zevForceStopMediaHardware', []);
    } catch (_) {}
  } catch (_) {}
}

void dismissWebSplash() {
  try {
    js.context.callMethod('zevDismissSplash', []);
  } catch (_) {}
  try {
    final el = html.document.getElementById('zev-splash');
    if (el != null) {
      el.style.opacity = '0';
      Timer(const Duration(milliseconds: 300), () {
        try {
          el.remove();
        } catch (_) {}
      });
    }
  } catch (_) {}
}
