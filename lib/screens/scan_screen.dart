import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'analysis_screen.dart';
import 'result_screen.dart';
import '../widgets/audio_visualizer.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';
import '../services/voice_service.dart';
import '../services/expiry_model_service.dart';

class ScanScreen extends StatefulWidget {
  final String scanType; // 'packed' or 'fresh'

  const ScanScreen({super.key, required this.scanType});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  AnimationController? _animationController;
  Animation<double>? _laserAnimation;
  Animation<double>? _glowAnimation;
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  int _imagesCaptured = 0; // 0 = None, 1 = Front, 2 = Back (Complete)
  String? _frontImagePath;
  String? _backImagePath;
  final VoiceService _voiceService = VoiceService();
  final ExpiryModelService _expiryService = ExpiryModelService();
  bool _isAnalyzing = false;
  bool _expiryDetected = false;
  int _framesSinceLastGuidance = 0;
  DateTime? _scanStartTime;
  bool _hasPromptedToFlip = false;
  bool _hasPromptedToFocus = false;
  String _currentOcrText = "";

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _initializeAndStart();
  }

  void _setupAnimations() {
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _laserAnimation = Tween<double>(begin: -1.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController!, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _animationController!, curve: Curves.easeInOut),
    );

    _animationController!.repeat(reverse: true);
  }

  Future<void> _initializeAndStart() async {
    await _initializeCamera();
    _startScanGuidance();
  }

  Future<void> _startScanGuidance() async {
    if (widget.scanType == 'packed') {
      await _voiceService.speak("Hold the packed food in front of the camera. I will automatically detect the expiry date.");
      _scanStartTime = DateTime.now();
      await _startLivePackedScan();
    } else {
      await _voiceService.speak("Camera is open. Please place the food item in front of the camera. You can say 'Capture' to take a photo.");
      
      // Voice-triggered capture loop
      while (_imagesCaptured < 2 && context.mounted) {
        String? command = await _voiceService.listen(listenForSeconds: 8);
        if (command != null && command.isNotEmpty) {
          if (_voiceService.isExitCommand(command)) {
            await _voiceService.handleExit();
            return;
          }
          final lower = command.toLowerCase();
          if (lower.contains('capture') || lower.contains('photo') || lower.contains('take') || lower.contains('click')) {
            await _handleCapture();
          }
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  Future<void> _handleCapture() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (!context.mounted || _controller == null) return;
    
    try {
      final XFile image = await _controller!.takePicture();
      
      setState(() {
        _imagesCaptured++;
        if (_imagesCaptured == 1) {
          _frontImagePath = image.path;
        } else {
          _backImagePath = image.path;
        }
      });

      if (_imagesCaptured == 1) {
        await _voiceService.speak("Front photo captured.");
        await _voiceService.speak("Please flip the food item for the back side.");
        
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Front Captured! Please flip the food item.'),
            backgroundColor: AppColors.primaryGreen,
            duration: Duration(seconds: 2),
          ),
        );
      } else if (_imagesCaptured >= 2) {
        // Fresh food scan complete
        await _voiceService.speak("Back photo captured.");
        if (mounted) {
          navigator.pushReplacement(
            MaterialPageRoute(
              builder: (_) => AnalysisScreen(
                frontImagePath: _frontImagePath!,
                backImagePath: _backImagePath!,
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("Error taking picture: $e");
      messenger.showSnackBar(
        SnackBar(content: Text('Error capturing image: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _initializeCamera() async {
    _cameras = await availableCameras();
    if (!context.mounted) return;
    if (_cameras != null && _cameras!.isNotEmpty) {
      _controller = CameraController(
        _cameras![0],
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _controller!.initialize();
      if (!mounted) return;

      setState(() {
        _isCameraInitialized = true;
      });
    }
  }

  Future<void> _startLivePackedScan() async {
    if (_controller == null || !_controller!.value.isInitialized) return;

    _controller!.startImageStream((CameraImage image) async {
      if (_isAnalyzing || _expiryDetected || !mounted) return;

      _framesSinceLastGuidance++;
      
      // Throttle: Analyze every ~10 frames or so (adjust based on performance)
      if (_framesSinceLastGuidance % 15 != 0) return;

      _isAnalyzing = true;
      try {
        final img.Image? frame = _convertCameraImage(image);
        if (frame == null) return;
        
        // Rotate image if needed (ML Kit expectations)
        final sensorOrientation = _controller!.description.sensorOrientation;
        img.Image processedFrame = frame;
        if (sensorOrientation == 90) {
          processedFrame = img.copyRotate(frame, angle: 90);
        } else if (sensorOrientation == 270) {
          processedFrame = img.copyRotate(frame, angle: 270);
        } else if (sensorOrientation == 180) {
          processedFrame = img.copyRotate(frame, angle: 180);
        }
        
        final result = await _expiryService.analyzeExpiryLive(
          processedFrame, 
        );

        if (result['detected'] == true) {
          _expiryDetected = true;
          await _controller!.stopImageStream();
          await _voiceService.speak("Expiry date detected. Analyzing results.");
          _navigateToResults(result);
        } else {
          if (mounted) {
            setState(() {
              _currentOcrText = result['rawText'] ?? "";
            });
          }
          // Check if we should prompt to flip
          if (_scanStartTime != null && !_hasPromptedToFlip) {
            final duration = DateTime.now().difference(_scanStartTime!).inSeconds;
            if (duration > 10) {
              _hasPromptedToFlip = true;
              await _voiceService.speak("No expiry date found on this side. Please flip the packed item to the other side.");
              // Reset timer to give the user time on the other side
              _scanStartTime = DateTime.now();
            }
          }

          // Focus Hint: If detection still fails after flip (or after more time)
          if (_scanStartTime != null && !_hasPromptedToFocus) {
            final duration = DateTime.now().difference(_scanStartTime!).inSeconds;
            if (duration > 20) {
              _hasPromptedToFocus = true;
              await _voiceService.speak("Having trouble reading the date. Please ensure the label is steady and well-lit.");
            }
          }
          
          // Background Exit Listener for Packed Scan
          // We check for exit command every few analysis cycles since this is a live stream
          if (_framesSinceLastGuidance % 60 == 0) {
             String? command = await _voiceService.listen(listenForSeconds: 2);
             if (_voiceService.isExitCommand(command)) {
                await _voiceService.handleExit();
                return;
             }
          }
        }
      } catch (e) {
        debugPrint("Live analysis error: $e");
      } finally {
        _isAnalyzing = false;
      }
    });
  }

  /// Converts a CameraImage to an img.Image (from the 'image' package).
  /// Handles YUV420 (Android) and BGRA8888 (iOS).
  img.Image? _convertCameraImage(CameraImage image) {
    try {
      final int width = image.width;
      final int height = image.height;

      if (image.format.group == ImageFormatGroup.yuv420) {
        // YUV420 conversion logic (simplified for performance)
        final int uvRowStride = image.planes[1].bytesPerRow;
        final int uvPixelStride = image.planes[1].bytesPerPixel!;
        
        final imgImage = img.Image(width: width, height: height);
        
        for (int y = 0; y < height; y++) {
          for (int x = 0; x < width; x++) {
            final int uvIndex = uvPixelStride * (x / 2).floor() + uvRowStride * (y / 2).floor();
            final int index = y * width + x;

            final yp = image.planes[0].bytes[index];
            final up = image.planes[1].bytes[uvIndex];
            final vp = image.planes[2].bytes[uvIndex];

            // Convert YUV to RGB
            int r = (yp + 1.402 * (vp - 128)).round().clamp(0, 255);
            int g = (yp - 0.344136 * (up - 128) - 0.714136 * (vp - 128)).round().clamp(0, 255);
            int b = (yp + 1.772 * (up - 128)).round().clamp(0, 255);

            imgImage.setPixel(x, y, img.ColorRgb8(r, g, b));
          }
        }
        return imgImage;
      } else if (image.format.group == ImageFormatGroup.bgra8888) {
        // BGRA8888 (iOS)
        return img.Image.fromBytes(
          width: width,
          height: height,
          bytes: image.planes[0].bytes.buffer,
          numChannels: 4,
        );
      }
    } catch (e) {
      debugPrint("Conversion error: $e");
    }
    return null;
  }

  void _navigateToResults(Map<String, dynamic> expiryResult) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          analysisResult: {
            ...expiryResult,
            'isPacked': true,
            'foodType': 'PACKED ITEM',
            'frontScore': 1.0, 
            'backScore': expiryResult['confidence'] ?? 0.0,
            'safetyStatus': expiryResult['status'] ?? 'Checked',
            'safetyRecommendation': expiryResult['detected'] 
                ? 'Expiry date found. Please verify the date visually.' 
                : 'No clear expiry date detected. Use caution.',
            'moldPercentage': 0.0,
            'darkSpotPercentage': 0.0,
            'spoilagePercentage': 0.0,
            'winningSide': 'Live Detect',
          },
          frontImagePath: "", // Live stream doesn't have a specific path yet, maybe capture one frame?
          backImagePath: "",
        ),
      ),
    );
  }

  @override
  void dispose() {
    _animationController?.dispose();
    if (_controller?.value.isStreamingImages ?? false) {
      _controller?.stopImageStream();
    }
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ResponsiveHelper.init(context);

    if (!_isCameraInitialized || _controller == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppColors.primaryGreen)),
      );
    }

    final isPacked = widget.scanType == 'packed';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Camera Preview
          Center(
            child: CameraPreview(_controller!),
          ),

          // 2. Conditional Overlays based on scan type
          if (isPacked) _buildPackedFoodUI(context) else _buildFreshFoodUI(context),
        ],
      ),
    );
  }

  // UI for Packed Food Scanning
  Widget _buildPackedFoodUI(BuildContext context) {
    double frameSize = ResponsiveHelper.screenWidth * 0.75;
    
    return Stack(
      children: [
        // 1. Top Bar Buttons
        SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCircularIconButton(
                  icon: Icons.arrow_back,
                  onTap: () => Navigator.of(context).pop(),
                ),
                _buildCircularIconButton(
                  icon: Icons.flash_off,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),

        // 2. Center Status Pill
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: EdgeInsets.only(top: 70.h),
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
              width: ResponsiveHelper.screenWidth * 0.85,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(40.s),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Row(
                children: [
                   Icon(Icons.center_focus_weak, color: AppColors.primaryGreen, size: 24.s),
                   SizedBox(width: 12.w),
                   Expanded(
                     child: Text(
                        'Position of the packed item is not clear',
                        style: GoogleFonts.inter(
                          color: AppColors.surfaceWhite,
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                   ),
                ],
              ),
            ),
          ),
        ),

        // 3. Central Scanning Frame
        Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The Frame Outline
              Container(
                width: frameSize,
                height: frameSize * 1.15,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.surfaceWhite.withValues(alpha: 0.2), width: 1),
                  borderRadius: BorderRadius.circular(30.s),
                ),
              ),

              // Green Corners with Pulsating Glow
              AnimatedBuilder(
                animation: _glowAnimation!,
                builder: (context, child) {
                  return Opacity(
                    opacity: _glowAnimation!.value,
                    child: _buildLargeGreenCorners(width: frameSize, height: frameSize * 1.15),
                  );
                },
              ),

              // Animated Laser Line
              AnimatedBuilder(
                animation: _laserAnimation!,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(0, _laserAnimation!.value * (frameSize * 1.15 / 2 - 10)),
                    child: SizedBox(
                      width: frameSize * 0.9,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            height: 2.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryGreen.withValues(alpha: 0.5),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.primaryGreen.withValues(alpha: 0.1),
                                  AppColors.primaryGreen,
                                  AppColors.primaryGreen.withValues(alpha: 0.1),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            width: 8.s,
                            height: 8.s,
                            decoration: BoxDecoration(
                              color: AppColors.primaryGreen,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryGreen,
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // OCR Feedback Overlay with Pulsating Header
        if (widget.scanType == 'packed' && _currentOcrText.isNotEmpty)
          Positioned(
            top: 150.h,
            left: 40.w,
            right: 40.w,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(15.s),
                border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.4)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedBuilder(
                    animation: _glowAnimation!,
                    builder: (context, child) {
                      return Row(
                        children: [
                          Container(
                            width: 8.s,
                            height: 8.s,
                            decoration: BoxDecoration(
                              color: AppColors.primaryGreen.withValues(alpha: _glowAnimation!.value),
                              shape: BoxShape.circle,
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Text(
                            'ANALYZING TEXT...',
                            style: GoogleFonts.inter(
                              color: AppColors.primaryGreen.withValues(alpha: _glowAnimation!.value),
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    _currentOcrText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 12.sp,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 4. Bottom Section (Listening & Shutter)
        Positioned(
          left: 0,
          right: 0,
          bottom: 50.h,
          child: Column(
            children: [
              SizedBox(
                width: 60.w,
                height: 30.h,
                child: const AudioVisualizer(color: AppColors.primaryGreen),
              ),
              SizedBox(height: 12.h),
              Text(
                'LISTENING',
                style: GoogleFonts.inter(
                  color: AppColors.surfaceWhite,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0.w,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCircularIconButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 50.s,
        height: 50.s,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: AppColors.surfaceWhite, size: 24.s),
      ),
    );
  }

  Widget _buildLargeGreenCorners({required double width, required double height}) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          _buildThickCorner(top: true, left: true),
          _buildThickCorner(top: true, right: true),
          _buildThickCorner(bottom: true, left: true),
          _buildThickCorner(bottom: true, right: true),
        ],
      ),
    );
  }

  Widget _buildThickCorner({bool top = false, bool bottom = false, bool left = false, bool right = false}) {
    return Positioned(
      top: top ? -2 : null,
      bottom: bottom ? -2 : null,
      left: left ? -2 : null,
      right: right ? -2 : null,
      child: Container(
        width: 60.s,
        height: 60.s,
        decoration: BoxDecoration(
          border: Border(
            top: top ? const BorderSide(color: AppColors.primaryGreen, width: 6) : BorderSide.none,
            bottom: bottom ? const BorderSide(color: AppColors.primaryGreen, width: 6) : BorderSide.none,
            left: left ? const BorderSide(color: AppColors.primaryGreen, width: 6) : BorderSide.none,
            right: right ? const BorderSide(color: AppColors.primaryGreen, width: 6) : BorderSide.none,
          ),
          borderRadius: BorderRadius.only(
            topLeft: top && left ? const Radius.circular(40) : Radius.zero,
            topRight: top && right ? const Radius.circular(40) : Radius.zero,
            bottomLeft: bottom && left ? const Radius.circular(40) : Radius.zero,
            bottomRight: bottom && right ? const Radius.circular(40) : Radius.zero,
          ),
        ),
      ),
    );
  }

  // UI for Fresh Food Scanning
  Widget _buildFreshFoodUI(BuildContext context) {
    double frameSize = ResponsiveHelper.screenWidth * 0.75;

    return SafeArea(
      child: Column(
        children: [
          // --- Top Header ---
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCircleButton(
                  icon: Icons.close,
                  onTap: () => Navigator.of(context).pop(),
                ),
                
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20.s),
                  ),
                  child: Text(
                    'FRESHNESS SCAN',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2.w,
                    ),
                  ),
                ),
                
                _buildCircleButton(
                  icon: FontAwesomeIcons.question,
                  size: 18.s,
                  onTap: () {},
                ),
              ],
            ),
          ),

          SizedBox(height: 10.h),

          // Voice Guidance Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: AppColors.primaryGreen,
              borderRadius: BorderRadius.circular(20.s),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(FontAwesomeIcons.chartSimple, color: Colors.black, size: 14.s),
                SizedBox(width: 8.w),
                Text(
                  'Voice Guidance Active',
                  style: GoogleFonts.inter(
                    color: AppColors.richCharcoal,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // --- Center Scan Frame ---
          Center(
            child: SizedBox(
              width: frameSize,
              height: frameSize,
              child: Stack(
                children: [
                  _buildCorner(top: true, left: true),
                  _buildCorner(top: true, right: true),
                  _buildCorner(bottom: true, left: true),
                  _buildCorner(bottom: true, right: true),
                ],
              ),
            ),
          ),

          const Spacer(),

          // --- Bottom Info Card ---
          Container(
            margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
            padding: EdgeInsets.all(16.s),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24.s),
            ),
            child: Row(
              children: [
                Container(
                  width: 48.s,
                  height: 48.s,
                  decoration: const BoxDecoration(
                    color: AppColors.mutedSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(FontAwesomeIcons.rotate, color: AppColors.primaryGreen, size: 20.s),
                ),
                SizedBox(width: 16.w),
                
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _imagesCaptured == 0 ? 'Position food' : 'Flip the food item',
                            style: GoogleFonts.poppins(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            'STEP\n${_imagesCaptured + 1}/2',
                            textAlign: TextAlign.right,
                            style: GoogleFonts.inter(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        _imagesCaptured == 0 ? 'Show the front side' : 'Show the bottom side',
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          color: AppColors.deepTrustGreen,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                
                SizedBox(width: 8.w),
                const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
              ],
            ),
          ),

          SizedBox(height: 20.h),

          // --- Bottom Controls ---
          Padding(
            padding: EdgeInsets.only(bottom: 30.h, left: 30.w, right: 30.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildGlassButton(icon: FontAwesomeIcons.image),
                
                  GestureDetector(
                    onTap: () => _handleCapture(),
                  child: Container(
                    width: 72.s,
                    height: 72.s,
                    padding: EdgeInsets.all(4.s),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: AppColors.primaryGreen,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.camera_alt, color: AppColors.richCharcoal, size: 30.s),
                    ),
                  ),
                ),
                
                _buildGlassButton(icon: FontAwesomeIcons.bolt),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircleButton({required IconData icon, required VoidCallback onTap, double size = 20}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40.s,
        height: 40.s,
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: size.s),
      ),
    );
  }

  Widget _buildGlassButton({required IconData icon}) {
    return Container(
      width: 48.s,
      height: 48.s,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Icon(icon, color: Colors.white, size: 20.s),
    );
  }

  Widget _buildCorner({bool top = false, bool bottom = false, bool left = false, bool right = false}) {
    return Positioned(
      top: top ? 0 : null,
      bottom: bottom ? 0 : null,
      left: left ? 0 : null,
      right: right ? 0 : null,
      child: Container(
        width: 40.s,
        height: 40.s,
        decoration: BoxDecoration(
          border: Border(
            top: top ? const BorderSide(color: AppColors.primaryGreen, width: 4) : BorderSide.none,
            bottom: bottom ? const BorderSide(color: AppColors.primaryGreen, width: 4) : BorderSide.none,
            left: left ? const BorderSide(color: AppColors.primaryGreen, width: 4) : BorderSide.none,
            right: right ? const BorderSide(color: AppColors.primaryGreen, width: 4) : BorderSide.none,
          ),
          borderRadius: BorderRadius.only(
            topLeft: top && left ? const Radius.circular(20) : Radius.zero,
            topRight: top && right ? const Radius.circular(20) : Radius.zero,
            bottomLeft: bottom && left ? const Radius.circular(20) : Radius.zero,
            bottomRight: bottom && right ? const Radius.circular(20) : Radius.zero,
          ),
        ),
      ),
    );
  }
}
