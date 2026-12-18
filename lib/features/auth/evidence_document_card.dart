import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'document_preview.dart';

/// Displays private evidence through the authenticated document preview API.
class EvidenceDocumentCard extends StatefulWidget {
  const EvidenceDocumentCard({
    super.key,
    required this.api,
    required this.document,
    required this.english,
    this.selected,
    this.onSelected,
  });

  final PartnerApi api;
  final Map document;
  final bool english;
  final bool? selected;
  final ValueChanged<bool>? onSelected;

  @override
  State<EvidenceDocumentCard> createState() => _EvidenceDocumentCardState();
}

class _EvidenceDocumentCardState extends State<EvidenceDocumentCard> {
  Uint8List? thumbnail;
  bool loading = true, failed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  bool get isPdf => widget.document['mimeType'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant EvidenceDocumentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document['fileId'] != widget.document['fileId']) load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
      thumbnail = null;
    });
    final fileId = widget.document['fileId'];
    try {
      if (fileId is! String) throw const ApiFailure('Missing file');
      var bytes = await widget.api.documentPreview(fileId);
      if (isPdf) {
        final result = await const MethodChannel('pranidoctor/document-preview')
            .invokeMapMethod<String, dynamic>('renderPdfPage', {
              'bytes': bytes,
              'index': 0,
            });
        bytes = result!['image'] as Uint8List;
      }
      if (mounted && fileId == widget.document['fileId']) {
        setState(() => thumbnail = bytes);
      }
    } catch (_) {
      if (mounted && fileId == widget.document['fileId']) {
        setState(() => failed = true);
      }
    } finally {
      if (mounted && fileId == widget.document['fileId']) {
        setState(() => loading = false);
      }
    }
  }

  void open() {
    if (widget.document['fileId'] is! String) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PartnerDocumentPreview(
          api: widget.api,
          document: widget.document,
          english: widget.english,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name =
        (widget.document['title'] ??
                widget.document['originalName'] ??
                t('নথি', 'Document'))
            .toString();
    final status = switch (widget.document['reviewStatus']) {
      'APPROVED' => t('অনুমোদিত', 'Approved'),
      'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
      'PENDING_REVIEW' => t('যাচাই চলছে', 'Under review'),
      _ => t('অজানা অবস্থা', 'Unknown status'),
    };
    return Card(
      margin: const EdgeInsets.only(top: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: t('নথি বড় করে দেখুন', 'Open document preview'),
            child: InkWell(
              onTap: widget.document['fileId'] is String ? open : null,
              child: Container(
                height: 144,
                color: colors.surfaceContainerHighest,
                alignment: Alignment.center,
                child: loading
                    ? const CircularProgressIndicator()
                    : failed
                    ? TextButton.icon(
                        onPressed: load,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          t('প্রিভিউ আবার লোড করুন', 'Retry preview'),
                        ),
                      )
                    : thumbnail == null
                    ? const Icon(Icons.description_outlined)
                    : Image.memory(
                        thumbnail!,
                        fit: BoxFit.contain,
                        cacheWidth: 640,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isPdf
                          ? Icons.picture_as_pdf_outlined
                          : Icons.image_outlined,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(name, style: theme.textTheme.titleSmall),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${isPdf ? 'PDF' : t('ছবি', 'Image')} · $status',
                  style: theme.textTheme.bodySmall,
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.selected != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: widget.selected,
                            onChanged: widget.onSelected == null
                                ? null
                                : (v) => widget.onSelected!(v ?? false),
                          ),
                          Text(t('বাছাই করুন', 'Select')),
                        ],
                      ),
                    TextButton.icon(
                      onPressed: widget.document['fileId'] is String
                          ? open
                          : null,
                      icon: const Icon(Icons.open_in_full),
                      label: Text(t('বড় করে দেখুন', 'View full size')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
