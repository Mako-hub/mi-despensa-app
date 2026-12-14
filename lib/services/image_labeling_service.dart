import 'dart:io';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:flutter/foundation.dart';

class ImageLabelingService {
  late final ImageLabeler _imageLabeler;
  late final TextRecognizer _textRecognizer;
  late final BarcodeScanner _barcodeScanner;

  ImageLabelingService() {
    final ImageLabelerOptions options =
        ImageLabelerOptions(confidenceThreshold: 0.5);
    _imageLabeler = ImageLabeler(options: options);
    _textRecognizer = TextRecognizer();
    _barcodeScanner = BarcodeScanner();
  }

  Future<List<String>> getImageLabels(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    try {
      final List<ImageLabel> labels =
          await _imageLabeler.processImage(inputImage);

      // Filter labels with reasonable confidence and return descriptions
      return labels
          .where((label) => label.confidence > 0.6)
          .map((label) => label.label)
          .take(5) // Limit to top 5
          .toList();
    } catch (e) {
      debugPrint('Error processing image labels: $e');
      return [];
    }
  }

  Future<List<String>> getTextFromImage(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    try {
      final RecognizedText recognizedText =
          await _textRecognizer.processImage(inputImage);

      List<String> texts = [];
      for (TextBlock block in recognizedText.blocks) {
        // Filter out very short text blocks which are likely noise
        if (block.text.length > 2) {
          texts.add(block.text);
        }
      }
      // Return top 3 largest text blocks (usually the main brand/product name)
      // Sorting by area is complex here without more logic, so we take top 5 blocks for now
      return texts.take(5).toList();
    } catch (e) {
      debugPrint('Error processing text recognition: $e');
      return [];
    }
  }

  Future<List<String>> getBarcodesFromImage(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    try {
      final List<Barcode> barcodes =
          await _barcodeScanner.processImage(inputImage);
      return barcodes
          .map((barcode) => barcode.displayValue ?? barcode.rawValue)
          .whereType<String>()
          .toList();
    } catch (e) {
      debugPrint('Error processing barcode scanning: $e');
      return [];
    }
  }

  void dispose() {
    _imageLabeler.close();
    _textRecognizer.close();
    _barcodeScanner.close();
  }
}
