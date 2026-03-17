import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ExpiryModelService {
  static final ExpiryModelService _instance = ExpiryModelService._internal();
  factory ExpiryModelService() => _instance;
  ExpiryModelService._internal();

  Interpreter? _interpreter;
  final TextRecognizer _textRecognizer = TextRecognizer();
  bool _isInit = false;

  bool get isLoaded => _interpreter != null;

  static const Map<String, int> _months = {
    'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6,
    'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
  };

  DateTime? _buildDate(int day, int month, int year) {
    try {
      int fullYear = year < 100 ? year + 2000 : year;
      if (fullYear < 2015 || fullYear > 2040) return null;
      if (month < 1 || month > 12) return null;
      
      int maxDay = 31;
      if ([4, 6, 9, 11].contains(month)) {
        maxDay = 30;
      } else if (month == 2) {
        bool isLeap = (fullYear % 4 == 0 && fullYear % 100 != 0) || (fullYear % 400 == 0);
        maxDay = isLeap ? 29 : 28;
      }
      
      int d = day.clamp(1, maxDay);
      return DateTime(fullYear, month, d);
    } catch (e) {
      return null;
    }
  }

  Map<String, dynamic> parseDate(String text) {
    if (text.isEmpty || text.length < 3) {
      return {'detected': false, 'type': 'UNKNOWN'};
    }

    String original = text.toUpperCase().replaceAll('\n', ' ').replaceAll('|', '/').replaceAll('\\', '/');

    bool isExp = ["EXP", "USE BY", "EXPIRY", "USE BEFORE", "VAL"].any((kw) => original.contains(kw));
    bool isBB = ["BEST", "BB", "B.B", "BEFORE", "MFG", "PKD", "PACKED", "MFD"].any((kw) => original.contains(kw));
    String dateType = isExp ? "EXPIRY" : (isBB ? "MFG/BB" : "EXPIRY");

    // Patterns
    final patterns = [
      // DD/MON/YYYY or DD-MON-YY
      RegExp(r'(\d{1,2})\s*[/\-.\s]\s*([A-Z]{3,9})\s*[/\-.\s]\s*(\d{2,4})'),
      // MON/YYYY or MON-YY
      RegExp(r'([A-Z]{3,9})\s*[/\-.\s]\s*(\d{2,4})'),
      // DD/MM/YYYY
      RegExp(r'(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{4})'),
      // YYYY/MM/DD
      RegExp(r'(20\d{2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})'),
      // DD/MM/YY
      RegExp(r'(\d{1,2})\s*[/\-.\s]\s*(\d{1,2})\s*[/\-.\s]\s*(\d{2})\b'),
      // MM/YYYY
      RegExp(r'(\d{1,2})\s*[/\-.\s]\s*(\d{4})'),
    ];

    List<String> zones = [];
    final kwPatterns = [
      RegExp(r'EXP(?:IRY)?\.?'), RegExp(r'USE\s*BY'), RegExp(r'BB'), RegExp(r'BEST\s*BEFORE'),
      RegExp(r'MFG\.?'), RegExp(r'MFD\.?'), RegExp(r'PKD\.?'), RegExp(r'PACKED'), RegExp(r'VAL(?:ID)?')
    ];

    for (var kp in kwPatterns) {
      final match = kp.firstMatch(original);
      if (match != null) {
        int start = match.end;
        int end = (start + 35).clamp(0, original.length);
        zones.add(original.substring(start, end));
      }
    }
    zones.add(original);

    for (var zone in zones) {
      for (int i = 0; i < patterns.length; i++) {
        final match = patterns[i].firstMatch(zone);
        if (match == null) continue;

        DateTime? dt;
        if (i == 0) { // dmy_alpha
          String monStr = match.group(2)!.substring(0, 3);
          if (_months.containsKey(monStr)) {
            dt = _buildDate(int.parse(match.group(1)!), _months[monStr]!, int.parse(match.group(3)!));
          }
        } else if (i == 1) { // my_alpha
          String monStr = match.group(1)!.substring(0, 3);
          if (_months.containsKey(monStr)) {
            dt = _buildDate(1, _months[monStr]!, int.parse(match.group(2)!));
          }
        } else if (i == 2) { // dmy_num4
          dt = _buildDate(int.parse(match.group(1)!), int.parse(match.group(2)!), int.parse(match.group(3)!));
        } else if (i == 3) { // ymd
          dt = _buildDate(int.parse(match.group(3)!), int.parse(match.group(2)!), int.parse(match.group(1)!));
        } else if (i == 4) { // dmy_num2
          dt = _buildDate(int.parse(match.group(1)!), int.parse(match.group(2)!), int.parse(match.group(3)!));
        } else if (i == 5) { // my_num
          dt = _buildDate(1, int.parse(match.group(1)!), int.parse(match.group(2)!));
        }

        if (dt != null) {
          // Use date-only versions so time-of-day doesn't affect the result
          final today = DateTime.now();
          final todayDateOnly = DateTime(today.year, today.month, today.day);
          final expiryDateOnly = DateTime(dt.year, dt.month, dt.day);

          final isExpired = expiryDateOnly.isBefore(todayDateOnly);

          // Remaining days: positive if not expired (includes today as 0)
          final daysRemaining = expiryDateOnly.difference(todayDateOnly).inDays;
          // Days since expiry: positive number if expired
          final daysAgo = todayDateOnly.difference(expiryDateOnly).inDays;

          String status;
          if (isExpired) {
            status = daysAgo == 0
                ? "EXPIRED TODAY!"
                : "EXPIRED! ($daysAgo day${daysAgo == 1 ? '' : 's'} ago)";
          } else {
            status = daysRemaining == 0
                ? "EXPIRES TODAY - Use immediately!"
                : "SAFE - $daysRemaining day${daysRemaining == 1 ? '' : 's'} remaining";
          }

          return {
            'detected': true,
            'date': dt,
            'dateStr': "${dt.day} ${_getMonthName(dt.month)} ${dt.year}",
            'type': dateType,
            'status': status,
            'isFresh': !isExpired,
            'daysRemaining': daysRemaining,  // positive = days left, negative = days past
            'daysAgo': isExpired ? daysAgo : 0,
            'confidence': 1.0,
            'rawText': original,
          };
        }
      }
    }

    return {'detected': false, 'type': 'UNKNOWN', 'rawText': original};
  }

  String _getMonthName(int month) {
    const names = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return names[month - 1];
  }

  Future<void> init() async {
    if (_isInit) return;
    _isInit = true; // Mark as attempted so we don't retry endlessly
    try {
      final options = InterpreterOptions()..threads = 4;
      
      _interpreter = await Interpreter.fromAsset(
        'assets/models/expiry/expiry_model.tflite',
        options: options,
      );
      
      debugPrint("ExpiryModelService: YOLO model loaded successfully.");
    } catch (e) {
      debugPrint("ExpiryModelService: YOLO model not found, will use OCR-only mode: $e");
      _interpreter = null;
    }
  }

  /// Analyzes an image for an expiry date from a file path.
  Future<Map<String, dynamic>> analyzeExpiry(String imagePath) async {
    if (!_isInit) await init();

    try {
      // --- Stage 1: Full-frame OCR (always runs, fast) ---
      final inputImage = InputImage.fromFilePath(imagePath);
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);
      debugPrint("ExpiryModelService [Static OCR]: '${recognizedText.text}'");

      final result = parseDate(recognizedText.text);
      if (result['detected'] == true) return result;

      // --- Stage 2: YOLO crop + OCR (only if model is loaded) ---
      if (isLoaded) {
        final imageFile = File(imagePath);
        final imageBytes = await imageFile.readAsBytes();
        final originalImage = img.decodeImage(imageBytes);
        if (originalImage == null) return {'detected': false};

        final yoloResult = await _runYoloOnImage(originalImage);
        if (yoloResult != null) {
          final roi = _cropWithPadding(originalImage, yoloResult);
          final roiBytes = Uint8List.fromList(img.encodeJpg(roi));
          final tempFile = File('${Directory.systemTemp.path}/roi_temp.jpg');
          await tempFile.writeAsBytes(roiBytes);
          final roiInputImageFinal = InputImage.fromFile(tempFile);
          final RecognizedText roiText = await _textRecognizer.processImage(roiInputImageFinal);
          return parseDate(roiText.text);
        }
      }

      return {'detected': false};
    } catch (e) {
      debugPrint("Expiry analysis error: $e");
      return {'detected': false};
    }
  }

  Future<_YoloResult?> _runYoloOnImage(img.Image image) async {
    const int inputSize = 640;
    final resizedImage = img.copyResize(image, width: inputSize, height: inputSize);

    final input = Float32List(1 * inputSize * inputSize * 3);
    int pixelIndex = 0;
    for (int y = 0; y < inputSize; y++) {
      for (int x = 0; x < inputSize; x++) {
        final pixel = resizedImage.getPixel(x, y);
        input[pixelIndex++] = pixel.r / 255.0;
        input[pixelIndex++] = pixel.g / 255.0;
        input[pixelIndex++] = pixel.b / 255.0;
      }
    }

    final outputShape = _interpreter!.getOutputTensors()[0].shape;
    final output = List<double>.filled(outputShape.reduce((a, b) => a * b), 0).reshape(outputShape);

    _interpreter!.run(input.buffer.asFloat32List().reshape([1, inputSize, inputSize, 3]), output);

    List<dynamic> results = output[0];
    double maxConf = 0.0;
    int bestIdx = -1;

    for (int i = 0; i < 8400; i++) {
        // Class 0: Expiry, Class 1: MFG/BB
        double conf0 = results[4][i];
        double conf1 = results[5][i];
        double bestConf = conf0 > conf1 ? conf0 : conf1;
        
        if (bestConf > maxConf) {
            maxConf = bestConf;
            bestIdx = i;
        }
    }

    if (maxConf > 0.4 && bestIdx != -1) {
      // YOLOv8 output: [x_center, y_center, w, h, conf]
      double xc = results[0][bestIdx];
      double yc = results[1][bestIdx];
      double w = results[2][bestIdx];
      double h = results[3][bestIdx];

      // Convert to normalized coordinates [0, 1] then to image coordinates
      double x1 = (xc - w / 2) / inputSize;
      double y1 = (yc - h / 2) / inputSize;
      double x2 = (xc + w / 2) / inputSize;
      double y2 = (yc + h / 2) / inputSize;

      return _YoloResult(
        x: (x1 * image.width).toInt().clamp(0, image.width),
        y: (y1 * image.height).toInt().clamp(0, image.height),
        width: ((x2 - x1) * image.width).toInt().clamp(1, image.width),
        height: ((y2 - y1) * image.height).toInt().clamp(1, image.height),
        confidence: maxConf,
      );
    }
    return null;
  }

  /// Crops the ROI with padding to improve OCR accuracy, matching Python implementation.
  img.Image _cropWithPadding(img.Image image, _YoloResult result) {
    const int padding = 20;
    
    int x1 = (result.x - padding).clamp(0, image.width);
    int y1 = (result.y - padding).clamp(0, image.height);
    int x2 = (result.x + result.width + padding).clamp(0, image.width);
    int y2 = (result.y + result.height + padding).clamp(0, image.height);
    
    return img.copyCrop(
      image,
      x: x1,
      y: y1,
      width: x2 - x1,
      height: y2 - y1,
    );
  }

  /// Analyzes a live camera frame for an expiry date.
  Future<Map<String, dynamic>> analyzeExpiryLive(img.Image frame) async {
    if (!_isInit) await init();

    try {
      // --- Stage 1: Full-frame OCR (always runs) ---
      final fullBytes = Uint8List.fromList(img.encodeJpg(frame));
      final fullTempFile = File('${Directory.systemTemp.path}/live_full_temp.jpg');
      await fullTempFile.writeAsBytes(fullBytes);
      final fullInputImage = InputImage.fromFile(fullTempFile);
      final RecognizedText fullText = await _textRecognizer.processImage(fullInputImage);
      debugPrint("ExpiryModelService [Live OCR]: '${fullText.text}'");

      final fullResult = parseDate(fullText.text);
      if (fullResult['detected'] == true) return fullResult;

      // Return raw text so UI can still show what's being read
      if (fullText.text.isNotEmpty) {
        return {'detected': false, 'rawText': fullText.text};
      }

      // --- Stage 2: YOLO crop + OCR (only if model is loaded) ---
      if (isLoaded) {
        final yoloResult = await _runYoloOnImage(frame);
        if (yoloResult != null && yoloResult.confidence > 0.45) {
          final roi = _cropWithPadding(frame, yoloResult);
          final roiBytes = Uint8List.fromList(img.encodeJpg(roi));
          final tempFile = File('${Directory.systemTemp.path}/live_roi_temp.jpg');
          await tempFile.writeAsBytes(roiBytes);
          final inputImage = InputImage.fromFile(tempFile);
          final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);
          final parsed = parseDate(recognizedText.text);
          if (parsed['detected'] == true) return parsed;
        }
      }

      return {'detected': false};
    } catch (e) {
      debugPrint("Live expiry inference error: $e");
      return {'detected': false};
    }
  }

  void dispose() {
    _textRecognizer.close();
  }
}

class _YoloResult {
  final int x;
  final int y;
  final int width;
  final int height;
  final double confidence;

  _YoloResult({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.confidence,
  });
}
