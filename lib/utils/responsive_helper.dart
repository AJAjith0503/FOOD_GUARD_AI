import 'package:flutter/material.dart';
import 'dart:math' as math;

class ResponsiveHelper {
  static late MediaQueryData _mediaQueryData;
  static late double screenWidth;
  static late double screenHeight;
  static late double _safeAreaHorizontal;
  static late double _safeAreaVertical;
  static late double b;
  static late double v;

  static void init(BuildContext context) {
    _mediaQueryData = MediaQuery.of(context);
    screenWidth = _mediaQueryData.size.width;
    screenHeight = _mediaQueryData.size.height;
    _safeAreaHorizontal = _mediaQueryData.padding.left + _mediaQueryData.padding.right;
    _safeAreaVertical = _mediaQueryData.padding.top + _mediaQueryData.padding.bottom;
    b = (screenWidth - _safeAreaHorizontal) / 100;
    v = (screenHeight - _safeAreaVertical) / 100;
  }

  // Scaled Width based on reference width (375px)
  static double sw(double size) {
    return (size / 375) * screenWidth;
  }

  // Scaled Height based on reference height (812px)
  static double sh(double size) {
    return (size / 812) * screenHeight;
  }

  // Scaled Font Size (uses smaller scale factor to prevent too large text on tablets)
  static double sp(double size) {
    double scale = math.min(screenWidth / 375, screenHeight / 812);
    // Clamp the scale to prevent massive text on very large screens or tiny text on small ones
    scale = scale.clamp(0.8, 1.4);
    return size * scale;
  }

  // Scaling based on shortest side (good for icons and square elements)
  static double setSize(double size) {
    double minSide = screenWidth < screenHeight ? screenWidth : screenHeight;
    return (size / 375) * minSide;
  }

  static bool get isPortrait => screenWidth < screenHeight;
  static bool get isTablet => (screenWidth > 600 && screenHeight > 600);
}

// Extension for easier access
extension ResponsiveDouble on num {
  double get w => ResponsiveHelper.sw(toDouble());
  double get h => ResponsiveHelper.sh(toDouble());
  double get sp => ResponsiveHelper.sp(toDouble());
  double get s => ResponsiveHelper.setSize(toDouble());
}
