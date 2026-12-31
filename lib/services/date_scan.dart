import 'dart:io';

import 'package:core_calc/core_calc.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

/// Reads a best-before date from a photo, entirely on the device.
class DateScan {
  /// Android only: there the telemetry of ML Kit is removed in the manifest.
  /// The iOS SDK offers no such switch, so it stays unused.
  static bool get isSupported => Platform.isAndroid;

  /// Returns null if the user cancelled, otherwise candidates, best first.
  static Future<List<ParsedDate>?> scan() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      maxHeight: 2400,
    );
    if (photo == null) return null;
    final recognizer = TextRecognizer();
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(photo.path),
      );
      return parseBestBefore(result.text, today: DateTime.now());
    } finally {
      await recognizer.close();
      // The photo is never kept.
      final file = File(photo.path);
      if (file.existsSync()) await file.delete();
    }
  }
}
