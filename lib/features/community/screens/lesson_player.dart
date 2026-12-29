import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_video.dart';
import '../community_widgets.dart';

/// Doctor-side lesson player: fetches `GET /courses/:id/lessons/:lessonId/
/// playback` (signed HLS) and plays it inside the app. The signed address
/// expires, so a new one is fetched when the old one is past its time.
class LessonPlayerScreen extends StatefulWidget {
  const LessonPlayerScreen({
    super.key,
    required this.api,
    required this.courseId,
    required this.lesson,
  });
  final PartnerCommunityApi api;
  final String courseId;
  final CommunityLesson lesson;

  @override
  State<LessonPlayerScreen> createState() => _LessonPlayerScreenState();
}

class _LessonPlayerScreenState extends State<LessonPlayerScreen> {
  late Future<CommunityJson> _future = _fetch();

  Future<CommunityJson> _fetch() =>
      widget.api.lessonPlayback(widget.courseId, widget.lesson.id);

  static String _text(CommunityJson json, String key) =>
      (json[key] ?? '').toString();

  static int _int(CommunityJson json, String key) =>
      (json[key] as num?)?.toInt() ?? 0;

  Future<String> _address(CommunityJson first) async {
    final expires = DateTime.tryParse(_text(first, 'expiresAt'));
    final stale = expires != null && !expires.isAfter(DateTime.now());
    final playback = stale ? await _fetch() : first;
    return widget.api.resolveUrl(_text(playback, 'playlistUrl'));
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.lesson.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<CommunityJson>(
        future: _future,
        onRetry: () => setState(() => _future = _fetch()),
        empty: const CommunityEmptyView(message: 'প্লেব্যাক পাওয়া যায়নি'),
        builder: (context, playback) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CommunityVideoPlayer(
              source: () => _address(playback),
              posterUrl: widget.api.resolveUrl(_text(playback, 'posterUrl')),
              durationSec: _int(playback, 'durationSec'),
              startAt: _int(playback, 'resumeAt'),
              showControlsBeforePlay: true,
            ),
          ],
        ),
      ),
    );
  }
}
