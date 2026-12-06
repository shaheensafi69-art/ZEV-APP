import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/web_url_helper.dart';

/// Global RouteObserver for tracking route transitions (push, pop, modal routes)
/// and keeping the Web browser address bar in sync with in-app navigation.
/// Used by media players, ProfileAnthemCapsule, camera previews, and web routing.
class ZevRouteObserver extends RouteObserver<ModalRoute<void>> {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _syncUrl(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) {
      _syncUrl(newRoute);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute != null) {
      _syncUrl(previousRoute);
    }
  }

  void _syncUrl(Route<dynamic> route) {
    if (!kIsWeb) return;
    final name = route.settings.name;
    if (name != null && name.isNotEmpty && name.startsWith('/')) {
      setBrowserUrl(name);
    }
  }
}

final ZevRouteObserver appRouteObserver = ZevRouteObserver();
