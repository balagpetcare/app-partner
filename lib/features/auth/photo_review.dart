import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart'
    show ImageCropAspect, ImageCropEditor, imageCropFree, imageCropSquare;

const _maxPhotoBytes = 8 * 1024 * 1024;

/// Opens the crop screen and returns the cropped PNG, or null when cancelled.
Future<PlatformFile?> reviewPhoto(
  BuildContext context,
  Uint8List bytes, {
  required double aspectRatio,
  required bool english,
}) async {
  if (!context.mounted) return null;
  return Navigator.of(context).push<PlatformFile>(
    MaterialPageRoute(
      builder: (_) => PhotoReview(
        bytes: bytes,
        aspectRatio: aspectRatio,
        english: english,
      ),
    ),
  );
}

class PhotoReview extends StatefulWidget {
  const PhotoReview({
    super.key,
    required this.bytes,
    required this.aspectRatio,
    required this.english,
  });
  final Uint8List bytes;
  final double aspectRatio;
  final bool english;
  @override
  State<PhotoReview> createState() => _PhotoReviewState();
}

class _PhotoReviewState extends State<PhotoReview> {
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;

  void accept(Uint8List out) {
    if (out.length > _maxPhotoBytes) {
      setState(() {
        error = t(
          'ছবির আকার ৮ MB-এর বেশি হতে পারবে না। ছোট করে আবার চেষ্টা করুন।',
          'The photo must be 8 MB or smaller. Crop it smaller and try again.',
        );
      });
      return;
    }
    Navigator.of(context).pop(
      PlatformFile(name: 'photo.png', size: out.length, bytes: out),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aspects = <ImageCropAspect>[
      ImageCropAspect(
        labelBn: 'নির্ধারিত',
        labelEn: 'Required',
        ratio: widget.aspectRatio,
      ),
      imageCropFree,
      imageCropSquare,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('ছবি যাচাই ও ক্রপ', 'Review and crop photo'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    t(
                      'কোণা বা কিনারা টেনে প্রয়োজনীয় অংশ রাখুন। নিচ থেকে ঘোরাতে ও অনুপাত বদলাতে পারবেন।',
                      'Drag the corners or edges to keep the required area. Rotate or change the ratio below.',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Expanded(
                  child: ImageCropEditor(
                    bytes: widget.bytes,
                    english: widget.english,
                    aspects: aspects,
                    initialAspect: aspects.first,
                    onCropped: accept,
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
