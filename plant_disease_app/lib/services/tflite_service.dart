import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class TfliteService {
  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isModelLoaded = false;

  bool get isModelLoaded => _isModelLoaded;
  List<String> get labels => _labels;

  Future<void> loadModel() async {
    try {
      // Set interpreter options
      final options = InterpreterOptions()..threads = 4;
      
      _interpreter = await Interpreter.fromAsset('assets/model.tflite', options: options);
      
      // Load labels
      final labelsData = await rootBundle.loadString('assets/labels.txt');
      _labels = labelsData
          .split('\n')
          .map((label) => label.trim())
          .where((label) => label.isNotEmpty)
          .toList();
          
      _isModelLoaded = true;
      print("Model and labels loaded successfully. Labels: $_labels");
    } catch (e) {
      print("Error loading model/labels: $e");
      rethrow;
    }
  }

  Future<Map<String, dynamic>> predictImage(String imagePath) async {
    if (_interpreter == null) {
      throw Exception("Interpreter not loaded.");
    }

    try {
      // 1. Read file bytes
      final fileBytes = await File(imagePath).readAsBytes();
      
      // 2. Decode using image package
      final image = img.decodeImage(fileBytes);
      if (image == null) {
        throw Exception("Failed to decode image");
      }
      
      // 3. Resize to 224x224
      final resizedImage = img.copyResize(image, width: 224, height: 224);
      
      // 4. Preprocess pixels into a Float32List [1, 224, 224, 3]
      // Our Keras model has the Rescaling layer inside it:
      // Rescaling(scale=1./127.5, offset=-1)
      // This means the model expects pixel values in the range [0.0, 255.0]
      // and it does the scaling internally!
      var input = Float32List(1 * 224 * 224 * 3);
      var bufferIndex = 0;
      
      for (var y = 0; y < 224; y++) {
        for (var x = 0; x < 224; x++) {
          final pixel = resizedImage.getPixel(x, y);
          input[bufferIndex++] = pixel.r.toDouble();
          input[bufferIndex++] = pixel.g.toDouble();
          input[bufferIndex++] = pixel.b.toDouble();
        }
      }

      // Reshape the flat buffer to match model input shape [1, 224, 224, 3]
      final reshapedInput = input.reshape([1, 224, 224, 3]);

      // 5. Prepare output container
      // Output shape is [1, 4]
      var output = List.filled(1 * 4, 0.0).reshape([1, 4]);

      // 6. Run inference
      _interpreter!.run(reshapedInput, output);

      // 7. Process output
      // output[0] is List<double> of length 4
      final List<double> scores = List<double>.from(output[0]);
      
      // Find the index with the maximum score
      var maxIdx = 0;
      var maxScore = 0.0;
      for (var i = 0; i < scores.length; i++) {
        if (scores[i] > maxScore) {
          maxScore = scores[i];
          maxIdx = i;
        }
      }

      final Map<String, double> labelScores = {};
      for (var i = 0; i < _labels.length; i++) {
        if (i < scores.length) {
          labelScores[_labels[i]] = scores[i];
        }
      }

      return {
        'class': _labels[maxIdx],
        'confidence': maxScore,
        'scores': labelScores,
      };
    } catch (e) {
      print("Prediction error: $e");
      rethrow;
    }
  }

  void dispose() {
    _interpreter?.close();
  }
}
