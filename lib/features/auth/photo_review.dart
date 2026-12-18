import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Preview and crop a photo before it is sent to the server.
Future<PlatformFile?> reviewPhoto(
  BuildContext context,
  Uint8List bytes, {
  required double aspectRatio,
  required bool english,
}) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  try {
    if (!context.mounted) return null;
    final route = MaterialPageRoute<PlatformFile>(
      builder: (_) =>
          PhotoReview(image: image, aspectRatio: aspectRatio, english: english),
    );
    final result = await Navigator.of(context).push(route);
    await route.completed;
    return result;
  } finally {
    image.dispose();
  }
}

class PhotoReview extends StatefulWidget {
  const PhotoReview({
    super.key,
    required this.image,
    required this.aspectRatio,
    required this.english,
  });
  final ui.Image image;
  final double aspectRatio;
  final bool english;
  @override
  State<PhotoReview> createState() => _PhotoReviewState();
}

class _PhotoReviewState extends State<PhotoReview> {
  Offset center = const Offset(.5, .5);
  double zoom = 1, startZoom = 1;
  bool saving = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;

  Rect get crop {
    final w = widget.image.width.toDouble(), h = widget.image.height.toDouble();
    final baseW = math.min(w, h * widget.aspectRatio) / zoom;
    final baseH = baseW / widget.aspectRatio;
    final x = (center.dx * w - baseW / 2).clamp(0.0, w - baseW).toDouble();
    final y = (center.dy * h - baseH / 2).clamp(0.0, h - baseH).toDouble();
    return Rect.fromLTWH(x, y, baseW, baseH);
  }

  Future<void> submit() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final rect = crop;
      var width = math.min(1600.0, rect.width).round();
      Uint8List? result;
      while (width >= 320) {
        final height = math.max(1, (width / widget.aspectRatio).round());
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawImageRect(
          widget.image,
          rect,
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          Paint()..filterQuality = FilterQuality.high,
        );
        final picture = recorder.endRecording();
        final output = await picture.toImage(width, height);
        picture.dispose();
        final data = await output.toByteData(format: ui.ImageByteFormat.png);
        output.dispose();
        if (data == null) break;
        result = data.buffer.asUint8List();
        if (result.length <= 8 * 1024 * 1024) break;
        result = null;
        width = (width * .75).floor();
      }
      if (result == null) throw StateError('Image could not be resized');
      if (mounted) {
        Navigator.of(context).pop(
          PlatformFile(name: 'photo.png', size: result.length, bytes: result),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = t(
            'ছবি প্রস্তুত করা যায়নি। আবার চেষ্টা করুন।',
            'Could not prepare the photo. Try again.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('ছবি যাচাই ও ক্রপ', 'Review and crop photo'))),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'ছবিটি সরিয়ে এবং বড় করে প্রয়োজনীয় অংশ রাখুন।',
                  'Move and zoom to keep the required area visible.',
                ),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    onScaleStart: (_) => startZoom = zoom,
                    onScaleUpdate: (details) {
                      final rect = crop;
                      setState(() {
                        zoom = (startZoom * details.scale)
                            .clamp(1.0, 4.0)
                            .toDouble();
                        center = Offset(
                          ((rect.center.dx -
                                      details.focalPointDelta.dx *
                                          rect.width /
                                          width) /
                                  widget.image.width)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          ((rect.center.dy -
                                      details.focalPointDelta.dy *
                                          rect.width /
                                          width) /
                                  widget.image.height)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                        );
                      });
                    },
                    child: AspectRatio(
                      aspectRatio: widget.aspectRatio,
                      child: CustomPaint(
                        painter: _CropPainter(widget.image, crop),
                      ),
                    ),
                  );
                },
              ),
              Slider(
                value: zoom,
                min: 1,
                max: 4,
                onChanged: saving ? null : (v) => setState(() => zoom = v),
                label: t('ছবির আকার', 'Zoom'),
              ),
              TextButton(
                onPressed: saving
                    ? null
                    : () => setState(() {
                        zoom = 1;
                        center = const Offset(.5, .5);
                      }),
                child: Text(t('আগের অবস্থায় ফিরুন', 'Reset crop')),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: saving ? null : submit,
                child: Text(
                  saving
                      ? t('প্রস্তুত হচ্ছে…', 'Preparing…')
                      : t('ছবি গ্রহণ করুন', 'Use photo'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.crop);
  final ui.Image image;
  final Rect crop;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    crop,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );
  @override
  bool shouldRepaint(_CropPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.crop != crop;
}
