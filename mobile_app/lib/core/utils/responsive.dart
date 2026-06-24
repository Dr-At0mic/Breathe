import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Responsive layout breakpoints and utilities for the Breathe app.
abstract final class Responsive {
  /// Small phone (e.g. 320px width)
  static const double breakpointSmall = 360;

  /// Large phone (e.g. 414px width)
  static const double breakpointMedium = 414;

  /// Tablet / large device
  static const double breakpointLarge = 600;

  /// Max content width for readability on tablets
  static const double maxContentWidth = 440;

  /// Returns a value that scales between [min] and [max] based on [width].
  static double scale(double width, double min, double max) {
    if (width <= breakpointSmall) return min;
    if (width >= breakpointMedium) return max;
    final t = (width - breakpointSmall) / (breakpointMedium - breakpointSmall);
    return min + (max - min) * t;
  }
}

/// Extension to access responsive values from BuildContext.
extension ResponsiveContext on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);
  double get width => screenSize.width;
  double get height => screenSize.height;

  bool get isSmallPhone => width < Responsive.breakpointSmall;
  bool get isTablet => width >= Responsive.breakpointLarge;

  /// Horizontal padding: 16-24 on phones, more on tablets.
  double get horizontalPadding {
    if (width >= Responsive.breakpointLarge) {
      return math.max(24, (width - Responsive.maxContentWidth) / 2);
    }
    return Responsive.scale(width, 16, 24);
  }

  /// Vertical spacing between sections.
  double get verticalSpacing => Responsive.scale(width, 24, 40);

  /// Logo size: 64-96 based on screen.
  double get logoSize => Responsive.scale(width, 64, 96);

  /// Card horizontal padding.
  double get cardPadding => Responsive.scale(width, 20, 28);

  /// Card border radius.
  double get cardRadius => Responsive.scale(width, 20, 32);

  /// Bottom padding to clear the floating nav bar (nav height + shadow + system inset).
  ///
  /// Must stay in sync with [MainShell]'s `_CustomBottomNav`: `extendBody: true` lets
  /// body paint under the bar, so scrollable screens need generous clearance. Large
  /// text/accessibility scales the nav labels; factor that in so CTAs are not clipped.
  double get bottomNavBarPadding {
    final viewPadding = MediaQuery.viewPaddingOf(this).bottom;
    // `_CustomBottomNav`: top 14 + row (~active tile ~77) + bottom 8 + viewPadding → ~110+;
    // keep headroom for text scaling and drop shadow above the bar.
    final textScale =
        MediaQuery.textScalerOf(this).clamp(maxScaleFactor: 1.6).scale(1.0);
    const navBarBase = 118.0;
    const shadowBuffer = 36.0;
    final navScaled = navBarBase * (1.0 + (textScale - 1.0) * 0.45);
    return navScaled + shadowBuffer + viewPadding;
  }
}
