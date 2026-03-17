import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import 'permission_screen.dart';
import 'main_menu_screen.dart';
import '../services/voice_service.dart';
import '../services/model_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  final VoiceService _voiceService = VoiceService();
  double _loadingProgress = 0.0;
  String _statusMessage = 'INITIALIZING VOICE CORE...';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );
    _controller.forward();

    _startVoiceGuidance();
  }

  Future<void> _startVoiceGuidance() async {
    setState(() {
      _loadingProgress = 0.1;
      _statusMessage = 'INITIALIZING VOICE CORE...';
    });

    // 1. Initialize Voice Service (TTS only for Splash)
    await _voiceService.initTTS();
    await Future.delayed(const Duration(milliseconds: 500)); 

    setState(() {
      _loadingProgress = 0.4;
      _statusMessage = 'LOADING NEURAL ENGINE...';
    });
    // Initialize & Verify Model Service
    final modelService = ModelService();
    await modelService.init();
    final isConnected = await modelService.verifyConnection();
    
    if (!isConnected) {
      debugPrint("SplashScreen: Model connection failed. Proceeding with limited functionality.");
      setState(() => _statusMessage = 'NEURAL ENGINE OFFLINE');
      await Future.delayed(const Duration(seconds: 1));
    } else {
      debugPrint("SplashScreen: Model connection verified successfully.");
    }

    setState(() {
      _loadingProgress = 0.7;
      _statusMessage = 'SYNCHRONIZING CLOUD...';
    });

    // 2. Auth Check
    final user = FirebaseAuth.instance.currentUser;
    String greeting;
    
    if (user != null) {
      greeting = "Welcome back to Food Guard AI.";
    } else {
      greeting = "Welcome to Food Guard AI. This app helps you check food freshness using your camera. Please wait while the app loads.";
    }

    setState(() {
      _loadingProgress = 1.0;
      _statusMessage = 'PREPARING DASHBOARD...';
    });

    // 3. Play Welcome Message & Wait
    final voiceFuture = _voiceService.speak(greeting);
    final minTimeFuture = Future.delayed(const Duration(seconds: 2));

    await Future.wait([voiceFuture, minTimeFuture]);

    // 4. Navigation
    if (mounted) {
      if (user != null) {
        // User already logged in -> Main Menu
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const MainMenuScreen()),
        );
      } else {
        // New User -> Permissions
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const PermissionScreen()),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);
    
    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 4),
                
                // Logo Container
                Container(
                  padding: EdgeInsets.all(40.s),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceWhite,
                    borderRadius: BorderRadius.circular(50.s),
                    boxShadow: AppColors.softShadow,
                  ),
                  child: SizedBox(
                    width: 75.s,
                    height: 75.s,
                    child: Image.asset(
                      'assets/images/app_icon.png',
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.shield,
                        size: 60.s,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ),
                ),
                
                SizedBox(height: 35.h),
                
                // App Title
                Text(
                  'Food Guard AI',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 32.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.richCharcoal,
                    letterSpacing: -0.5,
                  ),
                ),
                
                SizedBox(height: 8.h),
                
                // Subtitle
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Text(
                    'AI-Powered Food Freshness Detection',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColors.slateGray,
                    ),
                  ),
                ),
                
                const Spacer(flex: 3),
                
                // Progress Section
                Column(
                  children: [
                    Container(
                      width: 200.w,
                      height: 5.h,
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10.s),
                      ),
                      child: Stack(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.easeInOut,
                            width: 200.w * _loadingProgress,
                            decoration: BoxDecoration(
                              color: AppColors.primaryGreen,
                              borderRadius: BorderRadius.circular(10.s),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 12.h),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _statusMessage,
                        key: ValueKey<String>(_statusMessage),
                        style: GoogleFonts.inter(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.5.w,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                
                const Spacer(flex: 1),
                
                // Mic Visualizer Section (Static for Splash)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(8, (index) {
                    return Container(
                      margin: EdgeInsets.symmetric(horizontal: 2.w),
                      width: 3.w,
                      height: (index % 3 == 0) ? 14.h : ((index % 2 == 0) ? 10.h : 6.h),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10.s),
                      ),
                    );
                  }),
                ),
                
                SizedBox(height: 12.h),
                
                // Voice Active Pill
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: AppColors.mutedSurface,
                    borderRadius: BorderRadius.circular(25.s),
                    border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.mic,
                        color: AppColors.primaryGreen,
                        size: 16.s,
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        'Voice Active',
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColors.deepTrustGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 40.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
