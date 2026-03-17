import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'voice_account_screen.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import '../services/voice_service.dart';

class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  final VoiceService _voiceService = VoiceService();
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    // Enable TalkBack for this critical setup screen
    // VoiceService().silenceTalkBack.value = false;
    // _voiceService.speak("TalkBack activated for permission setup.");
    _handlePermissionsFlow();
  }

  @override
  void dispose() {
    // Restore Silence once leaving the permission flow
    // VoiceService().silenceTalkBack.value = true;
    // _voiceService.speak("TalkBack deactivated.");
    super.dispose();
  }

  Future<void> _handlePermissionsFlow() async {
    final navigator = Navigator.of(context);
    await Future.delayed(const Duration(milliseconds: 500));
    if (!context.mounted) return;

    // 1. Microphone Permission
    bool micGranted = false;
    while (!micGranted && context.mounted) {
      await _voiceService.speak("To guide you using voice, microphone access is required. Please 'allow' to continue.");
      if (!context.mounted) return;
      final micStatus = await Permission.microphone.request();
      if (!context.mounted) return;
            if (micStatus.isGranted) {
        micGranted = true;
        await _voiceService.speak("Microphone access granted. Thank you.");
      } else {
        // await _voiceService.speak("Microphone access is required for this app to work. Please allow microphone access to continue.");
        // Short delay before repeating to not overwhelm the user
        await Future.delayed(const Duration(seconds: 1));
        if (!context.mounted) return;
      }
    }

    if (!context.mounted) return;

    // 2. Camera Permission
    bool cameraGranted = false;
    while (!cameraGranted && context.mounted) {
      await _voiceService.speak("Camera access is required to scan food items. Please 'allow' to continue.");
      if (!context.mounted) return;
      final cameraStatus = await Permission.camera.request();
      if (!context.mounted) return;
      
      if (cameraStatus.isGranted) {
        cameraGranted = true;
        await _voiceService.speak("Camera access granted. You can now scan food items.");
      } else {
        await _voiceService.speak("Camera access is required to scan food items. Please allow camera access to continue.");
        // Short delay before repeating
        await Future.delayed(const Duration(seconds: 1));
        if (!context.mounted) return;
      }
    }

    // 3. Check final status
    if (micGranted && cameraGranted) {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const VoiceAccountScreen()),
      );
    } else {
      if (context.mounted) {
        setState(() => _hasError = true);
      }
      _startErrorVoiceLoop();
    }
  }

  Future<void> _startErrorVoiceLoop() async {
    while (_hasError && context.mounted) {
      await _voiceService.speak("Permissions are required to continue. Please say 'Try again' to restart or tap the button.");
      String? command = await _voiceService.listen(listenForSeconds: 6);
      if (command != null) {
        if (_voiceService.isExitCommand(command)) {
           await _voiceService.handleExit();
           break;
        }
        if (command.toLowerCase().contains('try again')) {
          if (context.mounted) {
            setState(() => _hasError = false);
          }
          _handlePermissionsFlow();
          break;
        }
      }
      await Future.delayed(const Duration(seconds: 2));
      if (!context.mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);

    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.surfaceWhite, AppColors.secondaryMint],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!_hasError) ...[
                CircularProgressIndicator(
                  color: AppColors.primaryGreen,
                  strokeWidth: 4.s,
                ),
                SizedBox(height: 24.h),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40.w),
                  child: Text(
                    'Waiting for approval...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.richCharcoal,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ] else ...[
                 Padding(
                  padding: EdgeInsets.all(32.s),
                  child: Column(
                    children: [
                      Icon(Icons.error_outline, color: AppColors.errorCritical, size: 48.s),
                      SizedBox(height: 16.h),
                      Text(
                        'Camera and Microphone access are required to continue.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.richCharcoal,
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 32.h),
                      SizedBox(
                        width: double.infinity,
                        height: 48.h,
                        child: ElevatedButton(
                          onPressed: () {
                             setState(() => _hasError = false);
                             _handlePermissionsFlow();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: AppColors.richCharcoal,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24.s),
                            ),
                          ),
                          child: Text(
                            'Try Again',
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              ]
            ],
          ),
        ),
      ),
    );
  }
}
