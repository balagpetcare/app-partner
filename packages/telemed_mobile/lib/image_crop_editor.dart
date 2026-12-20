import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crop_your_image/crop_your_image.dart';
import 'package:material_ui/material_ui.dart';

/// Aspect preset for [ImageCropEditor]. A null [ratio] means free-form.
class ImageCropAspect {
  const ImageCropAspect({
    required this.labelBn,
    required this.labelEn,
    this.ratio,
  });

  final String labelBn;
  final String labelEn;

  /// Width divided by height. Null allows any shape.
  final double? ratio;
}

const imageCropFree = ImageCropAspect(labelBn: 'ফ্রি', labelEn: 'Free');
const imageCropSquare = ImageCropAspect(
  labelBn: '১:১',
  labelEn: '1:1',
  ratio: 1,
);

/// Re-renders [input] as PNG, rotated [quarterTurns] clockwise and scaled
/// down so that its longest side is at most [maxSide].
Future<Uint8List> renderImagePng(
  Uint8List input, {
  int quarterTurns = 0,
  int? maxSide,
}) async {
  final codec = await ui.instantiateImageCodec(input);
  final frame = await codec.getNextFrame();
  codec.dispose();
  final source = frame.image;
  try {
    final turns = ((quarterTurns % 4) + 4) % 4;
    final w = source.width.toDouble();
    final h = source.height.toDouble();
    final rotatedW = turns.isOdd ? h : w;
    final rotatedH = turns.isOdd ? w : h;
    final longest = math.max(rotatedW, rotatedH);
    final scale = maxSide != null && longest > maxSide
        ? maxSide / longest
        : 1.0;
    final outW = (rotatedW * scale).round();
    final outH = (rotatedH * scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(rotatedW / 2, rotatedH / 2);
    canvas.rotate(turns * math.pi / 2);
    canvas.drawImage(
      source,
      ui.Offset(-w / 2, -h / 2),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final out = await picture.toImage(outW, outH);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    out.dispose();
    if (data == null) throw StateError('Image could not be encoded');
    return data.buffer.asUint8List();
  } finally {
    source.dispose();
  }
}

/// Free-form photo crop with draggable corners and edges, aspect presets,
/// 90 degree rotation and reset. Calls [onCropped] with PNG bytes.
class ImageCropEditor extends StatefulWidget {
  const ImageCropEditor({
    super.key,
    required this.bytes,
    required this.english,
    required this.onCropped,
    this.aspects = const [imageCropFree, imageCropSquare],
    this.initialAspect,
    this.maxSide = 1600,
  });

  final Uint8List bytes;
  final bool english;
  final ValueChanged<Uint8List> onCropped;
  final List<ImageCropAspect> aspects;
  final ImageCropAspect? initialAspect;
  final int maxSide;

  @override
  State<ImageCropEditor> createState() => _ImageCropEditorState();
}

class _ImageCropEditorState extends State<ImageCropEditor> {
  final CropController _controller = CropController();
  late Uint8List _source = widget.bytes;
  late ImageCropAspect _aspect = widget.initialAspect ?? widget.aspects.first;
  int _revision = 0;
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  void _reset() {
    setState(() {
      _revision++;
      _error = null;
    });
  }

  Future<void> _rotate(int quarterTurns) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _source = await renderImagePng(_source, quarterTurns: quarterTurns);
      if (!mounted) return;
      setState(() {
        _revision++;
        _busy = false;
      });
    } catch (_) {
      _fail();
    }
  }

  void _use() {
    setState(() {
      _busy = true;
      _error = null;
    });
    _controller.crop();
  }

  void _fail() {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = t(
        'ছবি প্রস্তুত করা যায়নি। আবার চেষ্টা করুন।',
        'Could not prepare the photo. Try again.',
      );
    });
  }

  Future<void> _onCropped(CropResult result) async {
    switch (result) {
      case CropSuccess(:final croppedImage):
        try {
          final out = await renderImagePng(
            croppedImage,
            maxSide: widget.maxSide,
          );
          if (!mounted) return;
          setState(() => _busy = false);
          widget.onCropped(out);
        } catch (_) {
          _fail();
        }
      case CropFailure():
        _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: Crop(
              key: ValueKey('$_revision-${_aspect.labelEn}'),
              image: _source,
              controller: _controller,
              onCropped: _onCropped,
              aspectRatio: _aspect.ratio,
              interactive: true,
              withCircleUi: false,
              baseColor: Colors.black,
              maskColor: Colors.black54,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in widget.aspects)
                ChoiceChip(
                  label: Text(t(a.labelBn, a.labelEn)),
                  selected: a.labelEn == _aspect.labelEn,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _aspect = a),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _rotate(3),
                icon: const Icon(Icons.rotate_left),
                label: Text(t('বাঁয়ে ঘোরান', 'Rotate left')),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _rotate(1),
                icon: const Icon(Icons.rotate_right),
                label: Text(t('ডানে ঘোরান', 'Rotate right')),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _reset,
                icon: const Icon(Icons.restart_alt),
                label: Text(t('আগের অবস্থায় ফিরুন', 'Reset crop')),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Center(
            child: FilledButton(
              onPressed: _busy ? null : _use,
              child: Text(
                _busy
                    ? t('প্রস্তুত হচ্ছে…', 'Preparing…')
                    : t('ছবি গ্রহণ করুন', 'Use photo'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
