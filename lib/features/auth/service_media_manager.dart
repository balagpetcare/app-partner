import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart' show openServiceVideo;

import '../../core/network/partner_api.dart';
import 'photo_review.dart';
import 'service_video_upload.dart';

/// Manages provider-owned media for a single offering.
class ServiceMediaManager extends StatefulWidget {
  const ServiceMediaManager({
    super.key,
    required this.api,
    required this.offering,
    required this.english,
    this.optionalStep = false,
  });
  final PartnerApi api;
  final Map offering;
  final bool english;
  final bool optionalStep;

  @override
  State<ServiceMediaManager> createState() => _ServiceMediaManagerState();
}

class _ServiceMediaManagerState extends State<ServiceMediaManager> {
  late Map offering = widget.offering;
  final previews = <String, Future<Uint8List>>{};
  bool busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  String get path => '/api/mobile/partner/services/${offering['id']}';
  List<Map> get images =>
      (offering['images'] as List? ?? []).whereType<Map>().toList();
  Map? get video => offering['video'] as Map?;

  String? fileId(Map image) {
    final uri = Uri.tryParse(image['url']?.toString() ?? '');
    if (uri == null || uri.pathSegments.length < 4) return null;
    final id = uri.pathSegments.last;
    return uri.pathSegments[uri.pathSegments.length - 2] == 'uploads' &&
            RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(id)
        ? id
        : null;
  }

  Future<void> refresh() async {
    final result = await widget.api.request(
      'GET',
      '/api/mobile/partner/services',
    );
    final updated = (result['offerings'] as List? ?? [])
        .whereType<Map>()
        .where((o) => o['id'] == offering['id'])
        .firstOrNull;
    if (updated == null) throw const ApiFailure('Service not found');
    if (mounted) setState(() => offering = updated);
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t(
                  'কাজটি সম্পন্ন হয়নি। আবার চেষ্টা করুন।',
                  'Could not complete the action. Try again.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('বাতিল', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('নিশ্চিত করুন', 'Confirm')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> chooseImage([Map? image]) async {
    Uint8List? bytes;
    final id = image == null ? null : fileId(image);
    if (image != null) {
      if (id == null) throw const ApiFailure('Invalid image');
      bytes = await widget.api.documentPreview(id);
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
        withData: true,
      );
      bytes = result?.files.single.bytes;
    }
    if (bytes == null || !mounted) return;
    final cropped = await reviewPhoto(
      context,
      bytes,
      aspectRatio: 16 / 9,
      english: widget.english,
    );
    if (cropped == null || !mounted) return;
    if (image != null &&
        !await confirm(
          t('ছবি প্রতিস্থাপন করবেন?', 'Replace image?'),
          t(
            'নতুন ছবিটি অনুমোদনের জন্য জমা হবে। অনুমোদন না হওয়া পর্যন্ত এটি প্রকাশিত হবে না।',
            'The replacement will require review and will remain unpublished until approved.',
          ),
        )) {
      return;
    }
    await widget.api.request(
      image == null ? 'POST' : 'PATCH',
      image == null ? '$path/images' : '$path/images/${image['id']}',
      file: cropped,
    );
    await refresh();
  }

  Future<void> chooseVideo() async {
    if (video != null &&
        !await confirm(
          t('ভিডিও প্রতিস্থাপন করবেন?', 'Replace video?'),
          t(
            'আগের নিজস্ব ভিডিও সরিয়ে নতুন ভিডিও অনুমোদনের জন্য জমা হবে।',
            'The existing video will be removed and the replacement submitted for review.',
          ),
        )) {
      return;
    }
    if (!mounted) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4', 'mov', 'webm'],
    );
    if (result == null || !mounted) return;
    final assetId = await uploadOfferingVideo(widget.api, result.files.single);
    await widget.api.request(
      'POST',
      '$path/video',
      body: {'mediaAssetId': assetId},
    );
    await refresh();
  }

  Future<void> removeImage(Map image) async {
    if (!await confirm(
      t('ছবি সরাবেন?', 'Remove image?'),
      t(
        'এই সেবা থেকে ছবিটি সরিয়ে দেওয়া হবে।',
        'This removes the image from this service.',
      ),
    )) {
      return;
    }
    await widget.api.request('DELETE', '$path/images/${image['id']}');
    await refresh();
  }

  Future<void> removeVideo() async {
    if (!await confirm(
      t('ভিডিও সরাবেন?', 'Remove video?'),
      t(
        'এই সেবা থেকে ভিডিওটি সরিয়ে দেওয়া হবে।',
        'This removes the video from this service.',
      ),
    )) {
      return;
    }
    await widget.api.request('DELETE', '$path/video');
    await refresh();
  }

  Future<void> playVideo() async {
    final result = await widget.api.request('GET', '$path/video/preview');
    final url = result['url'] as String?;
    if (url == null || !await openServiceVideo(Uri.parse(url))) {
      throw const ApiFailure('Could not play video');
    }
  }

  String status(dynamic value) => switch (value) {
    'APPROVED' => t('অনুমোদিত', 'Approved'),
    'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
    _ => t('যাচাই চলছে', 'In review'),
  };

  String videoStatus(dynamic value) => switch (value) {
    'READY' => t('প্রস্তুত', 'Ready'),
    'FAILED' => t('প্রসেসিং ব্যর্থ', 'Processing failed'),
    'PROCESSING' => t('প্রসেসিং চলছে', 'Processing'),
    'QUEUED' => t('সারিতে আছে', 'Queued'),
    _ => t('আপলোড হয়েছে', 'Uploaded'),
  };

  Widget imageCard(Map image, int index) {
    final id = fileId(image);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: id == null
                ? const Center(child: Icon(Icons.broken_image_outlined))
                : FutureBuilder<Uint8List>(
                    future: previews.putIfAbsent(
                      id,
                      () => widget.api.documentPreview(id),
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.hasData) {
                        return InkWell(
                          onTap: busy
                              ? null
                              : () => run(() async {
                                  await showDialog<void>(
                                    context: context,
                                    builder: (ctx) => Dialog(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: IconButton(
                                              tooltip: t('বন্ধ করুন', 'Close'),
                                              onPressed: () =>
                                                  Navigator.pop(ctx),
                                              icon: const Icon(Icons.close),
                                            ),
                                          ),
                                          Flexible(
                                            child: InteractiveViewer(
                                              child: Image.memory(
                                                snapshot.data!,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                          child: Image.memory(
                            snapshot.data!,
                            fit: BoxFit.cover,
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: IconButton(
                            tooltip: t('আবার চেষ্টা করুন', 'Retry image'),
                            onPressed: () =>
                                setState(() => previews.remove(id)),
                            icon: const Icon(Icons.refresh),
                          ),
                        );
                      }
                      return const Center(child: CircularProgressIndicator());
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('ছবি ${index + 1}', 'Image ${index + 1}'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  [
                    status(image['approval']),
                    if (image['isCover'] == true) t('কভার', 'Cover'),
                  ].join(' · '),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                if (image['approvalNote'] is String)
                  Text(image['approvalNote'].toString()),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(() => chooseImage(image)),
                      icon: const Icon(Icons.crop),
                      label: Text(t('ক্রপ', 'Crop')),
                    ),
                    if (image['isCover'] != true &&
                        image['approval'] == 'APPROVED')
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                await widget.api.request(
                                  'POST',
                                  '$path/images/${image['id']}/cover',
                                );
                                await refresh();
                              }),
                        child: Text(t('কভার করুন', 'Set cover')),
                      ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => run(() => removeImage(image)),
                      child: Text(
                        t('সরান', 'Remove'),
                        style: TextStyle(color: scheme.error),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('সেবার মিডিয়া', 'Service media')),
        actions: [
          IconButton(
            tooltip: t('হালনাগাদ', 'Refresh'),
            onPressed: busy ? null : () => run(refresh),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  offering['title']?.toString() ?? '',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'নিজস্ব ছবি ও ভিডিও পরিচালনা করুন। ক্যাটালগের মিডিয়া অপরিবর্তিত থাকবে।',
                    'Manage your own images and video. Catalog media remains unchanged.',
                  ),
                ),
                if (widget.optionalStep)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      t(
                        'সেবাটি সংরক্ষিত হয়েছে। চাইলে এখন মিডিয়া যোগ করুন।',
                        'Service saved. You can add media now or later.',
                      ),
                    ),
                  ),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  t('ছবির গ্যালারি', 'Image gallery'),
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  t(
                    'সর্বোচ্চ ৬টি ছবি। ক্রপ করলে ১৬:৯ অনুপাত ব্যবহৃত হবে।',
                    'Up to 6 images. Cropping uses a 16:9 aspect ratio.',
                  ),
                ),
                if (images.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      t('নিজস্ব ছবি যোগ করা হয়নি।', 'No personal images yet.'),
                    ),
                  ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth >= 600
                        ? (constraints.maxWidth - 12) / 2
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < images.length; i++)
                          SizedBox(
                            width: width,
                            child: imageCard(images[i], i),
                          ),
                      ],
                    );
                  },
                ),
                OutlinedButton.icon(
                  onPressed: busy || images.length >= 6
                      ? null
                      : () => run(() => chooseImage()),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(t('ছবি যোগ করুন', 'Add image')),
                ),
                const SizedBox(height: 24),
                Text(
                  t('সেবার ভিডিও', 'Service video'),
                  style: theme.textTheme.titleLarge,
                ),
                if (video != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.video_file_outlined),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${status(video!['approval'])} · ${videoStatus(video!['status'])}',
                                ),
                              ),
                            ],
                          ),
                          if (video!['error'] != null)
                            Text(video!['error'].toString()),
                          if (video!['approvalNote'] != null)
                            Text(video!['approvalNote'].toString()),
                          Wrap(
                            children: [
                              TextButton.icon(
                                onPressed: busy ? null : () => run(playVideo),
                                icon: const Icon(Icons.play_arrow),
                                label: Text(t('প্রিভিউ', 'Preview')),
                              ),
                              TextButton(
                                onPressed: busy ? null : () => run(removeVideo),
                                child: Text(
                                  t('সরান', 'Remove'),
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => run(chooseVideo),
                  icon: const Icon(Icons.video_library_outlined),
                  label: Text(
                    video == null
                        ? t('ভিডিও যোগ করুন', 'Add video')
                        : t('ভিডিও বদলান', 'Replace video'),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: Text(
                    widget.optionalStep
                        ? t('সম্পন্ন / পরে করব', 'Done / do later')
                        : t('সম্পন্ন', 'Done'),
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
