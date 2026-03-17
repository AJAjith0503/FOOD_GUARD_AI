import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:ui' as ui;
import '../widgets/audio_visualizer.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import 'main_menu_screen.dart';
import '../services/voice_service.dart';
import 'dart:io';

class ResultScreen extends StatefulWidget {
  final Map<String, dynamic> analysisResult;
  final String frontImagePath;
  final String backImagePath;
  
  const ResultScreen({
    super.key, 
    required this.analysisResult, 
    required this.frontImagePath,
    required this.backImagePath,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  String _currentViewImage = "";

  @override
  void initState() {
    super.initState();
    _currentViewImage = widget.frontImagePath;
    _announceResult();
  }

  Future<void> _announceResult() async {
    final foodType = (widget.analysisResult['foodType'] ?? 'FOOD ITEM').toString();
    
    double moldP = widget.analysisResult['moldPercentage'] ?? 0.0;
    double darkP = widget.analysisResult['darkSpotPercentage'] ?? 0.0;
    double frontS = widget.analysisResult['frontScore'] ?? 0.0;
    double backS = widget.analysisResult['backScore'] ?? 0.0;

    if (moldP.isNaN || moldP.isInfinite) moldP = 0.0;
    if (darkP.isNaN || darkP.isInfinite) darkP = 0.0;
    if (frontS.isNaN || frontS.isInfinite) frontS = 0.0;
    if (backS.isNaN || backS.isInfinite) backS = 0.0;

    final moldPercent = (moldP * 100).clamp(0, 100).toInt();
    final darkPercent = (darkP * 100).clamp(0, 100).toInt();
    final frontPercent = (frontS * 100).clamp(0, 100).toInt();
    final backPercent = (backS * 100).clamp(0, 100).toInt();
    
    final status = widget.analysisResult['safetyStatus'] ?? 'Unknown';
    final rec = widget.analysisResult['safetyRecommendation'] ?? '';

    // 1. Announce Results
    if (widget.analysisResult['isPacked'] ?? false) {
      final detected = widget.analysisResult['detected'] ?? false;
      if (detected) {
        await VoiceService().speak(
          "Analysis complete. Expiry date detected. This food item is $status. $rec"
        );
      } else {
        await VoiceService().speak(
          "Analysis complete. No clear expiry date was detected. $rec"
        );
      }
    } else {
      String specificDefects = "";
      if (moldPercent > 5) specificDefects += " $moldPercent percent mold detected.";
      if (darkPercent > 5) specificDefects += " $darkPercent percent dark spots found.";

      await VoiceService().speak(
        "Analysis complete for $foodType. "
        "Front side is $frontPercent percent fresh. Back side is $backPercent percent fresh. "
        "$specificDefects Final decision: $status. $rec"
      );
    }

    // 2. Start Listener Loop
    bool commandRecognized = false;
    while (!commandRecognized && mounted) {
      await VoiceService().speak("Say scan again to start a new analysis, or say exit to close the app.");
      String? command = await VoiceService().listen(listenForSeconds: 5);
      
      if (command != null) {
        final lower = command.toLowerCase();
        if (lower.contains('scan') || lower.contains('again') || lower.contains('new')) {
          commandRecognized = true;
          _navigateToMainMenu();
        } else if (lower.contains('exit') || lower.contains('close') || lower.contains('quit')) {
          commandRecognized = true;
          await VoiceService().speak("Goodbye.");
          if (widget.analysisResult['isPacked'] ?? false) {
            SystemNavigator.pop();
          } else {
            SystemNavigator.pop();
          }
        }
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  void _navigateToMainMenu() {
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainMenuScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);

    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: SingleChildScrollView(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.arrow_back_ios, color: AppColors.richCharcoal, size: 24.s),
                      ),
                      Text(
                        'Two-Side Analysis',
                        style: GoogleFonts.poppins(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          color: AppColors.richCharcoal,
                        ),
                      ),
                      Icon(Icons.mic, color: AppColors.richCharcoal, size: 24.s),
                    ],
                  ),
                ),

                // Image Section with Toggle
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          // Base Image
                          Container(
                            height: 380.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24.s),
                              image: DecorationImage(
                                image: FileImage(File(_currentViewImage)),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          
                          // Image Label Overlay
                          Positioned(
                            top: 20.h,
                            left: 20.w,
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(20.s),
                              ),
                              child: Text(
                                _currentViewImage == widget.frontImagePath ? 'FRONT SIDE' : 'BACK SIDE',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),

                          // Overlays (Simplified for now)
                          if ((widget.analysisResult['spoilagePercentage'] ?? 0.0) > 0.1)
                            Positioned(
                              left: 100.w,
                              bottom: 100.h,
                              child: _buildOverlayRegion(
                                color: AppColors.errorCritical.withValues(alpha: 0.3),
                                borderColor: AppColors.errorCritical,
                                isHatched: true,
                                width: 100.s,
                                height: 100.s,
                              ),
                            ),

                          // Tags Row
                          Positioned(
                            bottom: 20.h,
                            left: 20.w,
                            right: 20.w,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildTag('SPOILED', AppColors.errorCritical, Icons.error),
                                _buildTag('MINOR', AppColors.warningCaution, Icons.warning),
                                _buildTag('HEALTHY', AppColors.successSafe, Icons.check_circle),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildSideToggleButton('Front', widget.frontImagePath),
                          SizedBox(width: 12.w),
                          _buildSideToggleButton('Back', widget.backImagePath),
                        ],
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 20.h),

                // Score Card - Combined
                Container(
                  margin: EdgeInsets.symmetric(horizontal: 20.w),
                  padding: EdgeInsets.all(24.s),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceWhite,
                    borderRadius: BorderRadius.circular(30.s),
                    boxShadow: AppColors.softShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'DETECTED ${widget.analysisResult['foodType'] ?? 'FOOD'}',
                            style: GoogleFonts.inter(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryGreen,
                              letterSpacing: 1.2.w,
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.all(8.s),
                            decoration: const BoxDecoration(
                              color: AppColors.mutedSurface,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.rule, color: AppColors.primaryGreen, size: 24.s),
                          ),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${(((widget.analysisResult['confidence'] ?? 0.0) as double).isNaN ? 0 : ((widget.analysisResult['confidence'] ?? 0.0) * 100)).clamp(0, 100).toInt()}%',
                            style: GoogleFonts.poppins(
                              fontSize: 48.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.richCharcoal,
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Text(
                            'Combined Score',
                            style: GoogleFonts.inter(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.slateGray,
                            ),
                          ),
                        ],
                      ),
                      if (!(widget.analysisResult['isPacked'] ?? false))
                        Text(
                          'Based on Worst Side Strategy (winning side: ${widget.analysisResult['winningSide']})',
                          style: GoogleFonts.inter(
                            fontSize: 11.sp,
                            fontStyle: FontStyle.italic,
                            color: AppColors.slateGray,
                          ),
                        ),
                      const Divider(height: 30),
                      Row(
                        children: [
                          Icon(
                            (widget.analysisResult['isPacked'] ?? false)
                                ? ((widget.analysisResult['detected'] ?? false) ? Icons.verified : Icons.help_outline)
                                : ((widget.analysisResult['isFresh'] ?? false) ? Icons.verified : Icons.warning_amber_rounded),
                            color: (widget.analysisResult['isPacked'] ?? false)
                                ? ((widget.analysisResult['detected'] ?? false) ? AppColors.primaryGreen : AppColors.warningCaution)
                                : ((widget.analysisResult['isFresh'] ?? false) ? AppColors.primaryGreen : AppColors.errorCritical),
                            size: 20.s,
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.analysisResult['safetyStatus'] ?? 'Analysis Result',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.bold,
                                    color: (widget.analysisResult['isPacked'] ?? false)
                                        ? ((widget.analysisResult['detected'] ?? false) ? AppColors.primaryGreen : AppColors.warningCaution)
                                        : ((widget.analysisResult['isFresh'] ?? false) ? AppColors.primaryGreen : AppColors.errorCritical),
                                  ),
                                ),
                                Text(
                                  widget.analysisResult['safetyRecommendation'] ?? '',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.sp,
                                    color: AppColors.slateGray,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 20.h),

                SizedBox(height: 20.h),
                
                if (!(widget.analysisResult['isPacked'] ?? false))
                  _buildSideBreakdown()
                else
                  _buildPackedInfo(),

                SizedBox(height: 20.h),

                // Actions
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          context,
                          label: 'Scan Again',
                          icon: Icons.qr_code_scanner,
                          onTap: () {
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(builder: (_) => const MainMenuScreen()),
                              (route) => false,
                            );
                          },
                        ),
                      ),
                      SizedBox(width: 16.w),
                      Expanded(
                        child: _buildActionButton(
                          context,
                          label: 'Exit',
                          icon: Icons.exit_to_app,
                          onTap: () async {
                            await VoiceService().speak("Goodbye.");
                            SystemNavigator.pop();
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 30.h),
                // Footer Section
                Text(
                  'LISTENING',
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryGreen,
                    letterSpacing: 2.0.w,
                  ),
                ),
                SizedBox(height: 10.h),
                SizedBox(height: 24.h, child: const AudioVisualizer(color: AppColors.primaryGreen)),
                SizedBox(height: 10.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSideToggleButton(String label, String path) {
    bool isActive = _currentViewImage == path;
    return GestureDetector(
      onTap: () => setState(() => _currentViewImage = path),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primaryGreen : Colors.white,
          borderRadius: BorderRadius.circular(20.s),
          border: Border.all(color: AppColors.primaryGreen, width: 2),
          boxShadow: isActive ? [BoxShadow(color: AppColors.primaryGreen.withValues(alpha: 0.3), blurRadius: 8.h)] : null,
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            color: isActive ? Colors.black : AppColors.primaryGreen,
            fontSize: 14.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildSideBreakdown() {
    final moldP = widget.analysisResult['moldPercentage'] ?? 0.0;
    final darkP = widget.analysisResult['darkSpotPercentage'] ?? 0.0;
    final spoilP = widget.analysisResult['spoilagePercentage'] ?? 0.0;

    final moldPercent = ((moldP is double && moldP.isNaN) ? 0 : moldP).clamp(0.0, 100.0).toInt();
    final darkPercent = ((darkP is double && darkP.isNaN) ? 0 : darkP).clamp(0.0, 100.0).toInt();
    final spoilagePercent = ((spoilP is double && spoilP.isNaN) ? 0 : spoilP).clamp(0.0, 100.0).toInt();

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20.w),
      padding: EdgeInsets.all(24.s),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(30.s),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DETAILED METRICS',
            style: GoogleFonts.inter(
              fontSize: 12.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.slateGray,
              letterSpacing: 1.2.w,
            ),
          ),
          SizedBox(height: 24.h),
          _buildSafetyScale(
            'MOLD GROWTH', 
            moldPercent, 
            moldPercent > 10 ? AppColors.errorCritical : (moldPercent > 3 ? AppColors.warningCaution : AppColors.successSafe),
          ),
          SizedBox(height: 16.h),
          _buildSafetyScale(
            'DARK SPOTS', 
            darkPercent, 
            darkPercent > 15 ? AppColors.errorCritical : (darkPercent > 5 ? AppColors.warningCaution : AppColors.successSafe),
          ),
          SizedBox(height: 16.h),
          _buildSafetyScale(
            'OVERALL SPOILAGE', 
            spoilagePercent, 
            spoilagePercent > 20 ? AppColors.errorCritical : (spoilagePercent > 10 ? AppColors.warningCaution : AppColors.successSafe),
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyScale(String title, int percentage, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 12.sp, 
                fontWeight: FontWeight.bold, 
                color: AppColors.richCharcoal,
                letterSpacing: 0.5.w,
              ),
            ),
            Text(
              '$percentage%',
              style: GoogleFonts.poppins(
                fontSize: 12.sp, 
                fontWeight: FontWeight.bold, 
                color: color,
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        Stack(
          children: [
            Container(
              height: 10.h,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.mutedSurface,
                borderRadius: BorderRadius.circular(5.s),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              height: 10.h,
              width: (MediaQuery.of(context).size.width - 88.w) * (percentage / 100).clamp(0, 1),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: 0.6),
                    color,
                  ],
                ),
                borderRadius: BorderRadius.circular(5.s),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOverlayRegion({
    required Color color,
    required Color borderColor,
    bool isHatched = false,
    bool isDotted = false,
    double width = 100,
    double height = 100,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(50.s), // Blob shape
        border: Border.all(color: borderColor, width: 1.5.s),
      ),
      child: isHatched
          ? CustomPaint(painter: HatchPainter(color: borderColor))
          : (isDotted ? CustomPaint(painter: DotPainter(color: borderColor)) : null),
    );
  }

  Widget _buildTag(String label, Color color, IconData icon) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(20.s),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4.s,
            offset: Offset(0, 2.h),
          )
        ],
      ),
      child: Row(
        children: [
          Icon(icon, size: 14.s, color: color),
          SizedBox(width: 6.w),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.richCharcoal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 16.h),
        decoration: BoxDecoration(
          color: AppColors.primaryGreen,
          borderRadius: BorderRadius.circular(30.s),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryGreen.withValues(alpha: 0.4),
              blurRadius: 10.s,
              offset: Offset(0, 4.h),
            )
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.richCharcoal, size: 20.s),
            SizedBox(width: 8.w),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
                color: AppColors.richCharcoal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPackedInfo() {
    final bool detected = widget.analysisResult['detected'] ?? false;
    // Key is 'dateStr' (not 'expiryDate') — matches what ExpiryModelService returns
    final String expiryDate = widget.analysisResult['dateStr'] ?? 'Unknown';
    final bool isFresh = widget.analysisResult['isFresh'] ?? true;
    final int daysRemaining = widget.analysisResult['daysRemaining'] ?? 0;
    final int daysAgo = widget.analysisResult['daysAgo'] ?? 0;
    final String expiryStatus = widget.analysisResult['status'] ?? '';

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20.w),
      padding: EdgeInsets.all(24.s),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(30.s),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EXPIRY DETAILS',
            style: GoogleFonts.inter(
              fontSize: 12.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.slateGray,
              letterSpacing: 1.2.w,
            ),
          ),
          SizedBox(height: 16.h),
          // Detection Status row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Detection Status',
                style: GoogleFonts.inter(fontSize: 14.sp, fontWeight: FontWeight.bold, color: AppColors.richCharcoal),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: detected ? AppColors.primaryGreen.withValues(alpha: 0.1) : AppColors.warningCaution.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10.s),
                ),
                child: Text(
                  detected ? 'DETECTED' : 'NOT FOUND',
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: detected ? AppColors.primaryGreen : AppColors.warningCaution,
                  ),
                ),
              ),
            ],
          ),
          if (detected) ...[
            SizedBox(height: 16.h),
            // Expiry date row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Expiry Date',
                  style: GoogleFonts.inter(fontSize: 14.sp, fontWeight: FontWeight.bold, color: AppColors.richCharcoal),
                ),
                Text(
                  expiryDate,
                  style: GoogleFonts.poppins(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.bold,
                    color: isFresh ? AppColors.primaryGreen : AppColors.errorCritical,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            // Days remaining / days ago row
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: isFresh
                    ? AppColors.primaryGreen.withValues(alpha: 0.08)
                    : AppColors.errorCritical.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12.s),
                border: Border.all(
                  color: isFresh
                      ? AppColors.primaryGreen.withValues(alpha: 0.3)
                      : AppColors.errorCritical.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isFresh ? Icons.timer_outlined : Icons.warning_amber_rounded,
                    color: isFresh ? AppColors.primaryGreen : AppColors.errorCritical,
                    size: 18.s,
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      expiryStatus,
                      style: GoogleFonts.inter(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: isFresh ? AppColors.primaryGreen : AppColors.errorCritical,
                      ),
                    ),
                  ),
                  if (isFresh && daysRemaining > 0)
                    Text(
                      '$daysRemaining days',
                      style: GoogleFonts.poppins(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  if (!isFresh && daysAgo > 0)
                    Text(
                      '$daysAgo days ago',
                      style: GoogleFonts.poppins(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.errorCritical,
                      ),
                    ),
                ],
              ),
            ),
          ],
          SizedBox(height: 16.h),
          Text(
            'Always double-check printed dates for accuracy.',
            style: GoogleFonts.inter(
              fontSize: 11.sp,
              fontStyle: FontStyle.italic,
              color: AppColors.slateGray,
            ),
          ),
        ],
      ),
    );
  }
}

// Simple Painters for patterns
class HatchPainter extends CustomPainter {
  final Color color;
  HatchPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..strokeWidth = 1;
    for (double i = 0; i < size.width + size.height; i += 10) {
      canvas.drawLine(Offset(0, i), Offset(i, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class DotPainter extends CustomPainter {
  final Color color;
  DotPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (double x = 0; x < size.width; x += 6) {
      for (double y = 0; y < size.height; y += 6) {
        canvas.drawPoints(ui.PointMode.points, [Offset(x, y)], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
