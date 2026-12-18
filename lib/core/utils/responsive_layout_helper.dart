import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Shared responsive layout breakpoints and scaling helpers tuned across
/// every iPhone screen size (iPhone SE / mini 320–375pt through iPhone Pro
/// Max 430–440pt, Dynamic Island / notch safe areas, and iPad/desktop).
class ZevResponsive {
  ZevResponsive._();

  static const double compactWidthBreakpoint = 375.0;
  static const double regularWidthBreakpoint = 414.0;
  static const double tabletWidthBreakpoint = 720.0;
  static const double smallHeightBreakpoint = 700.0;

  /// Returns true on narrow phones such as iPhone SE and mini models.
  static bool isCompactWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compactWidthBreakpoint;

  /// Returns true on short phone viewports such as iPhone SE / 8.
  static bool isSmallHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < smallHeightBreakpoint;

  /// Adaptive horizontal screen padding that breathes on large iPhones
  /// without cramping narrow 320–375pt screens.
  static double horizontalPadding(
    BuildContext context, {
    double compact = 14.0,
    double regular = 20.0,
    double large = 24.0,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 360.0) return compact;
    if (width < compactWidthBreakpoint) return regular - 2.0;
    if (width < regularWidthBreakpoint) return regular;
    return large;
  }

  /// Safe horizontal margin for floating overlays (bottom nav capsules, banners)
  /// respecting both narrow phones and landscape notch/Dynamic Island insets.
  static double floatingDockHorizontalInset(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final sideSafeInset = math.max(mediaPadding.left, mediaPadding.right);
    final baseMargin = isCompactWidth(context) ? 12.0 : 20.0;
    return sideSafeInset + baseMargin;
  }

  /// Bottom offset for floating capsules above the home indicator (or screen
  /// edge on Home-button iPhones such as SE).
  static double floatingDockBottomOffset(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return bottomInset > 0 ? bottomInset + 6.0 : 12.0;
  }

  /// Responsive grid column count for game / card catalogs.
  static int gameGridColumns(double width) {
    if (width >= 960.0) return 4;
    if (width >= 600.0) return 3;
    return 2;
  }

  /// Adaptive aspect ratio preventing vertical card overflow on narrow iPhones.
  static double gameCardAspectRatio(double width) {
    if (width < 360.0) return 0.74;
    if (width < 390.0) return 0.78;
    return 0.82;
  }

  /// Bounds system Dynamic Type scaling on iOS so UI chrome, buttons, pills,
  /// and navigation capsules never overflow on large accessibility sizes
  /// (explicit chat/comment typography continues to use [ZevTextScaleService]).
  static TextScaler clampedTextScaler(BuildContext context) {
    return MediaQuery.textScalerOf(context).clamp(
      minScaleFactor: 0.85,
      maxScaleFactor: 1.22,
    );
  }
}
