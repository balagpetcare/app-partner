import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';

class CaptureFailure implements Exception {
  const CaptureFailure(this.message);
  final String message;
}

/// Check the final crop on device before submitting a selfie.
Future<void> validateSelfieCrop(Uint8List bytes, {required bool english}) async {
  final directory = await Directory.systemTemp.createTemp('selfie_review_');
  final detector = FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate));
  try {
    final file = File('${directory.path}${Platform.pathSeparator}selfie.png');
    await file.writeAsBytes(bytes, flush: true);
    final faces = await detector.processImage(InputImage.fromFilePath(file.path));
    if (faces.length != 1 || (faces.single.headEulerAngleY ?? 0).abs() > 20 ||
        (faces.single.headEulerAngleZ ?? 0).abs() > 20) {
      throw CaptureFailure(english ? 'Keep one forward facing face in the crop.' : 'ক্রপে সামনের দিকে তাকানো একটি মুখ রাখুন।');
    }
  } finally {
    await detector.close();
    await directory.delete(recursive: true);
  }
}

/// Local face detection checks framing only. It does not establish identity
/// or liveness. An administrator must review the submitted documents.
Future<PlatformFile?> captureIdentity(String type) async {
  final selfie = type == 'SELFIE';
  final photo = await ImagePicker().pickImage(
    source: ImageSource.camera,
    preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear,
    maxWidth: 1920,
    maxHeight: 1920,
    imageQuality: 85,
  );
  if (photo == null) return null;
  if (selfie) {
    final detector = FaceDetector(
      options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
    );
    try {
      final faces = await detector.processImage(
        InputImage.fromFilePath(photo.path),
      );
      if (faces.length != 1) {
        throw const CaptureFailure(
          'সেলফিতে একটি স্পষ্ট মুখ থাকতে হবে। আবার ছবি তুলুন।',
        );
      }
      final face = faces.single;
      if ((face.headEulerAngleY ?? 0).abs() > 20 ||
          (face.headEulerAngleZ ?? 0).abs() > 20) {
        throw const CaptureFailure(
          'ক্যামেরার দিকে সোজা তাকিয়ে আবার ছবি তুলুন।',
        );
      }
    } finally {
      await detector.close();
    }
  }
  final bytes = await photo.readAsBytes();
  if (bytes.length > 8 * 1024 * 1024) {
    throw const CaptureFailure('ছবির আকার ৮ MB-এর বেশি হতে পারবে না।');
  }
  return PlatformFile(name: photo.name, size: bytes.length, bytes: bytes);
}

