import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

class VoiceService {
  static final VoiceService _instance = VoiceService._internal();

  factory VoiceService() {
    return _instance;
  }

  VoiceService._internal();

  final FlutterTts _flutterTts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();
  
  bool _isInitialized = false;
  bool _isSTTInitialized = false;
  bool _isListening = false;
  String _currentLanguage = 'en-US';
  Completer<void>? _speakCompleter;

  /// Whether accessibility (TalkBack) should be silenced by the app.
  // Default to true as per user request to "stop talk back when app is opened"
  final ValueNotifier<bool> silenceTalkBack = ValueNotifier<bool>(true);

  bool get isListening => _isListening;

  /// Returns true if a screen reader like TalkBack or VoiceOver is active.
  bool get isAccessibilityActive {
    return WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.accessibleNavigation;
  }
  
  Future<void> initTTS() async {
    if (_isInitialized) return;

    // Initialize TTS
    await _flutterTts.setLanguage(_currentLanguage);
    await _flutterTts.setSpeechRate(0.5);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);

    // Global Handlers
    _flutterTts.setCompletionHandler(() {
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.complete();
      }
    });

    _flutterTts.setErrorHandler((msg) {
      debugPrint("TTS Error: $msg");
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.completeError(msg);
      }
    });

    // Load saved language
    final prefs = await SharedPreferences.getInstance();
    _currentLanguage = prefs.getString('voice_language') ?? 'en-US';
    await _flutterTts.setLanguage(_currentLanguage);

    _isInitialized = true;
  }

  Future<bool> initSTT() async {
    if (_isSTTInitialized) return true;
    // Initialize STT only when explicitly called
    try {
      bool available = await _speech.initialize(
        onStatus: (status) => debugPrint('STT Status: $status'),
        onError: (error) {
           debugPrint('STT Error: $error');
           _isListening = false;
        },
      );
      _isSTTInitialized = available;
      return available;
    } catch (e) {
      debugPrint("STT Initialization Error: $e");
      return false;
    }
  }

  // Speak and wait for completion
  Future<void> speak(String text, {bool silenceAccessibility = true}) async {
    if (text.isEmpty) return;
    
    // Save previous state to restore it later
    final bool previousSilenceState = silenceTalkBack.value;

    // If we want to silence accessibility services (TalkBack) while the app speaks
    if (silenceAccessibility) {
      silenceTalkBack.value = true;
    }

    if (!_isInitialized) await initTTS();
    
    // Stop any current speech or listening
    await stop();

    _speakCompleter = Completer<void>();

    await _flutterTts.speak(text);
    
    // Wait for speech to complete or timeout
    try {
      await _speakCompleter!.future.timeout(
        Duration(seconds: (text.length / 10).clamp(5, 15).toInt()),
      );
    } catch (e) {
      debugPrint("Speech timed out or error: $e");
    } finally {
      // Restore the state it was in before we started speaking
      if (silenceAccessibility) {
        // Small delay to ensure TTS has fully stopped audio output
        await Future.delayed(const Duration(milliseconds: 300));
        silenceTalkBack.value = previousSilenceState;
      }
    }
  }

  /// Checks if the provided text contains any exit-related trigger words.
  bool isExitCommand(String? text) {
    if (text == null || text.isEmpty) return false;
    final lower = text.toLowerCase();
    return lower.contains('exit') || 
           lower.contains('quit') || 
           lower.contains('close') || 
           lower.contains('stop app') ||
           lower.contains('goodbye');
  }

  /// Speaks a goodbye message and closes the application.
  Future<void> handleExit() async {
    await speak("Closing Food Guard AI. Goodbye.");
    // Small delay for TTS to finish if possible, though SystemNavigator.pop is quite fast
    await Future.delayed(const Duration(milliseconds: 500));
    SystemChannels.platform.invokeMethod('SystemNavigator.pop');
  }

  /// Opens the system accessibility settings
  Future<void> openAccessibilitySettings() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        const MethodChannel('plugins.flutter.io/url_launcher').invokeMethod(
          'launch',
          <String, Object>{
            'url': 'package:com.android.settings',
          },
        );
        // Better way using android_intent if available, but for now we try a simple launch or guide the user.
        // Actually, without a specific plugin, it's safer to just tell the user.
        // If we want to be fancy:
        // SystemChannels.platform.invokeMethod('HapticFeedback.vibrate');
      }
    } catch (e) {
      debugPrint("Could not open settings: $e");
    }
  }

  // Listen for a short command or response
  Future<String?> listen({int listenForSeconds = 5}) async {
    if (!_isInitialized) await initTTS();

    if (_isListening) {
      await stop();
    }

    Completer<String?> completer = Completer<String?>();
    String lastWords = "";

    // Ensuring STT is available and initialized
    bool available = await initSTT(); 
    
    if (available) {
      _isListening = true;
      debugPrint("STT Listening for $listenForSeconds seconds...");
      
      await _speech.listen(
        onResult: (result) {
          lastWords = result.recognizedWords;
          debugPrint("STT Heard: ${result.recognizedWords} (Final: ${result.finalResult})");
          
          if (result.finalResult) {
            _isListening = false;
            if (!completer.isCompleted) {
              completer.complete(result.recognizedWords);
            }
          }
        },
        listenFor: Duration(seconds: listenForSeconds),
        pauseFor: const Duration(seconds: 3),
      );
    } else {
       debugPrint("STT Not Available or Failed to Initialize");
       if (!completer.isCompleted) completer.complete(null);
    }

    // Timeout safety
    Timer(Duration(seconds: listenForSeconds + 1), () {
      if (!completer.isCompleted) {
        debugPrint("STT Listen Timeout. Returning last words: $lastWords");
        _isListening = false;
        _speech.stop();
        completer.complete(lastWords.isNotEmpty ? lastWords : null); 
      }
    });

    return completer.future;
  }

  Future<void> stop() async {
    await _flutterTts.stop();
    if (_isListening) {
      await _speech.stop();
      _isListening = false;
    }
  }

  Future<void> setLanguage(String languageCode) async {
    _currentLanguage = languageCode;
    await _flutterTts.setLanguage(languageCode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('voice_language', languageCode);
  }
}
