import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart'
    show publicMediaImage, serviceDescriptionPlain;

/// Preview catalog defaults and configure the provider's own offering.
class ServiceConfiguration extends StatefulWidget {
  const ServiceConfiguration({
    super.key,
    required this.catalog,
    required this.baseUrl,
    required this.english,
    this.offering,
    this.species,
    this.instantPermission,
    this.onManageMedia,
    this.onAddImage,
    this.onAddVideo,
    this.onPlayVideo,
  });

  final Map catalog;
  final Map? offering;

  /// The one species this gig is for: `{code, labelBn, labelEn}`.
  final Map? species;

  /// Whether the admin allows instant calls. Null hides the booking options.
  final bool? instantPermission;
  final String baseUrl;
  final bool english;
  final VoidCallback? onManageMedia;
  final Future<bool> Function()? onAddImage;
  final Future<bool> Function()? onAddVideo;
  final Future<void> Function(String)? onPlayVideo;

  @override
  State<ServiceConfiguration> createState() => _ServiceConfigurationState();
}

class _ServiceConfigurationState extends State<ServiceConfiguration> {
  late final TextEditingController price,
      instantPrice,
      duration,
      description,
      includes;
  late final String initialDescription,
      initialIncludes,
      priceInitial,
      instantInitial,
      durationInitial;
  String? error;
  bool uploading = false;
  bool scheduled = true;
  bool instant = false;
  bool imageSubmitted = false;
  bool videoSubmitted = false;
  String t(String bn, String en) => widget.english ? en : bn;

  /// Editing keeps both fees visible; booking options are switched on the card.
  bool get showInstantFee =>
      widget.instantPermission == true && (instant || widget.offering != null);
  bool get showFee => widget.offering != null || scheduled || !instant;

  @override
  void initState() {
    super.initState();
    final c = widget.catalog;
    final o = widget.offering;
    final pending = o?['pendingEdit'] as Map?;
    initialDescription = serviceDescriptionPlain(
      (pending?['description'] ?? o?['description'] ?? c['description'])
          ?.toString(),
    );
    initialIncludes =
        (((pending?['includes'] ?? o?['includes'] ?? c['includes']) as List?) ??
                [])
            .whereType<String>()
            .join('\n');
    price = TextEditingController(
      text:
          pending?['priceBdt']?.toString() ??
          o?['priceBdt']?.toString() ??
          c['minPriceBdt']?.toString() ??
          '',
    );
    duration = TextEditingController(
      text:
          pending?['durationMinutes']?.toString() ??
          o?['durationMinutes']?.toString() ??
          c['suggestedDurationMinutes']?.toString() ??
          '',
    );
    instantPrice = TextEditingController(
      text:
          pending?['instantPriceBdt']?.toString() ??
          o?['instantPriceBdt']?.toString() ??
          price.text,
    );
    priceInitial = price.text;
    instantInitial = instantPrice.text;
    durationInitial = duration.text;
    description = TextEditingController(text: initialDescription);
    includes = TextEditingController(text: initialIncludes);
  }

  @override
  void dispose() {
    for (final c in [price, instantPrice, duration, description, includes]) {
      c.dispose();
    }
    super.dispose();
  }

  String normalizeDigits(String value) {
    var result = value.trim();
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(String.fromCharCode(0x09e6 + i), '$i');
    }
    return result;
  }

  void submit() {
    final instantAmount = double.tryParse(normalizeDigits(instantPrice.text));
    final amount = showFee
        ? double.tryParse(normalizeDigits(price.text))
        : instantAmount;
    final minutes = duration.text.trim().isEmpty
        ? null
        : int.tryParse(normalizeDigits(duration.text));
    final min = double.tryParse(
      widget.catalog['minPriceBdt']?.toString() ?? '',
    );
    final max = double.tryParse(
      widget.catalog['maxPriceBdt']?.toString() ?? '',
    );
    final points = includes.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (amount == null ||
        !amount.isFinite ||
        amount < 0 ||
        (min != null && amount < min) ||
        (max != null && amount > max) ||
        (showInstantFee &&
            (instantAmount == null ||
                !instantAmount.isFinite ||
                instantAmount <= 0 ||
                (min != null && instantAmount < min) ||
                (max != null && instantAmount > max))) ||
        (duration.text.trim().isNotEmpty &&
            (minutes == null || minutes < 5 || minutes > 1440)) ||
        (widget.instantPermission != null && !scheduled && !instant) ||
        points.length > 10 ||
        points.any((s) => s.length > 80) ||
        description.text.length > 3000) {
      setState(
        () => error = t(
          'ফি, সময়, বুকিংয়ের ধরন ও বিবরণ যাচাই করুন। প্রতিটি পয়েন্ট সর্বোচ্চ ৮০ অক্ষর।',
          'Check the fee, duration and description. Each item can contain 80 characters.',
        ),
      );
      return;
    }
    final result = <String, dynamic>{};
    if (widget.offering == null ||
        amount != double.tryParse(normalizeDigits(priceInitial))) {
      result['priceBdt'] = amount;
    }
    if (showInstantFee &&
        (widget.offering == null ||
            instantAmount != double.tryParse(normalizeDigits(instantInitial)))) {
      result['instantPriceBdt'] = instantAmount;
    }
    if (minutes != null &&
        (widget.offering == null || minutes.toString() != durationInitial)) {
      result['durationMinutes'] = minutes;
    }
    if (description.text.trim() != initialDescription) {
      result['description'] = description.text.trim();
    }
    if (includes.text.trim() != initialIncludes) {
      result['includes'] = points;
    }
    if (widget.offering == null) {
      result['catalogId'] = widget.catalog['id'];
      if (widget.species != null) result['species'] = widget.species!['code'];
      if (widget.instantPermission != null) {
        result['bookingModes'] = [
          if (scheduled) 'SCHEDULED',
          if (instant) 'INSTANT',
        ];
      }
    }
    Navigator.of(context).pop(result.isEmpty ? null : result);
  }

  Widget _feeField(TextEditingController controller, String label) {
    final min = widget.catalog['minPriceBdt'];
    final max = widget.catalog['maxPriceBdt'];
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        helperText: min != null && max != null ? '$min – $max' : null,
      ),
    );
  }

  void openImage(String path) {
    final uri = Uri.parse(widget.baseUrl).resolve(path);
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: t('বন্ধ করুন', 'Close'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image(
                  image: publicMediaImage(uri.toString()),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.catalog;
    final theme = Theme.of(context);
    final ownImages =
        (widget.onManageMedia == null
                ? (widget.offering?['images'] as List? ?? [])
                : [])
            .whereType<Map>()
            .where((i) => i['approval'] == 'APPROVED')
            .map((i) => i['url'])
            .whereType<String>()
            .toList();
    final images = ownImages.isNotEmpty
        ? ownImages
        : (c['images'] as List? ?? [if (c['coverUrl'] is String) c['coverUrl']])
              .whereType<String>()
              .toList();
    final title =
        (widget.offering ?? c)['title']?.toString() ??
        c['titleBn']?.toString() ??
        '';
    return Scaffold(
      appBar: AppBar(title: Text(t('সেবার সেটআপ', 'Service setup'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.species != null)
                  Text(
                    widget.species![widget.english ? 'labelEn' : 'labelBn']
                            ?.toString() ??
                        '',
                    style: theme.textTheme.headlineSmall,
                  ),
                Text(
                  title,
                  style: widget.species == null
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'ক্যাটালগের তথ্য দেখে নিজের সেবার বিবরণ ও ফি সাজান। প্রকাশের আগে অনুমোদন লাগতে পারে।',
                    'Review the catalog and customize your service details and fee. Publication may require approval.',
                  ),
                ),
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    t('সেবার ছবি', 'Service images'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 100,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: images.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => InkWell(
                        onTap: () => openImage(images[i]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image(
                            image: publicMediaImage(
                              Uri.parse(widget.baseUrl)
                                  .resolve(images[i])
                                  .toString(),
                            ),
                            width: 132,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(
                              width: 132,
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (widget.onManageMedia != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: OutlinedButton.icon(
                      onPressed: widget.onManageMedia,
                      icon: const Icon(Icons.perm_media_outlined),
                      label: Text(
                        t(
                          'নিজস্ব ছবি ও ভিডিও পরিচালনা',
                          'Manage personal media',
                        ),
                      ),
                    ),
                  ),
                if (widget.onAddImage != null)
                  OutlinedButton.icon(
                    onPressed: uploading
                        ? null
                        : () async {
                            setState(() => uploading = true);
                            final ok = await widget.onAddImage!();
                            if (!mounted) return;
                            setState(() {
                              uploading = false;
                              imageSubmitted = ok;
                            });
                          },
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(t('নিজের ছবি যোগ করুন', 'Add your own image')),
                  ),
                if (imageSubmitted)
                  Text(
                    t(
                      'ছবি অনুমোদনের জন্য জমা হয়েছে।',
                      'Image submitted for review.',
                    ),
                  ),
                if (widget.onAddVideo != null)
                  OutlinedButton.icon(
                    onPressed: uploading
                        ? null
                        : () async {
                            setState(() => uploading = true);
                            final ok = await widget.onAddVideo!();
                            if (!mounted) return;
                            setState(() {
                              uploading = false;
                              videoSubmitted = ok;
                            });
                          },
                    icon: const Icon(Icons.video_file_outlined),
                    label: Text(
                      t('নিজের ভিডিও যোগ করুন', 'Add your own video'),
                    ),
                  ),
                if (videoSubmitted)
                  Text(
                    t(
                      'ভিডিও প্রসেসিং ও অনুমোদনের জন্য জমা হয়েছে।',
                      'Video submitted for processing and review.',
                    ),
                  ),
                if ((widget.onManageMedia == null &&
                        (widget.offering?['video'] as Map?)?['approval'] ==
                            'APPROVED') ||
                    c['hasVideo'] == true)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.video_library_outlined),
                    trailing: widget.onPlayVideo == null
                        ? null
                        : IconButton(
                            tooltip: t('ভিডিও দেখুন', 'Play video'),
                            icon: const Icon(Icons.play_circle_outline),
                            onPressed: () {
                              final own = widget.onManageMedia == null
                                  ? (widget.offering?['video'] as Map?)
                                  : null;
                              final id =
                                  own?['approval'] == 'APPROVED' &&
                                      own?['status'] == 'READY'
                                  ? own!['assetId']
                                  : c['videoAssetId'];
                              if (id is String) widget.onPlayVideo!(id);
                            },
                          ),
                    title: Text(
                      t('ক্যাটালগ ভিডিও সংযুক্ত', 'Catalog video attached'),
                    ),
                    subtitle: c['videoDurationSec'] == null
                        ? null
                        : Text('${c['videoDurationSec']} s'),
                  ),
                const SizedBox(height: 16),
                if (widget.instantPermission != null &&
                    widget.offering == null) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t('শিডিউল নিন', 'Scheduled')),
                    value: scheduled,
                    onChanged: (v) => setState(() => scheduled = v == true),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t('এখনই কল', 'Instant call')),
                    subtitle: widget.instantPermission!
                        ? null
                        : Text(
                            t(
                              'অ্যাডমিনের অনুমতি লাগবে',
                              'Admin permission required',
                            ),
                          ),
                    value: instant,
                    onChanged: widget.instantPermission!
                        ? (v) => setState(() => instant = v == true)
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                if (showFee) ...[
                  _feeField(
                    price,
                    widget.instantPermission == null
                        ? t('ফি (টাকা)', 'Fee (BDT)')
                        : t('শিডিউলের ফি (টাকা)', 'Scheduled fee (BDT)'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (showInstantFee) ...[
                  _feeField(
                    instantPrice,
                    t('এখনই কলের ফি (টাকা)', 'Instant call fee (BDT)'),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: duration,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t('সময়কাল (মিনিট)', 'Duration (minutes)'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: description,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    labelText: t('সেবার বিবরণ', 'Service description'),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: includes,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    labelText: t('অন্তর্ভুক্ত বিষয়', 'What is included'),
                    helperText: t(
                      'প্রতি লাইনে একটি বিষয় লিখুন।',
                      'Enter one item per line.',
                    ),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'খালি রাখলে ক্যাটালগের ডিফল্ট তথ্য ব্যবহৃত হবে।',
                    'Empty fields inherit the catalog defaults.',
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: submit,
                  child: Text(t('সংরক্ষণ করুন', 'Save service')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
