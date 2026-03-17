import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../widgets/audio_visualizer.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import 'main_menu_screen.dart';
import '../services/voice_service.dart';

class VoiceAccountScreen extends StatefulWidget {
  const VoiceAccountScreen({super.key});

  @override
  State<VoiceAccountScreen> createState() => _VoiceAccountScreenState();
}

class _VoiceAccountScreenState extends State<VoiceAccountScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  // bool _isLoading = false; // Moved to state for dynamic UI update
  final VoiceService _voiceService = VoiceService();
  
  String _selectedLanguage = 'English';
  bool _isLoading = false;
  String _voiceStatus = 'INITIALIZING'; // LISTENING, PROCESSING, SPEAKING

  @override
  void initState() {
    super.initState();
    // Enable TalkBack for Google Sign-in and account setup
    _voiceService.silenceTalkBack.value = false;
    _voiceService.speak("TalkBack activated for account setup.");
    _startVoiceOnboarding();
  }

  Future<void> _startVoiceOnboarding() async {
    // 1. Ask Name
    await Future.delayed(const Duration(seconds: 1)); // Wait for transition
    await _speak("what should we call you");
    
    String? name = await _listenForAnswer();
    if (name != null && name.isNotEmpty) {
      if (context.mounted) {
        setState(() {
          _usernameController.text = name;
        });
      }
    }

    // 2. Ask Language
    await _speak("please say the preferred language");
    String? language = await _listenForAnswer();
    
    if (language != null) {
      _handleLanguageSelection(language);
    }

    // 3. Google Sign In Trigger
    await _speak("please say Connect to sign in using your Google account.");
    _listenForConnectCommand();
  }

  Future<void> _speak(String text) async {
    if (!context.mounted) return;
    setState(() => _voiceStatus = 'SPEAKING');
    await _voiceService.speak(text);
  }

  Future<String?> _listenForAnswer() async {
    if (!context.mounted) return null;
    setState(() => _voiceStatus = 'LISTENING');
    
    String? result = await _voiceService.listen(listenForSeconds: 5);
    
    if (context.mounted) {
       setState(() => _voiceStatus = 'PROCESSING');
    }
    return result;
  }

  Future<void> _listenForConnectCommand() async {
    bool commandRecognized = false;
    int retries = 0;
    
    while (context.mounted) {
      if (retries > 0 && retries < 5) {
        await _speak("I didn't catch that. Say 'Connect' to sign in with Google.");
      } else if (retries >= 5) {
        // If too many failures, stop active listening but keep the door open for manual clicks
        // or a final prompt.
        await _speak("If you're having trouble, you can also tap the Continue with Google button manually.");
        break;
      }
      
      String? command = await _listenForAnswer();
      if (command != null && command.isNotEmpty) {
        final lower = command.toLowerCase();
        if (lower.contains('connect') || 
            lower.contains('login') || 
            lower.contains('sign in') || 
            lower.contains('google')) {
          commandRecognized = true;
          _handleGoogleSignIn();
          break; // Exit the loop as we are signing in
        }
      }
      
      retries++;
      await Future.delayed(const Duration(milliseconds: 500));
    }
    
    if (context.mounted && !commandRecognized) {
      setState(() => _voiceStatus = 'IDLE');
    }
  }

  void _handleLanguageSelection(String spokenLanguage) {
    String lang = 'English';
    String code = 'en-US';

    final lower = spokenLanguage.toLowerCase();
    if (lower.contains('spanish')) {
      lang = 'Spanish';
      code = 'es-ES';
    } else if (lower.contains('french')) {
      lang = 'French';
      code = 'fr-FR';
    } else if (lower.contains('german')) {
      lang = 'German';
      code = 'de-DE';
    }

    setState(() {
      _selectedLanguage = lang;
    });
    
    _voiceService.setLanguage(code);
    _speak("I have set the language to $lang.");
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _voiceService.stop();
    // Restore Silence once account setup is complete
    _voiceService.silenceTalkBack.value = true;
    _voiceService.speak("TalkBack deactivated.");
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isLoading) return; // Prevent multiple simultaneous triggers
    
    setState(() {
      _isLoading = true;
      _voiceStatus = 'PROCESSING';
    });
    
    try {
      // Inform the user (Silenced for Google popup as per request)
      // Stop any ongoing voice service (mic/listening) to ensure silence
      await _voiceService.stop();
      
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        if (context.mounted) {
          setState(() => _isLoading = false);
        }
        return;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential = await _auth.signInWithCredential(credential);
      final User? user = userCredential.user;

      if (user != null) {
        // Update user name if they provided one via voice
        if (_usernameController.text.isNotEmpty) {
           await user.updateDisplayName(_usernameController.text);
        }

        if (!mounted || !context.mounted) return;
        final navigator = Navigator.of(context);
        
        // Final success message
        await _speak("Your account has been created successfully using Google.");

        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainMenuScreen()),
          (route) => false,
        );
      }
    } catch (error) {
      debugPrint('Google Sign-In Error: $error');
      await _speak("There was an error signing in. Please check your connection.");
    } finally {
      if (mounted && context.mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);
    
    final bool isListening = _voiceStatus == 'LISTENING';

    return Scaffold(
      backgroundColor: AppColors.secondaryMint,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.black, size: 24.s),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24.0.w, vertical: 10.0.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 10.h),
                  
                  // Header
                  Text(
                    'Create account with\nvoice',
                    style: GoogleFonts.poppins(
                      fontSize: 32.sp,
                      fontWeight: FontWeight.bold,
                      color: AppColors.richCharcoal,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    'Start your journey to safer food with a simple voice-first setup.',
                    style: GoogleFonts.inter(
                      fontSize: 16.sp,
                      color: AppColors.deepTrustGreen.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                  
                  SizedBox(height: 40.h),
                  
                  // Username Field
                  _buildLabel('Username'),
                  SizedBox(height: 8.h),
                  _buildTextField(
                    controller: _usernameController,
                    hintText: 'What should we call you?',
                    icon: Icons.person,
                  ),
                  
                  SizedBox(height: 32.h),
                  
                  // Language Dropdown
                  _buildLabel('Preferred Audio Language'),
                  SizedBox(height: 8.h),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceWhite,
                            borderRadius: BorderRadius.circular(30.s),
                            border: Border.all(color: Colors.grey.withValues(alpha: 0.15)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedLanguage,
                              icon: Icon(Icons.expand_more, color: AppColors.deepTrustGreen.withValues(alpha: 0.6), size: 24.s),
                              isExpanded: true,
                              items: <String>['English', 'Spanish', 'French', 'German']
                                  .map<DropdownMenuItem<String>>((String value) {
                                return DropdownMenuItem<String>(
                                  value: value,
                                  child: Text(
                                    value,
                                    style: GoogleFonts.inter(
                                      fontSize: 16.sp,
                                      color: AppColors.richCharcoal,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                );
                              }).toList(),
                              onChanged: (String? newValue) {
                                if (newValue != null) {
                                  _handleLanguageSelection(newValue);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 16.w),
                      // Speaker Button
                      GestureDetector(
                         onTap: () => _speak("This is a sample of the $_selectedLanguage voice."),
                         child: Container(
                           width: 56.s,
                           height: 56.s,
                           decoration: BoxDecoration(
                             color: AppColors.surfaceWhite,
                             shape: BoxShape.circle,
                             boxShadow: [
                               BoxShadow(
                                 color: Colors.black.withValues(alpha: 0.05),
                                 blurRadius: 10,
                                 offset: const Offset(0, 4),
                               )
                             ],
                           ),
                           child: Icon(Icons.volume_up, color: const Color(0xFF2ECC71), size: 28.s),
                         ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'Selected language will be used for AI voice feedback.',
                    style: GoogleFonts.inter(
                      fontSize: 12.sp,
                      color: AppColors.deepTrustGreen.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  
                  SizedBox(height: 48.h),

                  // Google Button
                  SizedBox(
                    width: double.infinity,
                    height: 56.h,
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : _handleGoogleSignIn,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                           color: isListening && _voiceStatus != 'SPEAKING' 
                              ? AppColors.primaryGreen 
                              : Colors.grey.withValues(alpha: 0.2), 
                           width: isListening ? 2.0 : 1.5
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30.s),
                        ),
                        backgroundColor: AppColors.surfaceWhite,
                      ),
                      child: _isLoading
                        ? const CircularProgressIndicator(color: AppColors.primaryGreen)
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Image.network(
                                'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_G_Logo.svg/1200px-Google_G_Logo.svg.png',
                                height: 24.s,
                                errorBuilder: (context, error, stackTrace) => Icon(FontAwesomeIcons.google, color: Colors.blue, size: 20.s),
                              ),
                              SizedBox(width: 12.w),
                              Text(
                                isListening ? 'Say "Connect"...' : 'Continue with Google',
                                style: GoogleFonts.poppins(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF2C3E50),
                                ),
                              ),
                            ],
                          ),
                    ),
                  ),
                  
                  SizedBox(height: 100.h),
                  
                  // Footer Visualizer
                  Center(
                    child: Column(
                      children: [
                        Text(
                          _voiceStatus,
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w800,
                            color: isListening ? AppColors.primaryGreen : AppColors.deepTrustGreen.withValues(alpha: 0.7),
                            letterSpacing: 2.0.w,
                          ),
                        ),
                        SizedBox(height: 12.h),
                        SizedBox(
                           height: 30.h, 
                           child: isListening 
                              ? const AudioVisualizer(color: AppColors.primaryGreen)
                              : Container(height: 2, width: 50, color: Colors.grey[300])
                        ),
                      ],
                    ),
                  ),
                  
                  SizedBox(height: 30.h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: 16.sp,
        fontWeight: FontWeight.w700,
        color: AppColors.richCharcoal,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(30.s),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.15)),
      ),
      child: TextField(
        controller: controller,
        style: GoogleFonts.inter(fontSize: 16.sp, color: AppColors.richCharcoal),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.inter(color: AppColors.slateGray.withValues(alpha: 0.5)),
          suffixIcon: Icon(icon, color: AppColors.slateGray.withValues(alpha: 0.5), size: 20.s),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 16.h),
        ),
      ),
    );
  }
}
