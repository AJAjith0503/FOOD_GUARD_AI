import 'package:flutter/material.dart';

class AppColors {
  // Primary Palette
  static const Color primaryGreen = Color(0xFF2ECC71);
  static const Color deepTrustGreen = Color(0xFF1B6341);
  static const Color secondaryMint = Color(0xFFF6FBF7);
  
  // Semantic Colors (Safety)
  static const Color successSafe = Color(0xFF27AE60);
  static const Color warningCaution = Color(0xFFF39C12);
  static const Color errorCritical = Color(0xFFE74C3C);
  static const Color infoSystem = Color(0xFF3498DB);
  
  // Neutral Colors
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color richCharcoal = Color(0xFF1B1B1B);
  static const Color slateGray = Color(0xFF7F8C8D);
  static const Color mutedSurface = Color(0xFFE8F5EE);

  // Gradients
  static const LinearGradient mintGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFF1F8F4),
      Color(0xFFF6FBF7),
    ],
  );

  // Custom Shadow for cards
  static List<BoxShadow> softShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 25,
      offset: const Offset(0, 10),
    ),
  ];
}
