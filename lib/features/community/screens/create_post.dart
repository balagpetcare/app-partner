import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'schedule_post.dart';

/// Media attachment being composed/uploaded in the create-post screen.
class CommunityComposeMedia {
  const CommunityComposeMedia.photo(this.bytes, this.mime)
    : kind = 'photo',
      file = null;
  const CommunityComposeMedia.video(this.file)
    : kind = 'video',
      bytes = null,
      mime = null;

  final String kind;
  final List<int>? bytes;
  final String? mime;
  final PlatformFile? file;
}

/// Create (or edit) a post (design 12): text, photos up to 10 or one video,
/// tags, audience, comment/sharing switches, schedule and draft. Each media
/// item uploads as soon as it is picked and shows its own progress.
class PartnerCreatePostScreen extends StatefulWidget {
  const PartnerCreatePostScreen({
    super.key,
    required this.api,
    this.draftPost,
    this.initialMedia = const [],
  });
  final PartnerCommunityApi api;
  final CommunityPost? draftPost;
  final List<CommunityComposeMedia> initialMedia;

  @override
  State<PartnerCreatePostScreen> createState() =>
      _PartnerCreatePostScreenState();
}

class _PartnerCreatePostScreenState extends State<PartnerCreatePostScreen> {
  static const _tagOptions = <String, String>{
    'CATTLE': 'গরু',
    'GOAT': 'ছাগল',
    'POULTRY': 'মুরগি',
    'DUCK': 'হাঁস',
    'PET': 'পোষা প্রাণী',
    'FEED': 'খাবার',
    'GENERAL': 'সাধারণ',
  };
  static const _maxTextLength = 2000;

  final TextEditingController _body = TextEditingController();
  final List<_Attachment> _media = [];
  final Set<String> _tags = {};
  final List<String> _clientPostIds = [];

  String _audience = 'EVERYONE';
  bool _commentsEnabled = true;
  bool _sharingEnabled = true;
  bool _draft = false;
  DateTime? _scheduledAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final draft = widget.draftPost;
    if (draft != null) {
      _body.text = draft.bodyText ?? '';
      _tags.addAll(draft.tags);
      _audience = draft.audience;
      _commentsEnabled = draft.commentsEnabled;
      _sharingEnabled = draft.sharingEnabled;
      _scheduledAt = draft.scheduledAt;
      if (draft.status == 'DRAFT') _draft = true;
      for (final m in draft.media) {
        _media.add(
          _Attachment.existing(
            kind: m.kind,
            mediaAssetId: m.mediaAssetId ?? m.id,
          ),
        );
      }
    }
    for (final media in widget.initialMedia) {
      final attachment = media.kind == 'photo'
          ? _Attachment.photo(bytes: media.bytes!, mime: media.mime!)
          : _Attachment.video(file: media.file!);
      _media.add(attachment);
      _upload(attachment);
    }
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  String _newClientPostId() {
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    _clientPostIds.add(id);
    return id;
  }

  Future<void> _pickPhotos() async {
    if (_saving) return;
    if (_media.any((m) => m.kind == 'video')) {
      _snack('একটি পোস্টে ছবি অথবা একটি ভিডিও থাকতে পারে।');
      return;
    }
    final remaining = 10 - _media.where((m) => m.kind == 'photo').length;
    if (remaining <= 0) {
      _snack('সর্বোচ্চ ১০টি ছবি যোগ করা যাবে।');
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );
      if (result == null || !mounted) return;
      final files = result.files.take(remaining).toList();
      for (final file in files) {
        final bytes = file.bytes;
        if (bytes == null) continue;
        final mime = switch (file.extension?.toLowerCase()) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => 'image/jpeg',
        };
        final attachment = _Attachment.photo(bytes: bytes, mime: mime);
        setState(() => _media.add(attachment));
        _upload(attachment);
      }
    } catch (_) {
      _snack('ছবি বাছাই করা যায়নি।');
    }
  }

  Future<void> _pickVideo() async {
    if (_saving) return;
    if (_media.any((m) => m.kind == 'photo')) {
      _snack('একটি পোস্টে ছবি অথবা একটি ভিডিও থাকতে পারে।');
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final attachment = _Attachment.video(file: file);
      setState(() => _media.add(attachment));
      _upload(attachment);
    } catch (_) {
      _snack('ভিডিও বাছাই করা যায়নি।');
    }
  }

  Future<void> _upload(_Attachment attachment) async {
    setState(() {
      attachment.uploading = true;
      attachment.error = null;
      attachment.progress = 0.08;
    });
    _tick(attachment);
    try {
      final id = attachment.kind == 'photo'
          ? await widget.api.uploadPhoto(attachment.bytes!, attachment.mime!)
          : await widget.api.uploadVideo(attachment.file!);
      if (!mounted) return;
      setState(() {
        attachment.uploading = false;
        attachment.progress = 1;
        attachment.mediaAssetId = id;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        attachment.uploading = false;
        attachment.error = 'আপলোড ব্যর্থ হয়েছে';
      });
    }
  }

  void _tick(_Attachment attachment) {
    Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (!mounted || !attachment.uploading) {
        timer.cancel();
        return;
      }
      setState(() {
        attachment.progress = (attachment.progress + 0.05)
            .clamp(0.0, 0.92)
            .toDouble();
      });
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _pickSchedule() async {
    final picked = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute<DateTime>(
        builder: (_) => CommunitySchedulePostScreen(initial: _scheduledAt),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _scheduledAt = picked;
        _draft = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final text = _body.text.trim();
    final uploading = _media.where((m) => m.uploading).toList();
    if (uploading.isNotEmpty) {
      _snack('ছবি/ভিডিও আপলোড শেষ হওয়া পর্যন্ত অপেক্ষা করুন।');
      return;
    }
    final failed = _media.where((m) => m.error != null).toList();
    if (failed.isNotEmpty) {
      _snack('ব্যর্থ আপলোড সরিয়ে আবার চেষ্টা করুন।');
      return;
    }
    if (text.isEmpty && _media.every((m) => m.mediaAssetId == null)) {
      _snack('কিছু লিখুন অথবা একটি মিডিয়া যোগ করুন।');
      return;
    }
    if (text.length > _maxTextLength) {
      _snack('সর্বোচ্চ ${bnNum(_maxTextLength)} অক্ষর লেখা যাবে।');
      return;
    }
    setState(() => _saving = true);
    final mediaAssetIds = _media
        .map((m) => m.mediaAssetId)
        .whereType<String>()
        .toList();
    try {
      final draft = widget.draftPost;
      if (draft != null) {
        await widget.api.updatePost(
          draft.id,
          bodyText: text,
          audience: _audience,
          commentsEnabled: _commentsEnabled,
          sharingEnabled: _sharingEnabled,
          scheduledAt: _scheduledAt,
          tags: _tags.toList(),
          mediaAssetIds: mediaAssetIds.isEmpty ? null : mediaAssetIds,
        );
        _snack('পোস্টটি হালনাগাদ হয়েছে।');
      } else {
        await widget.api.createPost(
          bodyText: text,
          mediaAssetIds: mediaAssetIds,
          tags: _tags.toList(),
          scheduledAt: _scheduledAt,
          draft: _draft,
          audience: _audience,
          commentsEnabled: _commentsEnabled,
          sharingEnabled: _sharingEnabled,
          clientPostId: _newClientPostId(),
        );
        _snack(
          _scheduledAt != null
              ? 'পোস্টটি নির্ধারিত সময়ে প্রকাশিত হবে।'
              : _draft
              ? 'খসড়া সংরক্ষণ হয়েছে।'
              : 'পোস্টটি প্রকাশিত হয়েছে।',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _snack('পোস্টটি পাঠানো যায়নি। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final textLength = _body.text.length;
    final characterCount = '$textLength/${bnNum(_maxTextLength)}';
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.draftPost != null ? 'পোস্ট সম্পাদনা' : 'নতুন পোস্ট',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('প্রকাশ'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _body,
                  maxLines: 6,
                  minLines: 3,
                  maxLength: _maxTextLength,
                  decoration: InputDecoration(
                    hintText: 'কী নিয়ে কথা বলতে চান?',
                    border: InputBorder.none,
                    counterText: characterCount,
                  ),
                ),
                if (_media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final media in _media)
                        _MediaTile(
                          attachment: media,
                          onRemove: () => setState(() => _media.remove(media)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    _IconChip(
                      icon: CommunityIcons.photo,
                      label: 'ছবি',
                      onTap: _pickPhotos,
                    ),
                    const SizedBox(width: 8),
                    _IconChip(
                      icon: CommunityIcons.video,
                      label: 'ভিডিও',
                      onTap: _pickVideo,
                    ),
                    const Spacer(),
                    Text(
                      '${bnNum(_media.length)}/১০',
                      style: TextStyle(fontSize: 12.5, color: colors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'ট্যাগ',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: colors.ink,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _tagOptions.entries)
                CommunityChoiceChip(
                  label: entry.value,
                  selected: _tags.contains(entry.key),
                  onTap: () => setState(() {
                    if (_tags.contains(entry.key)) {
                      _tags.remove(entry.key);
                    } else if (_tags.length < 3) {
                      _tags.add(entry.key);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SwitchListTile(
                    value: _commentsEnabled,
                    onChanged: (v) => setState(() => _commentsEnabled = v),
                    title: const Text('মন্তব্য সক্রিয়'),
                    secondary: Icon(
                      CommunityIcons.comment,
                      color: colors.primary,
                    ),
                  ),
                  Divider(height: 1, color: colors.line),
                  SwitchListTile(
                    value: _sharingEnabled,
                    onChanged: (v) => setState(() => _sharingEnabled = v),
                    title: const Text('শেয়ার সক্রিয়'),
                    secondary: Icon(
                      CommunityIcons.share,
                      color: colors.primary,
                    ),
                  ),
                  Divider(height: 1, color: colors.line),
                  SwitchListTile(
                    value: _draft,
                    onChanged: _scheduledAt != null
                        ? null
                        : (v) => setState(() => _draft = v),
                    title: const Text('খসড়া হিসাবে সংরক্ষণ'),
                    secondary: Icon(
                      CommunityIcons.draft,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'দর্শক',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: colors.ink,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _AudienceChip(
                  label: 'সবাই',
                  selected: _audience == 'EVERYONE',
                  onTap: () => setState(() => _audience = 'EVERYONE'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _AudienceChip(
                  label: 'শুধু ফলোয়ার',
                  selected: _audience == 'FOLLOWERS',
                  onTap: () => setState(() => _audience = 'FOLLOWERS'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(CommunityIcons.clock, color: colors.primary),
                    title: const Text('প্রকাশের সময়'),
                    subtitle: Text(
                      _scheduledAt != null
                          ? '${bnDate(_scheduledAt)} • ${bnTime(_scheduledAt)}'
                          : 'এখনই প্রকাশ হবে',
                      style: TextStyle(
                        color: _scheduledAt != null
                            ? colors.primaryDark
                            : colors.muted,
                        fontWeight: _scheduledAt != null
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: _scheduledAt == null
                          ? null
                          : () => setState(() => _scheduledAt = null),
                    ),
                    onTap: _pickSchedule,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Attachment {
  _Attachment.photo({required this.bytes, required this.mime})
    : kind = 'photo',
      file = null;
  _Attachment.video({required this.file})
    : kind = 'video',
      bytes = null,
      mime = null;
  _Attachment.existing({required this.kind, required this.mediaAssetId})
    : bytes = null,
      mime = null,
      file = null;

  final String kind;
  final List<int>? bytes;
  final String? mime;
  final PlatformFile? file;
  String? mediaAssetId;
  double progress = 0;
  bool uploading = false;
  Object? error;
  bool get ready => !uploading && error == null && mediaAssetId != null;
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({required this.attachment, required this.onRemove});
  final _Attachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final uploading = attachment.uploading;
    final failed = attachment.error != null;
    return Container(
      width: 96,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: failed ? colors.likeRed : colors.line),
      ),
      child: Column(
        children: [
          Icon(
            attachment.kind == 'photo'
                ? CommunityIcons.photo
                : CommunityIcons.video,
            size: 32,
            color: failed ? colors.likeRed : colors.primary,
          ),
          const SizedBox(height: 6),
          if (uploading)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: attachment.progress,
                minHeight: 4,
                backgroundColor: colors.primaryLight,
              ),
            )
          else if (failed)
            Text(
              attachment.error.toString(),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: colors.likeRed),
            )
          else
            Text(
              'প্রস্তুত',
              style: TextStyle(fontSize: 11, color: colors.okInk),
            ),
          IconButton(
            onPressed: onRemove,
            icon: Icon(Icons.close_rounded, size: 16, color: colors.muted),
            visualDensity: VisualDensity.compact,
            tooltip: 'সরান',
          ),
        ],
      ),
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.primaryLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.primaryDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AudienceChip extends StatelessWidget {
  const _AudienceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? colors.primary : colors.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : colors.ink,
          ),
        ),
      ),
    );
  }
}
