import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/splash_screen.dart';
import 'theme/app_colors.dart';
import 'services/voice_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Enable immersive sticky mode for full screen
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: VoiceService().silenceTalkBack,
      builder: (context, silence, child) {
        return ExcludeSemantics(
          excluding: silence,
          child: MaterialApp(
            title: 'Food Guard AI',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: AppColors.primaryGreen,
                primary: AppColors.primaryGreen,
                surface: AppColors.surfaceWhite,
              ),
              scaffoldBackgroundColor: AppColors.secondaryMint,
              useMaterial3: true,
              fontFamily: 'Inter',
            ),
            home: const SplashScreen(),
          ),
        );
      },
    );
  }
}
