import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class PartnerDocumentPreview extends StatefulWidget {
  const PartnerDocumentPreview({
    super.key,
    required this.api,
    required this.document,
    required this.english,
  });
  final PartnerApi api;
  final Map document;
  final bool english;

  @override
  State<PartnerDocumentPreview> createState() => _PartnerDocumentPreviewState();
}

class _PartnerDocumentPreviewState extends State<PartnerDocumentPreview> {
  static const channel = MethodChannel('pranidoctor/document-preview');
  Uint8List? original, image;
  int page = 0, pages = 1;
  bool busy = true, failed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  bool get pdf => widget.document['mimeType'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      original ??= await widget.api.documentPreview(
        widget.document['fileId'] as String,
      );
      var rendered = original!;
      var count = 1;
      if (pdf) {
        final result = await channel.invokeMapMethod<String, dynamic>(
          'renderPdfPage',
          {'bytes': original, 'index': page},
        );
        rendered = result!['image'] as Uint8List;
        count = result['count'] as int;
      }
      if (mounted) {
        setState(() {
          image = rendered;
          pages = count;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('নথি দেখুন', 'Document preview'))),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              (widget.document['title'] ??
                      widget.document['originalName'] ??
                      '')
                  .toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Expanded(
            child: busy
                ? const Center(child: CircularProgressIndicator())
                : failed
                ? Center(
                    child: TextButton.icon(
                      onPressed: load,
                      icon: const Icon(Icons.refresh),
                      label: Text(
                        t(
                          'খোলা যায়নি · আবার চেষ্টা করুন',
                          'Could not open · Retry',
                        ),
                      ),
                    ),
                  )
                : image == null
                ? const SizedBox.shrink()
                : InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: Center(
                      child: Image.memory(image!, fit: BoxFit.contain),
                    ),
                  ),
          ),
          if (pdf && pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: t('আগের পৃষ্ঠা', 'Previous page'),
                  onPressed: busy || page == 0
                      ? null
                      : () {
                          page--;
                          load();
                        },
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${page + 1} / $pages'),
                IconButton(
                  tooltip: t('পরের পৃষ্ঠা', 'Next page'),
                  onPressed: busy || page + 1 >= pages
                      ? null
                      : () {
                          page++;
                          load();
                        },
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}
