import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'course_editor.dart';

/// Doctor course list (`GET /doctor/courses`, design 04). Shows status,
/// free/paid and review notes; tap opens the editor; the FAB creates a course.
class PartnerCoursesScreen extends StatefulWidget {
  const PartnerCoursesScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerCoursesScreen> createState() => _PartnerCoursesScreenState();
}

class _PartnerCoursesScreenState extends State<PartnerCoursesScreen> {
  Future<List<CommunityCourse>>? _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.doctorCourses();
  }

  void _reload() {
    setState(() {
      _future = widget.api.doctorCourses();
    });
  }

  void _open(CommunityCourse course) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                PartnerCourseBuilderScreen(api: widget.api, courseId: course.id),
          ),
        )
        .then((_) => _reload());
  }

  void _create() {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PartnerCourseBuilderScreen(api: widget.api),
          ),
        )
        .then((_) => _reload());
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
          'আমার কোর্স',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('নতুন কোর্স'),
      ),
      body: CommunityAsyncView<List<CommunityCourse>>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(
          message: 'কোনো কোর্স নেই',
          icon: CommunityIcons.course,
        ),
        builder: (context, courses) {
          if (courses.isEmpty) {
            return const CommunityEmptyView(
              message: 'কোনো কোর্স নেই',
              icon: CommunityIcons.course,
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: courses.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final course = courses[index];
              return _CourseRow(course: course, onTap: () => _open(course));
            },
          );
        },
      ),
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course, required this.onTap});
  final CommunityCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final (statusLabel, statusKind) = switch (course.status) {
      'PUBLISHED' => ('প্রকাশিত', _StatusKind.ok),
      'REVIEW' => ('যাচাইয়ে', _StatusKind.warn),
      'ARCHIVED' => ('আর্কাইভ', _StatusKind.muted),
      _ => ('খসড়া', _StatusKind.muted),
    };
    final accessLabel = bnCourseAccess(
      locked: course.locked,
      owned: course.owned,
      free: course.isFree,
    );
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                  image: course.coverUrl != null && course.coverUrl!.isNotEmpty
                      ? DecorationImage(
                          image: NetworkImage(course.coverUrl!),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: (course.coverUrl == null || course.coverUrl!.isEmpty)
                    ? Icon(CommunityIcons.course, color: colors.primary, size: 28)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      course.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: colors.muted, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _StatusChip(label: statusLabel, kind: statusKind),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            course.isFree
                                ? 'ফ্রি কোর্স'
                                : '৳${bnNum(course.priceBdt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: colors.primaryDark,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Flexible(
                          child: Text(
                            '${bnNum(course.lessonCount)}টি পাঠ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: colors.muted),
                          ),
                        ),
                      ],
                    ),
                    if (accessLabel.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _AccessChip(label: accessLabel),
                      ),
                    ],
                    if (course.reviewNote != null && course.reviewNote!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.warnBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'যাচাই নোট: ${course.reviewNote}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.warnInk,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _StatusKind { ok, warn, muted }

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.kind});
  final String label;
  final _StatusKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final (bg, ink) = switch (kind) {
      _StatusKind.ok => (colors.okBg, colors.okInk),
      _StatusKind.warn => (colors.warnBg, colors.warnInk),
      _StatusKind.muted => (colors.primaryLight, colors.primaryDark),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
    );
  }
}

/// Access badge (item 9): পেইড / ফ্রি / কেনা আছে.
class _AccessChip extends StatelessWidget {
  const _AccessChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.goldSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.primaryDark,
        ),
      ),
    );
  }
}
