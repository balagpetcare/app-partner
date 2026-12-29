import 'package:material_ui/material_ui.dart';

import '../community_widgets.dart';

/// Video / media upload progress screen. The caller passes a [ValueNotifier]
/// that emits 0..1 progress; the screen renders it live (design: upload
/// progress while a lesson video uploads).
class PartnerUploadProgressScreen extends StatefulWidget {
  const PartnerUploadProgressScreen({
    super.key,
    required this.progress,
    this.label = 'ভিডিও আপলোড হচ্ছে…',
  });
  final ValueNotifier<double> progress;
  final String label;

  @override
  State<PartnerUploadProgressScreen> createState() =>
      _PartnerUploadProgressScreenState();
}

class _PartnerUploadProgressScreenState extends State<PartnerUploadProgressScreen> {
  late double _value = widget.progress.value;

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_listen);
  }

  @override
  void dispose() {
    widget.progress.removeListener(_listen);
    super.dispose();
  }

  void _listen() {
    if (mounted) setState(() => _value = widget.progress.value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'আপলোড',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CommunityIcons.video, size: 48, color: colors.primary),
              const SizedBox(height: 16),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _value,
                  minHeight: 8,
                  backgroundColor: colors.primaryLight,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${bnNum((_value * 100).round())}%',
                style: TextStyle(fontSize: 13, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
