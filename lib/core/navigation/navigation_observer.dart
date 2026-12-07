import 'package:flutter/material.dart';

/// Global RouteObserver for tracking route transitions (push, pop, modal routes)
/// Used by media players, ProfileAnthemCapsule, camera previews, and lifecycle managers.
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();
