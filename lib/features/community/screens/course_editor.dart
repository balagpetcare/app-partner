import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'lesson_player.dart';

/// Course editor (design 04/doctor side): fields, cover, lessons with video
/// upload and progress, free/paid, order, submit and archive. A published
/// course whose lessons changed waits for review alone (`reviewNote`).
class PartnerCourseBuilderScreen extends StatefulWidget {
  const PartnerCourseBuilderScreen({
    super.key,
    required this.api,
    this.courseId,
  });
  final PartnerCommunityApi api;
  final String? courseId;

  @override
  State<PartnerCourseBuilderScreen> createState() =>
      _PartnerCourseBuilderScreenState();
}

class _PartnerCourseBuilderScreenState
    extends State<PartnerCourseBuilderScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _price = TextEditingController();

  Future<CommunityCourse>? _loadFuture;
  List<CommunityLesson>? _lessons;
  String? _courseId;
  String? _coverAssetId;
  bool _free = false;
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final id = widget.courseId;
    if (id == null) {
      _free = true;
      _loaded = true;
    } else {
      _loadFuture = widget.api.course(id);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    super.dispose();
  }

  void _load(CommunityCourse course) {
    _courseId = course.id;
    _title.text = course.title;
    _description.text = course.description;
    _price.text = course.priceBdt <= 0 ? '' : '${course.priceBdt}';
    _free = course.priceBdt <= 0;
    _coverAssetId = course.coverUrl != null ? null : null;
    _lessons = [...course.lessons];
    _loaded = true;
  }

  Future<void> _pickCover() async {
    if (_busy) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) return;
      final mime = switch (file.extension?.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      setState(() => _busy = true);
      final id = await widget.api.uploadPhoto(bytes, mime);
      if (!mounted) return;
      setState(() {
        _coverAssetId = id;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('কভার আপলোড করা যায়নি।');
    }
  }

  Future<void> _addLesson() async {
    final result = await showDialog<CommunityLesson>(
      context: context,
      builder: (_) =>
          _LessonDialog(api: widget.api, courseId: _courseId, saving: _busy),
    );
    if (result != null && mounted) {
      setState(() => (_lessons ??= []).add(result));
      if (_courseId != null && _courseId!.isNotEmpty) {
        try {
          await widget.api.orderLessons(
            _courseId!,
            _lessons!.map((l) => l.id).toList(),
          );
        } catch (_) {}
      }
    }
  }

  Future<void> _editLesson(CommunityLesson lesson) async {
    final result = await showDialog<CommunityLesson>(
      context: context,
      builder: (_) =>
          _LessonDialog(api: widget.api, courseId: _courseId, lesson: lesson),
    );
    if (result != null && mounted) {
      setState(() {
        final index = _lessons!.indexWhere((l) => l.id == lesson.id);
        if (index >= 0) _lessons![index] = result;
      });
    }
  }

  Future<void> _watchLesson(CommunityLesson lesson) async {
    final courseId = _courseId;
    if (courseId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LessonPlayerScreen(
          api: widget.api,
          courseId: courseId,
          lesson: lesson,
        ),
      ),
    );
  }

  Future<void> _deleteLesson(CommunityLesson lesson) async {
    if (_courseId == null) {
      setState(() => _lessons!.removeWhere((l) => l.id == lesson.id));
      return;
    }
    try {
      await widget.api.deleteLesson(_courseId!, lesson.id);
      if (mounted) {
        setState(() => _lessons!.removeWhere((l) => l.id == lesson.id));
      }
    } catch (_) {
      if (mounted) _snack('পাঠটি মুছে ফেলা যায়নি।');
    }
  }

  Future<void> _moveLesson(int index, int delta) async {
    final lessons = _lessons;
    if (lessons == null) return;
    final target = index + delta;
    if (target < 0 || target >= lessons.length) return;
    setState(() {
      final lesson = lessons.removeAt(index);
      lessons.insert(target, lesson);
    });
    final id = _courseId;
    if (id != null) {
      try {
        await widget.api.orderLessons(id, lessons.map((l) => l.id).toList());
      } catch (_) {}
    }
  }

  Future<void> _save({required bool submit}) async {
    if (_busy) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      _snack('কোর্সের নাম লিখুন।');
      return;
    }
    final price = _free ? 0 : int.tryParse(_price.text.trim()) ?? 0;
    setState(() => _busy = true);
    try {
      final id = _courseId;
      CommunityCourse course;
      if (id == null) {
        course = await widget.api.createCourse(
          title: title,
          description: _description.text.trim(),
          priceBdt: price,
          coverAssetId: _coverAssetId,
        );
        _courseId = course.id;
      } else {
        course = await widget.api.updateCourse(
          id,
          title: title,
          description: _description.text.trim(),
          priceBdt: price,
          coverAssetId: _coverAssetId,
        );
      }
      if (submit &&
          (course.lessons.isNotEmpty || (_lessons?.isNotEmpty ?? false))) {
        await widget.api.submitCourse(course.id);
      }
      if (!mounted) return;
      _snack(
        submit
            ? 'কোর্সটি যাচাইয়ের জন্য পাঠানো হয়েছে।'
            : 'কোর্সটি সংরক্ষণ হয়েছে।',
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _snack('কোর্সটি সংরক্ষণ করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    final id = _courseId;
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.archiveCourse(id);
      if (!mounted) return;
      _snack('কোর্সটি আর্কাইভ হয়েছে।');
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _snack('আর্কাইভ করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final future = _loadFuture;
    final Widget body;
    if (future != null) {
      body = CommunityAsyncView<CommunityCourse>(
        future: future,
        onRetry: () => setState(() {
          _loadFuture = widget.api.course(widget.courseId!);
        }),
        empty: const CommunityEmptyView(message: 'কোর্স পাওয়া যায়নি'),
        builder: (context, course) {
          if (!_loaded) _load(course);
          return _form(colors);
        },
      );
    } else {
      body = _form(colors);
    }
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.courseId == null ? 'নতুন কোর্স' : 'কোর্স সম্পাদনা',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _save(submit: false),
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.save_outlined),
        label: const Text('সংরক্ষণ'),
      ),
      body: body,
    );
  }

  Widget _form(CommunityColors colors) {
    if (!_loaded) return const CommunityLoadingView();
    final published = _lessons?.isNotEmpty == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        TextField(
          controller: _title,
          decoration: const InputDecoration(
            labelText: 'কোর্সের নাম',
            hintText: 'যেমন: গবাদি পশুর পুষ্টি',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'বিবরণ',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.line),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                SwitchListTile(
                  value: _free,
                  onChanged: (v) => setState(() => _free = v),
                  title: const Text('ফ্রি কোর্স'),
                  secondary: Icon(CommunityIcons.course, color: colors.primary),
                ),
                if (!_free) ...[
                  Divider(height: 1, color: colors.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: TextField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'মূল্য (৳)',
                        prefixText: '৳ ',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _busy ? null : _pickCover,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 120,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.line),
            ),
            child: _coverAssetId == null
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(CommunityIcons.photo, color: colors.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'কভার ছবি যোগ করুন',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  )
                : Center(
                    child: Text(
                      'কভার আপলোড হয়েছে ✓',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: colors.okInk,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'পাঠসমূহ',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _addLesson,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('পাঠ যোগ করুন'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_lessons == null || _lessons!.isEmpty)
          const CommunityEmptyView(
            message: 'কোনো পাঠ নেই। পাঠ যোগ করে ভিডিও আপলোড করুন।',
            icon: CommunityIcons.video,
          )
        else
          for (var i = 0; i < _lessons!.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _LessonRow(
                lesson: _lessons![i],
                index: i,
                count: _lessons!.length,
                onWatch: _courseId == null ? null : () => _watchLesson(_lessons![i]),
                onEdit: () => _editLesson(_lessons![i]),
                onDelete: () => _deleteLesson(_lessons![i]),
                onMoveUp: i == 0 ? null : () => _moveLesson(i, -1),
                onMoveDown: i == _lessons!.length - 1
                    ? null
                    : () => _moveLesson(i, 1),
              ),
            ),
        const SizedBox(height: 8),
        if (_courseId != null) ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _save(submit: true),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    published ? 'যাচাইয়ের জন্য পাঠান' : 'যাচাইয়ের জন্য পাঠান',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _archive,
            child: Text(
              'আর্কাইভ করুন',
              style: TextStyle(color: colors.likeRed),
            ),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed: _busy ? null : () => _save(submit: true),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('সংরক্ষণ করে যাচাইয়ের জন্য পাঠান'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    required this.lesson,
    required this.index,
    required this.count,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
    this.onWatch,
  });
  final CommunityLesson lesson;
  final int index;
  final int count;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onWatch;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        children: [
          Column(
            children: [
              IconButton(
                onPressed: onMoveUp,
                icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
              IconButton(
                onPressed: onMoveDown,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${bnNum(index + 1)}. ${lesson.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lesson.isFree ? 'ফ্রি পাঠ' : 'প্রিমিয়াম পাঠ',
                  style: TextStyle(fontSize: 12.5, color: colors.muted),
                ),
                if (lesson.videoStatus == 'PROCESSING')
                  Text(
                    'ভিডিও প্রক্রিয়াধীন…',
                    style: TextStyle(fontSize: 12, color: colors.warnInk),
                  ),
              ],
            ),
          ),
          if (onWatch != null)
            IconButton(
              onPressed: onWatch,
              icon: Icon(Icons.play_circle_outline_rounded, size: 22, color: colors.primary),
              tooltip: 'পাঠ দেখুন',
            ),
          IconButton(
            onPressed: onEdit,
            icon: Icon(CommunityIcons.settings, size: 20, color: colors.muted),
            tooltip: 'সম্পাদনা',
          ),
          IconButton(
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: colors.likeRed,
            ),
            tooltip: 'মুছুন',
          ),
        ],
      ),
    );
  }
}

class _LessonDialog extends StatefulWidget {
  const _LessonDialog({
    required this.api,
    this.courseId,
    this.lesson,
    this.saving = false,
  });
  final PartnerCommunityApi api;
  final String? courseId;
  final CommunityLesson? lesson;
  final bool saving;

  @override
  State<_LessonDialog> createState() => _LessonDialogState();
}

class _LessonDialogState extends State<_LessonDialog> {
  final TextEditingController _title = TextEditingController();
  bool _free = false;
  bool _uploading = false;
  double _progress = 0;
  String? _mediaAssetId;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final lesson = widget.lesson;
    if (lesson != null) {
      _title.text = lesson.title;
      _free = lesson.isFree;
      _mediaAssetId = lesson.mediaAssetId;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    if (_uploading) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      setState(() {
        _uploading = true;
        _error = null;
        _progress = 0.08;
      });
      _tick();
      try {
        final id = await widget.api.uploadVideo(file);
        if (!mounted) return;
        setState(() {
          _uploading = false;
          _progress = 1;
          _mediaAssetId = id;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _uploading = false;
          _error = 'ভিডিও আপলোড ব্যর্থ হয়েছে';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'ভিডিও বাছাই করা যায়নি');
    }
  }

  void _tick() {
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted || !_uploading) return;
      setState(
        () => _progress = (_progress + 0.05).clamp(0.0, 0.92).toDouble(),
      );
      _tick();
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'পাঠের নাম লিখুন');
      return;
    }
    if (_mediaAssetId == null) {
      setState(() => _error = 'ভিডিও আপলোড করুন');
      return;
    }
    final lesson = widget.lesson;
    final courseId = widget.courseId;
    if (courseId == null) {
      // New course: no course id yet — keep the lesson local.
      setState(() => _error = 'আগে কোর্স সংরক্ষণ করুন');
      return;
    }
    try {
      if (lesson == null) {
        await widget.api.createLesson(
          courseId,
          title: title,
          mediaAssetId: _mediaAssetId!,
          isFree: _free,
        );
      } else {
        await widget.api.updateLesson(
          courseId,
          lesson.id,
          title: title,
          mediaAssetId: _mediaAssetId,
          isFree: _free,
        );
      }
      final saved = CommunityLesson(
        id: lesson?.id ?? 'local-${DateTime.now().microsecondsSinceEpoch}',
        courseId: courseId,
        title: title,
        sortOrder: lesson?.sortOrder ?? 0,
        mediaAssetId: _mediaAssetId,
        isFree: _free,
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (_) {
      if (mounted) setState(() => _error = 'পাঠটি সংরক্ষণ করা যায়নি');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      title: Text(widget.lesson == null ? 'নতুন পাঠ' : 'পাঠ সম্পাদনা'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'পাঠের নাম'),
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _free,
              onChanged: (v) => setState(() => _free = v),
              title: const Text('ফ্রি পাঠ'),
            ),
            const SizedBox(height: 8),
            if (_mediaAssetId != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.okBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'ভিডিও প্রস্তুত ✓',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.okInk,
                  ),
                ),
              )
            else if (_uploading)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 6,
                      backgroundColor: colors.primaryLight,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'ভিডিও আপলোড হচ্ছে…',
                    style: TextStyle(fontSize: 12.5, color: colors.muted),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _pickVideo,
                  icon: Icon(CommunityIcons.video, size: 18),
                  label: const Text('ভিডিও আপলোড করুন'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.primary),
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error.toString(),
                style: TextStyle(color: colors.likeRed, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('বাতিল'),
        ),
        FilledButton(
          onPressed: _uploading ? null : _save,
          style: FilledButton.styleFrom(backgroundColor: colors.primary),
          child: const Text('সংরক্ষণ'),
        ),
      ],
    );
  }
}
