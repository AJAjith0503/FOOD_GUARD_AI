import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class ModelService {
  static final ModelService _instance = ModelService._internal();
  factory ModelService() => _instance;
  ModelService._internal();

  Interpreter? _typeInterpreter;
  Interpreter? _freshnessInterpreter;
  Interpreter? _segmentationInterpreter;

  List<String>? _typeLabels;
  List<String>? _freshnessLabels;
  List<String>? _segmentationLabels;

  bool get isLoaded => 
      _typeInterpreter != null && 
      _freshnessInterpreter != null &&
      _segmentationInterpreter != null &&
      _typeLabels != null &&
      _freshnessLabels != null &&
      _segmentationLabels != null;

  Future<void> init() async {
    if (isLoaded) return;
    try {
      final options = InterpreterOptions()..threads = 4;
      
      debugPrint("ModelService: Initializing Triple-Model Architecture...");
      
      // Load Food Type Model
      try {
        _typeInterpreter = await Interpreter.fromAsset(
          'assets/models/food_freshness_model/foodtype_model.tflite', 
          options: options
        );
        debugPrint("ModelService: Food Type model loaded.");
      } catch (e) { 
        debugPrint("ModelService: Failed to load foodtype_model: $e"); 
      }

      // Load Freshness Model
      try {
        _freshnessInterpreter = await Interpreter.fromAsset(
          'assets/models/food_freshness_model/freshness_model.tflite', 
          options: options
        );
        debugPrint("ModelService: Freshness model loaded.");
      } catch (e) { 
        debugPrint("ModelService: Failed to load freshness_model: $e"); 
      }

      // Load Segmentation Model
      try {
        _segmentationInterpreter = await Interpreter.fromAsset(
          'assets/models/food_freshness_model/mold_detection_model.tflite', 
          options: options
        );
        debugPrint("ModelService: Segmentation model loaded.");
      } catch (e) { 
        debugPrint("ModelService: Failed to load mold_detection_model: $e"); 
      }

      // Load Labels
      try {
        final typeData = await rootBundle.loadString('assets/models/food_freshness_model/labels/foodtype_labels.txt');
        _typeLabels = typeData.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        
        final freshData = await rootBundle.loadString('assets/models/food_freshness_model/labels/freshness_labels.txt');
        _freshnessLabels = freshData.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

        final segmentationData = await rootBundle.loadString('assets/models/food_freshness_model/labels/segmentation_labels.txt');
        _segmentationLabels = segmentationData.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        
        debugPrint("ModelService: Labels loaded (Type:${_typeLabels?.length}, Fresh:${_freshnessLabels?.length}, Seg:${_segmentationLabels?.length}).");
      } catch (e) { 
        debugPrint("ModelService: Failed to load labels: $e"); 
      }

      if (isLoaded) {
        debugPrint("ModelService: All triple-models loaded successfully.");
      } else {
        debugPrint("ModelService: WARNING - Partial load detected in triple-model setup.");
      }
    } catch (e) {
      debugPrint("ModelService: Critical error during initialization: $e");
    }
  }

  Future<Map<String, dynamic>> analyzeImage(String imagePath) async {
    if (!isLoaded) await init();
    if (!isLoaded) {
      return _errorResult("Models not ready. Triple-load failed.");
    }

    try {
      final imageFile = File(imagePath);
      final imageBytes = await imageFile.readAsBytes();
      final originalImage = img.decodeImage(imageBytes);
      if (originalImage == null) return _errorResult("Failed to decode image");

      // 1. Food Type (224x224)
      final typeResult = await _runClassification(
        _typeInterpreter!, 
        _typeLabels!, 
        originalImage, 
        224
      );

      // 2. Freshness (224x224)
      final freshnessResult = await _runClassification(
        _freshnessInterpreter!, 
        _freshnessLabels!, 
        originalImage, 
        224
      );

      // 3. Segmentation (640x640)
      final segmentationResult = await _runSegmentation(
        _segmentationInterpreter!, 
        originalImage, 
        640
      );

      final String foodType = typeResult['label'] ?? "FOOD";
      final String freshnessLabel = freshnessResult['label'] ?? "Fresh";
      final bool isActuallyFresh = freshnessLabel.toLowerCase().contains('fresh');
      
      double typeConf = (typeResult['confidence'] as num?)?.toDouble() ?? 0.0;
      double freshConf = (freshnessResult['confidence'] as num?)?.toDouble() ?? 0.0;
      
      // Combine confidence - we care mostly about freshness confidence for safety
      final double confidence = freshConf.clamp(0.0, 1.0);
      
      String safetyStatus = isActuallyFresh ? "Safe" : "Not Safe";
      String safetyRecommendation = isActuallyFresh 
          ? "This $foodType looks fresh. Safe to consume."
          : "Signs of decay detected in $foodType. Dangerous to consume.";

      if (isActuallyFresh) {
        if (confidence > 0.85) {
          safetyStatus = "Highly Fresh";
        } else if (confidence < 0.70) {
          safetyStatus = "Caution";
          safetyRecommendation = "Freshness is borderline. Inspect the $foodType carefully.";
        }
      }

      double moldP = (segmentationResult['moldPercentage'] as num?)?.toDouble() ?? 0.0;
      double darkP = (segmentationResult['darkSpotPercentage'] as num?)?.toDouble() ?? 0.0;
      
      // Strict spoilage override
      if (moldP > 2.0 || darkP > 10.0) {
        safetyStatus = "Spoiled";
        safetyRecommendation = "Visible spoilage detected (Mold: ${moldP.toStringAsFixed(1)}%). Dangerous to consume.";
      }

      String diagnostic = "TY:${typeResult['diagnostic'] ?? 'OK'} FR:${freshnessResult['diagnostic'] ?? 'OK'} SG:${segmentationResult['diagnostic'] ?? 'OK'}";

      return {
        'label': "$freshnessLabel $foodType",
        'confidence': confidence,
        'isFresh': isActuallyFresh && confidence >= 0.7,
        'safetyStatus': safetyStatus,
        'safetyRecommendation': safetyRecommendation,
        'spoilagePercentage': (moldP + darkP).clamp(0.0, 100.0),
        'moldPercentage': moldP.clamp(0.0, 100.0),
        'darkSpotPercentage': darkP.clamp(0.0, 100.0),
        'foodType': foodType.toUpperCase(),
        'diagnostic': diagnostic,
      };
    } catch (e) {
      debugPrint("ModelService: Triple-inference error: $e");
      return _errorResult("Analysis loop error: ${e.toString().split('\n').first}");
    }
  }

  Future<Map<String, dynamic>> _runClassification(
    Interpreter interpreter, 
    List<String> labels, 
    img.Image originalImage, 
    int inputSize
  ) async {
    String diagnostic = "";
    try {
      final inputTensors = interpreter.getInputTensors();
      final outputTensors = interpreter.getOutputTensors();
      if (inputTensors.isEmpty || outputTensors.isEmpty) throw "Missing tensors";
      
      final inputShape = inputTensors[0].shape;
      final outputShape = outputTensors[0].shape;
      diagnostic = "In:$inputShape Out:$outputShape";

      final resizedImage = img.copyResize(originalImage, width: inputSize, height: inputSize);
      final input = Float32List(1 * inputSize * inputSize * 3);
      
      bool isNCHW = inputShape.length == 4 && inputShape[1] == 3;
      int pixelIndex = 0;
      
      // EfficientNet normalization: mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225]
      const means = [0.485, 0.456, 0.406];
      const stds = [0.229, 0.224, 0.225];

      if (isNCHW) {
        for (int c = 0; c < 3; c++) {
          for (int y = 0; y < inputSize; y++) {
            for (int x = 0; x < inputSize; x++) {
              final pixel = resizedImage.getPixel(x, y);
              double val = (c == 0 ? pixel.r : (c == 1 ? pixel.g : pixel.b)) / 255.0;
              input[pixelIndex++] = (val - means[c]) / stds[c];
            }
          }
        }
      } else {
        for (int y = 0; y < inputSize; y++) {
          for (int x = 0; x < inputSize; x++) {
            final pixel = resizedImage.getPixel(x, y);
            input[pixelIndex++] = (pixel.r / 255.0 - means[0]) / stds[0];
            input[pixelIndex++] = (pixel.g / 255.0 - means[1]) / stds[1];
            input[pixelIndex++] = (pixel.b / 255.0 - means[2]) / stds[2];
          }
        }
      }

      final output = List<double>.filled(outputShape.reduce((a, b) => a * b), 0).reshape(outputShape);
      interpreter.run(input.reshape(inputShape), output);

      List<double> scores = _extractScores(output, outputShape);
      double maxScore = -1.0;
      int maxIndex = -1;

      for (int i = 0; i < scores.length; i++) {
        if (!scores[i].isNaN && scores[i] > maxScore) {
          maxScore = scores[i];
          maxIndex = i;
        }
      }

      String label = (maxIndex >= 0 && maxIndex < labels.length) ? labels[maxIndex] : "Unknown";
      return {'label': label, 'confidence': maxScore.clamp(0.0, 1.0), 'diagnostic': 'OK'};
    } catch (e) {
      debugPrint("Classification step error ($diagnostic): $e");
      return {'label': 'Error', 'confidence': 0.0, 'diagnostic': diagnostic};
    }
  }

  List<double> _extractScores(dynamic output, List<int> shape) {
    try {
      if (shape.length == 2 && output is List && output.isNotEmpty && output[0] is List) {
        return List<double>.from(output[0]);
      }
      return _flatten(output);
    } catch (e) {
      debugPrint("Score extraction error: $e");
      return [];
    }
  }

  List<double> _flatten(dynamic list) {
    if (list is double) return [list];
    if (list is int) return [list.toDouble()];
    if (list is! List) return [];
    List<double> result = [];
    for (var item in list) {
      result.addAll(_flatten(item));
    }
    return result;
  }

  Future<Map<String, dynamic>> _runSegmentation(
    Interpreter interpreter, 
    img.Image originalImage, 
    int inputSize
  ) async {
    String diagnostic = "";
    try {
      final inputTensors = interpreter.getInputTensors();
      final outputTensors = interpreter.getOutputTensors();
      if (inputTensors.isEmpty || outputTensors.isEmpty) throw "Missing tensors";

      final inputShape = inputTensors[0].shape;
      final outputShape = outputTensors[0].shape;
      diagnostic = "In:$inputShape Out:$outputShape";

      final resizedImage = img.copyResize(originalImage, width: inputSize, height: inputSize);
      final input = Float32List(1 * inputSize * inputSize * 3);
      
      bool isNCHW = inputShape.length == 4 && inputShape[1] == 3;
      int pixelIndex = 0;

      if (isNCHW) {
        for (int c = 0; c < 3; c++) {
          for (int y = 0; y < inputSize; y++) {
            for (int x = 0; x < inputSize; x++) {
              final pixel = resizedImage.getPixel(x, y);
              input[pixelIndex++] = (c == 0 ? pixel.r : (c == 1 ? pixel.g : pixel.b)) / 255.0;
            }
          }
        }
      } else {
        for (int y = 0; y < inputSize; y++) {
          for (int x = 0; x < inputSize; x++) {
            final pixel = resizedImage.getPixel(x, y);
            input[pixelIndex++] = pixel.r / 255.0;
            input[pixelIndex++] = pixel.g / 255.0;
            input[pixelIndex++] = pixel.b / 255.0;
          }
        }
      }

      final output = List<double>.filled(outputShape.reduce((a, b) => a * b), 0).reshape(outputShape);
      interpreter.run(input.reshape(inputShape), output);

      int foodPixels = 0;
      int moldPixels = 0;
      int darkSpotPixels = 0;

      if (outputShape.length == 4 && outputShape[1] == inputSize) {
        int h = outputShape[1];
        int w = outputShape[2];
        int c = outputShape[3];

        for (int i = 0; i < h; i++) {
          for (int j = 0; j < w; j++) {
            int maxC = 0;
            double maxVal = output[0][i][j][0];
            for (int k = 1; k < c; k++) {
              if (output[0][i][j][k] > maxVal) {
                maxVal = output[0][i][j][k];
                maxC = k;
              }
            }
            if (maxC == 0) foodPixels++; 
            if (maxC == 1) moldPixels++; 
            if (maxC == 2) darkSpotPixels++;
          }
        }
      }

      double totalFood = (foodPixels + moldPixels + darkSpotPixels).toDouble();
      if (totalFood == 0) totalFood = 1.0;

      return {
        'moldPercentage': ((moldPixels / totalFood) * 100).clamp(0, 100),
        'darkSpotPercentage': ((darkSpotPixels / totalFood) * 100).clamp(0, 100),
        'diagnostic': 'OK',
      };
    } catch (e) {
      debugPrint("Segmentation step error ($diagnostic): $e");
      return {'moldPercentage': 0.0, 'darkSpotPercentage': 0.0, 'diagnostic': diagnostic};
    }
  }

  Map<String, dynamic> _errorResult(String message) {
    return {
      'label': 'Error',
      'confidence': 0.0,
      'isFresh': false,
      'safetyStatus': 'Error',
      'safetyRecommendation': message,
      'spoilagePercentage': 0.0,
      'moldPercentage': 0.0,
      'darkSpotPercentage': 0.0,
      'foodType': 'FOOD',
    };
  }

  Map<String, dynamic> combineResults(Map<String, dynamic> front, Map<String, dynamic> back) {
    final bool frontIsFresh = front['isFresh'] ?? false;
    final bool backIsFresh = back['isFresh'] ?? false;
    final double frontConfidence = (front['confidence'] ?? 0.0) as double;
    final double backConfidence = (back['confidence'] ?? 0.0) as double;
    
    // Prioritize the rotten/lower score side
    bool useFront;
    if (frontIsFresh != backIsFresh) {
      useFront = !frontIsFresh; // Use the one that is NOT fresh
    } else if (!frontIsFresh) {
      useFront = frontConfidence >= backConfidence;
    } else {
      useFront = frontConfidence <= backConfidence;
    }
    
    final Map<String, dynamic> worstSide = useFront ? front : back;
    return {
      ...worstSide,
      'frontScore': frontConfidence,
      'backScore': backConfidence,
      'combinedInference': true,
      'winningSide': useFront ? 'Front' : 'Back',
    };
  }

  Future<bool> verifyConnection() async {
    try {
      if (!isLoaded) await init();
      return isLoaded;
    } catch (e) {
      return false;
    }
  }
}

