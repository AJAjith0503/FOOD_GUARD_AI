import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/user_service.dart';
import '../widgets/audio_visualizer.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import 'scan_screen.dart';
import '../services/voice_service.dart';

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  final UserService _userService = UserService();
  final VoiceService _voiceService = VoiceService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  void initState() {
    super.initState();
    _updateLastActive();
    _startVoiceGuidance();
  }

  Future<void> _startVoiceGuidance() async {
    await Future.delayed(const Duration(milliseconds: 500));
    await _voiceService.initSTT();
    
    bool commandRecognized = false;
    int retries = 0;

    while (!commandRecognized && retries < 3 && mounted) {
      if (retries == 0) {
        await _voiceService.speak("You have two options. Say option one to scan packed food. Say option two to scan fresh food.");
      } else {
        await _voiceService.speak("I didn't catch that. Please say option one for packed food or option two for fresh food.");
      }
      
      String? command = await _voiceService.listen(listenForSeconds: 6);
      if (command != null && command.isNotEmpty) {
        if (_voiceService.isExitCommand(command)) {
          commandRecognized = true;
          await _voiceService.handleExit();
          return;
        }
        
        final lower = command.toLowerCase();
        debugPrint("Main Menu Command Detected: $lower");
        
        if (lower.contains('option one') || 
            lower.contains('option 1') || 
            lower.contains('one') || 
            lower.contains('1') ||
            lower.contains('first') ||
            lower.contains('packed')) {
          commandRecognized = true;
          _navigateToScan('packed');
        } else if (lower.contains('option two') || 
                   lower.contains('option 2') || 
                   lower.contains('two') || 
                   lower.contains('2') ||
                   lower.contains('second') ||
                   lower.contains('fresh')) {
          commandRecognized = true;
          _navigateToScan('fresh');
        }
      }
      
      if (!commandRecognized) {
        retries++;
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  void _navigateToScan(String type) {
    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ScanScreen(scanType: type),
        ),
      );
    }
  }

  void _updateLastActive() {
    final user = _auth.currentUser;
    if (user != null) {
      _userService.updateActivity(user.uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);

    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      body: SafeArea(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 20.0.w, vertical: 10.0.h), 
          child: Column(
            children: [
                // Header Section
                SizedBox(height: 10.h),
                Text(
                  'MAIN MENU',
                  style: GoogleFonts.inter(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5.w,
                    color: AppColors.slateGray,
                  ),
                ),
                SizedBox(height: 5.h),
                Text(
                  'Food Guard AI',
                  style: GoogleFonts.poppins(
                    fontSize: 28.sp,
                    fontWeight: FontWeight.bold,
                    color: AppColors.richCharcoal,
                  ),
                ),
                Text(
                  'Choose an item to scan',
                  style: GoogleFonts.inter(
                    fontSize: 16.sp,
                    color: AppColors.slateGray,
                  ),
                ),
                
                SizedBox(height: 20.h),
                
                // Cards Section
                Expanded(
                  child: Column(
                    children: [
                      // Card 1: Packed Food
                      Expanded(
                        child: _buildScanCard(
                          context: context,
                          title: 'SCAN PACKED FOOD',
                          subtitle: 'For labels and ingredients',
                          option: 'OPTION 1',
                          icon: FontAwesomeIcons.boxOpen,
                          gradientColors: [AppColors.primaryGreen, const Color(0xFF27AE60)],
                        ),
                      ),
                      
                      SizedBox(height: 12.h),
                      
                      // Card 2: Fresh Food
                      Expanded(
                        child: _buildScanCard(
                          context: context,
                          title: 'SCAN FRESH FOOD',
                          subtitle: 'For fruits, veg & freshness',
                          option: 'OPTION 2',
                          icon: FontAwesomeIcons.appleWhole,
                          gradientColors: [AppColors.primaryGreen, const Color(0xFF27AE60)],
                        ),
                      ),
                    ],
                  ),
                ),
                
                SizedBox(height: 20.h),
                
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
    );
  }

  Widget _buildScanCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String option,
    required IconData icon,
    required List<Color> gradientColors,
  }) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ScanScreen(
              scanType: title.contains('PACKED') ? 'packed' : 'fresh',
            ),
          ),
        );
      },
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 5.w, vertical: 5.h),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24.s),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withValues(alpha: 0.3),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Background Circle Decoration
            Positioned(
              right: -20.w,
              top: -20.h,
              child: CircleAvatar(
                radius: 60.s,
                backgroundColor: AppColors.surfaceWhite.withValues(alpha: 0.1),
              ),
            ),
            Positioned(
              left: -20.w,
              bottom: -20.h,
              child: CircleAvatar(
                radius: 50.s,
                backgroundColor: AppColors.surfaceWhite.withValues(alpha: 0.1),
              ),
            ),
            
            // Content
            Center(
              child: Padding(
                padding: EdgeInsets.all(20.s),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Icon Circle
                    Container(
                      padding: EdgeInsets.all(16.s),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceWhite.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: AppColors.surfaceWhite, size: 32.s),
                    ),
                    
                    SizedBox(height: 12.h),
                    
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.surfaceWhite,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 14.sp,
                        color: AppColors.surfaceWhite.withValues(alpha: 0.9),
                      ),
                    ),
                    
                    SizedBox(height: 20.h),
                    
                    // Button
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 10.h),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(30.s),
                      ),
                      child: Text(
                        option,
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                          color: AppColors.deepTrustGreen,
                          letterSpacing: 1.0.w,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
