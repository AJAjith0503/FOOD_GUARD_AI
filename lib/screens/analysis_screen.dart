import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/user_service.dart';
import '../widgets/audio_visualizer.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import 'result_screen.dart';
import '../services/voice_service.dart';
import '../services/model_service.dart';
import 'dart:io';

class AnalysisScreen extends StatefulWidget {
  final String frontImagePath;
  final String backImagePath;
  const AnalysisScreen({
    super.key,
    required this.frontImagePath,
    required this.backImagePath,
  });

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _scanController;
  late Animation<double> _scanAnimation;
  final UserService _userService = UserService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  double _loadingProgress = 0.0;
  String _statusMessage = 'Detecting damage...';
  String _currentDisplayImagePath = "";

  @override
  void initState() {
    super.initState();
    _currentDisplayImagePath = widget.frontImagePath;
    _scanController = AnimationController(
       duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat(reverse: true);

    _scanAnimation = Tween<double>(begin: -0.8, end: 0.8).animate(
      CurvedAnimation(parent: _scanController, curve: Curves.easeInOut),
    );

    // Start Analysis Voice
    _startAnalysis();
  }

  Future<void> _startAnalysis() async {
    try {
      final modelService = ModelService();
      
      if (!mounted) return;
      setState(() {
        _loadingProgress = 0.1;
        _statusMessage = 'Preparing image feed...';
      });
      
      await Future.delayed(const Duration(milliseconds: 500));
      await VoiceService().speak("Analyzing food quality. Starting with the front side.");
      
      if (!mounted) return;
      setState(() {
        _loadingProgress = 0.2;
        _statusMessage = 'Inspecting front surface...';
        _currentDisplayImagePath = widget.frontImagePath;
      });

      // 1. Run inference on Front Image
      final frontResult = await modelService.analyzeImage(widget.frontImagePath);

      if (!mounted) return;
      setState(() {
        _loadingProgress = 0.5;
        _statusMessage = 'Inspecting reverse surface...';
        _currentDisplayImagePath = widget.backImagePath;
      });
      await VoiceService().speak("Front inspection complete. Now analyzing the back side.");

      // 2. Run inference on Back Image
      final backResult = await modelService.analyzeImage(widget.backImagePath);

      if (!mounted) return;
      setState(() {
        _loadingProgress = 0.8;
        _statusMessage = 'Calculating freshness index...';
      });
      await VoiceService().speak("Almost done. Combining results for a final verdict.");

      // 3. Combine using Worst Side Strategy
      final finalResult = modelService.combineResults(frontResult, backResult);

      // 4. Update user scan stats
      try {
        final user = _auth.currentUser;
        if (user != null) {
          await _userService.incrementScanCount(user.uid);
        }
      } catch (e) {
        debugPrint("Error updating scan count: $e");
      }

      if (!mounted) return;
      setState(() {
        _loadingProgress = 1.0;
        _statusMessage = 'Analysis complete!';
      });

      await Future.delayed(const Duration(milliseconds: 500));

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ResultScreen(
              analysisResult: finalResult,
              frontImagePath: widget.frontImagePath,
              backImagePath: widget.backImagePath,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint("Critical Analysis Error: $e");
      if (mounted) {
        setState(() {
          _statusMessage = 'Analysis failed';
        });
        await VoiceService().speak("An error occurred during analysis. Returning to main menu.");
        if (mounted) Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);

    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      body: SafeArea(
        child: SingleChildScrollView(
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                // Header
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Analyzing Food...',
                        style: GoogleFonts.poppins(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                          color: AppColors.richCharcoal,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.inter(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
                            color: AppColors.slateGray,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    
                SizedBox(height: 20.h),
    
                // Circular Scanner
                SizedBox(
                  height: 350.h,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Outer Rings
                      Container(
                        width: 320.s,
                        height: 320.s,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.1), width: 1),
                        ),
                      ),
                      Container(
                        width: 280.s,
                        height: 280.s,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.3), width: 2),
                        ),
                      ),
                      
                      // Central Image (Apple Placeholder) with ClipOval
                      Container(
                        width: 240.s,
                        height: 240.s,
                        decoration: BoxDecoration(
                           shape: BoxShape.circle,
                           boxShadow: [
                             BoxShadow(
                               color: Colors.black.withValues(alpha: 0.2),
                               blurRadius: 20.s,
                               offset: Offset(0, 10.h),
                             )
                           ]
                        ),
                        child: ClipOval(
                          child: Image.file(
                            File(_currentDisplayImagePath),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Container(color: Colors.grey.shade300, child: Icon(Icons.image, size: 50.s, color: Colors.grey)),
                          ),
                        ),
                      ),

                  // Scanning Line Animation
                  AnimatedBuilder(
                    animation: _scanAnimation,
                    builder: (context, child) {
                      return Positioned(
                        top: 155.h + (120.h * _scanAnimation.value), 
                        child: Container(
                          width: 240.s,
                          height: 4.h,
                          decoration: BoxDecoration(
                            color: AppColors.primaryGreen,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryGreen.withValues(alpha: 0.8),
                                blurRadius: 10.s,
                                spreadRadius: 2.s,
                              )
                            ]
                          ),
                        ),
                      );
                    },
                  ),

                  // Floating Grid Icons
                   Positioned(
                    left: 20,
                    bottom: 100,
                    child: _buildGridIcon(),
                  ),
                  Positioned(
                    right: 20,
                    top: 100,
                    child: _buildGridIcon(),
                  ),
                ],
              ),
            ),

                // Status Section
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 30.w),
                  child: Column(
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          _statusMessage,
                          key: ValueKey<String>(_statusMessage),
                          style: GoogleFonts.poppins(
                            fontSize: 24.sp,
                            fontWeight: FontWeight.bold,
                            color: AppColors.richCharcoal,
                          ),
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        'AI is currently inspecting the food\nsurface via camera feed.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 14.sp,
                          color: AppColors.slateGray,
                          height: 1.5,
                        ),
                      ),
                      
                      SizedBox(height: 40.h),
    
                      // Progress Bar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'PROCESSING',
                            style: GoogleFonts.inter(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.slateGray,
                              letterSpacing: 1.5.w,
                            ),
                          ),
                          Text(
                            '${(_loadingProgress * 100).toInt()}%',
                            style: GoogleFonts.inter(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      Container(
                        height: 12.h,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.mutedSurface,
                          borderRadius: BorderRadius.circular(6.s),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return Stack(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 500),
                                  curve: Curves.easeInOut,
                                  height: 12.h,
                                  width: constraints.maxWidth * _loadingProgress,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [AppColors.primaryGreen, Color(0xFF27AE60)],
                                    ),
                                    borderRadius: BorderRadius.circular(6.s),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.primaryGreen.withValues(alpha: 0.4),
                                        blurRadius: 10.s,
                                        offset: Offset(0, 4.h),
                                      )
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
            
                SizedBox(height: 40.h),
    
                // Footer
                 Column(
                    children: [
                       Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                             Container(width: 8.s, height: 8.s, decoration: const BoxDecoration(color: AppColors.primaryGreen, shape: BoxShape.circle)),
                             SizedBox(width: 8.w),
                             Text(
                                'VOICE GUIDANCE ACTIVE',
                                style: GoogleFonts.inter(
                                   fontSize: 10.sp,
                                   fontWeight: FontWeight.bold,
                                   color: AppColors.slateGray,
                                   letterSpacing: 1.5.w,
                                ),
                             )
                          ],
                       ),
                       SizedBox(height: 10.h),
                       Text(
                          'LISTENING',
                           style: GoogleFonts.inter(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              color: AppColors.richCharcoal,
                              letterSpacing: 1.5.w,
                           ),
                       ),
                       SizedBox(height: 10.h),
                       SizedBox(height: 40.h, child: const AudioVisualizer(color: AppColors.primaryGreen)),
                       SizedBox(height: 20.h),
                    ],
                 )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridIcon() {
    return Container(
      width: 48.s,
      height: 48.s,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryGreen.withValues(alpha: 0.2),
            blurRadius: 15.s,
            offset: Offset(0, 8.h),
          ),
        ],
      ),
      child: Icon(Icons.grid_on, color: AppColors.primaryGreen, size: 20.s),
    );
  }
}
