/// Golden screenshots for the partner community feature (design-png 02–14).
///
/// Each case renders one screen with the real Noto Sans Bengali font and
/// writes a PNG into `reports/agent-work/community-completion-2026-12-29/
/// goldens-partner/`. Screens render at 320 (Bengali at 1.3×), 360 and
/// 393 dp, in light and dark, against a fake transport returning exactly the
/// contract's JSON (API-CONTRACT.md). Earnings, the course list and the
/// course editor have no design mockup; they are captured for completeness.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/community/community_api.dart';
import 'package:pranidoctor_partner/features/community/screens/chat.dart';
import 'package:pranidoctor_partner/features/community/screens/course_editor.dart';
import 'package:pranidoctor_partner/features/community/screens/courses.dart';
import 'package:pranidoctor_partner/features/community/screens/create_post.dart';
import 'package:pranidoctor_partner/features/community/screens/earnings.dart';
import 'package:pranidoctor_partner/features/community/screens/inbox.dart';
import 'package:pranidoctor_partner/features/community/screens/messaging_settings.dart';
import 'package:pranidoctor_partner/features/community/screens/notifications.dart';
import 'package:pranidoctor_partner/features/community/screens/profile.dart';
import 'package:pranidoctor_partner/features/community/screens/schedule_post.dart';
import 'package:pranidoctor_partner/features/community/screens/scheduled_posts.dart';
import 'package:pranidoctor_partner/main.dart';

import 'community_test_fixtures.dart';

/// One partner community screen to photograph.
class _Case {
  const _Case(this.id, this.builder);
  final String id;
  final Widget Function(PartnerCommunityApi api) builder;
}

Future<void> _paintAndCapture(
  WidgetTester tester,
  _Case entry,
  double width,
  double scale,
  Brightness brightness,
  String suffix,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final boundary = GlobalKey();
  final api = communityApi(handler: _handlerFor(entry.id));
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const PraniDoctorPartnerApp().theme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Material(child: entry.builder(api)),
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 50));
  expect(tester.takeException(), isNull, reason: '${entry.id} threw at $suffix');
  await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('../reports/agent-work/community-completion-2026-12-29/goldens-partner');
    await dir.create(recursive: true);
    await File('${dir.path}/${entry.id}-$suffix.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
  // Unmount so chat's 5s polling timer is cancelled before teardown.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// One handler per screen id (the fixture data the screen loads).
Object? Function(String method, String path, Map<String, dynamic>? body)
_handlerFor(String id) {
  switch (id) {
    case '02-Notifications':
      return (method, path, body) {
        if (path.contains('/notifications?')) {
          return [
            {
              'id': 'n1',
              'type': 'LIKE',
              'scope': 'GENERAL',
              'title': 'করিম আপনার পোস্টে লাইক দিয়েছেন',
              'createdAt': '2026-12-28T10:00:00',
            },
            {
              'id': 'n2',
              'type': 'MESSAGE',
              'scope': 'GENERAL',
              'title': 'রহমান আপনাকে একটি বার্তা পাঠিয়েছেন',
              'createdAt': '2026-12-28T09:00:00',
              'payload': {'conversationId': 'c1'},
            },
            {
              'id': 'n3',
              'type': 'SYSTEM',
              'scope': 'GENERAL',
              'title': 'খামার রিপোর্ট প্রস্তুত',
              'readAt': '2026-12-28T11:00:00',
              'createdAt': '2026-12-28T08:00:00',
            },
          ];
        }
        return <Object>[];
      };
    case '04-CourseList':
      return (method, path, body) {
        if (path == '/api/mobile/community/doctor/courses') {
          return [
            communityCourseJson(status: 'PUBLISHED'),
            communityCourseJson(
              id: 'c2',
              title: 'পোলট্রি পালন',
              status: 'DRAFT',
              priceBdt: 199,
            ),
            communityCourseJson(
              id: 'c3',
              title: 'দুধ উৎপাদন বৃদ্ধি',
              status: 'REVIEW',
              priceBdt: 399,
              reviewNote: 'কভার ছবি যুক্ত করুন।',
            ),
          ];
        }
        return <Object>[];
      };
    case '04-CourseEditor':
      return (method, path, body) {
        if (path == '/api/mobile/community/courses/c1') {
          return communityCourseJson();
        }
        return <String, dynamic>{};
      };
    case '05-Chat':
      return (method, path, body) {
        if (path == '/api/mobile/community/messages/conversations/c1/messages') {
          return [
            communityMessageJson(
              bodyText: 'নমস্কার ডাক্তার, আমার গরুটির খাবার কমে গেছে।',
              mine: false,
            ),
            communityMessageJson(
              id: 'm2',
              bodyText: 'কতদিন ধরে? দুধের পরিমাণ কেমন?',
              mine: true,
              senderId: 'u1',
            ),
          ];
        }
        return <Object>[];
      };
    case '06-Profile':
      return (method, path, body) {
        if (path == '/api/mobile/community/profile/me') {
          return communityProfileJson(
            posts: [
              communityPostJson(id: 'p1', bodyText: 'গরুর খাদ্য নিয়ে আলোচনা'),
              communityPostJson(
                id: 'p2',
                status: 'DRAFT',
                bodyText: 'ভ্যাকসিন তালিকা',
                likeCount: 0,
                commentCount: 0,
              ),
            ],
            courses: [communityCourseJson()],
          );
        }
        return <String, dynamic>{};
      };
    case '08-Inbox':
      return (method, path, body) {
        if (path == '/api/mobile/community/messages/conversations') {
          return [
            communityConversationJson(
              peerName: 'করিম',
              unread: true,
              unreadCount: 2,
              messages: [communityMessageJson(bodyText: 'নমস্কার')],
            ),
            communityConversationJson(
              id: 'c2',
              peerName: 'সালমা',
              unread: false,
              messages: [communityMessageJson(id: 'm2', bodyText: 'ধন্যবাদ!', mine: true)],
            ),
          ];
        }
        return <Object>[];
      };
    case '09-MessagingSettings':
      return (method, path, body) {
        if (path == '/api/mobile/community/doctor/messaging') {
          return messagingSettingJson();
        }
        return <String, dynamic>{};
      };
    case '12-CreatePost':
      return (method, path, body) => <String, dynamic>{};
    case '13-SchedulePost':
      return (method, path, body) => <String, dynamic>{};
    case '14-ScheduledPosts':
      return (method, path, body) {
        if (path.contains('?status=SCHEDULED')) {
          return {
            'items': [
              communityPostJson(
                id: 'd1',
                status: 'SCHEDULED',
                scheduledAt: '2027-01-01T02:00:00',
                bodyText: 'আসছে পোস্ট',
              ),
              communityPostJson(
                id: 'd2',
                status: 'SCHEDULED',
                scheduledAt: '2027-01-02T06:30:00',
                bodyText: 'গবাদি পশুর টিকা',
              ),
            ],
          };
        }
        return {'items': <Object>[]};
      };
    case 'Earnings':
      return (method, path, body) {
        if (path == '/api/mobile/community/doctor/earnings') {
          return communityEarningsJson();
        }
        return <String, dynamic>{};
      };
    default:
      throw ArgumentError('no handler for $id');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  final cases = <_Case>[
    _Case('02-Notifications', (api) => PartnerNotificationsScreen(api: api)),
    _Case('04-CourseList', (api) => PartnerCoursesScreen(api: api)),
    _Case(
      '04-CourseEditor',
      (api) => PartnerCourseBuilderScreen(api: api, courseId: 'c1'),
    ),
    _Case(
      '05-Chat',
      (api) => PartnerChatScreen(
        api: api,
        conversationId: 'c1',
        peerId: 'u2',
        peerName: 'করিম',
      ),
    ),
    _Case('06-Profile', (api) => PartnerProfileScreen(api: api)),
    _Case('08-Inbox', (api) => PartnerInboxScreen(api: api)),
    _Case('09-MessagingSettings', (api) => PartnerMessagingSettingsScreen(api: api)),
    _Case('12-CreatePost', (api) => PartnerCreatePostScreen(api: api)),
    _Case('13-SchedulePost', (api) => const CommunitySchedulePostScreen()),
    _Case('14-ScheduledPosts', (api) => PartnerScheduledPostsScreen(api: api)),
    _Case('Earnings', (api) => PartnerStatementsScreen(api: api)),
  ];

  for (final entry in cases) {
    testWidgets('golden ${entry.id}', (tester) async {
      for (final variant in [
        (width: 393.0, scale: 1.0, brightness: Brightness.light, suffix: '393-light'),
        (width: 393.0, scale: 1.0, brightness: Brightness.dark, suffix: '393-dark'),
        (width: 360.0, scale: 1.0, brightness: Brightness.light, suffix: '360-light'),
        (width: 320.0, scale: 1.3, brightness: Brightness.light, suffix: '320-light-bn13'),
      ]) {
        await _paintAndCapture(tester, entry, variant.width, variant.scale, variant.brightness, variant.suffix);
      }
    });
  }
}
