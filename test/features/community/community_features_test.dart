// Widget tests for the community features added in this handoff: comments
// screen (add/delete/report/replies/disabled), home feed topic chips + post
// card share rules, the lesson player controls, Bengali course access &
// role labels, and chat delivery labels.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/community/community_models.dart';
import 'package:pranidoctor_partner/features/community/community_widgets.dart';
import 'package:pranidoctor_partner/features/community/screens/chat.dart';
import 'package:pranidoctor_partner/features/community/screens/comments.dart';
import 'package:pranidoctor_partner/features/community/screens/courses.dart';
import 'package:pranidoctor_partner/features/community/screens/home_feed.dart';
import 'package:pranidoctor_partner/features/community/screens/lesson_player.dart';
import 'package:pranidoctor_partner/main.dart';

import 'community_test_fixtures.dart';

Future<void> pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: const PraniDoctorPartnerApp().theme(Brightness.light),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  group('comments screen', () {
    testWidgets('renders top-level comments and grouped replies', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path == '/api/mobile/community/posts/p1/comments') {
            return <Map<String, dynamic>>[
              {
                'id': 'c1',
                'postId': 'p1',
                'authorId': 'u2',
                'authorName': 'করিম',
                'bodyText': 'প্রথম মন্তব্য',
                'createdAt': '2026-12-28T10:00:00',
              },
              {
                'id': 'c2',
                'postId': 'p1',
                'parentId': 'c1',
                'authorId': 'u1',
                'authorName': 'ডা. রহমান',
                'bodyText': 'একটি উত্তর',
                'createdAt': '2026-12-28T11:00:00',
              },
            ];
          }
          return <String, dynamic>{};
        },
      );
      final post = CommunityPost.fromJson(communityPostJson(commentCount: 2));
      await pump(tester, CommunityCommentsScreen(api: api, post: post));
      expect(find.text('মন্তব্য (২)'), findsOneWidget);
      expect(find.text('প্রথম মন্তব্য'), findsOneWidget);
      expect(find.text('একটি উত্তর'), findsOneWidget);
      expect(find.text('উত্তর দিন'), findsNWidgets(2));
      await unmount(tester);
    });

    testWidgets('adding a comment posts with clientCommentId and updates count', (tester) async {
      final calls = <String>[];
      var posted = false;
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (path == '/api/mobile/community/posts/p1/comments') {
            if (method == 'POST') {
              posted = true;
              return {
                'id': 'c9',
                'postId': 'p1',
                'authorId': 'u1',
                'authorName': 'ডা. রহমান',
                'bodyText': body!['bodyText'],
                'clientCommentId': body['clientCommentId'],
                'mine': true,
              };
            }
            return <Map<String, dynamic>>[];
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      final post = CommunityPost.fromJson(communityPostJson(commentCount: 0));
      await pump(tester, CommunityCommentsScreen(api: api, post: post));
      await tester.enterText(find.byType(TextField), 'নতুন মন্তব্য');
      await tester.tap(find.byTooltip('মন্তব্য পাঠান'));
      await tester.pumpAndSettle();
      expect(posted, isTrue);
      expect(calls, contains('POST /api/mobile/community/posts/p1/comments'));
      expect(find.text('নতুন মন্তব্য'), findsOneWidget);
      expect(find.text('মন্তব্য (১)'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('deleting an own comment removes it and decrements count', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (path == '/api/mobile/community/posts/p1/comments') {
            return <Map<String, dynamic>>[
              {
                'id': 'c1',
                'postId': 'p1',
                'authorId': 'u1',
                'authorName': 'ডা. রহমান',
                'bodyText': 'আমার মন্তব্য',
                'createdAt': '2026-12-28T10:00:00',
                'mine': true,
              },
            ];
          }
          if (path == '/api/mobile/community/comments/c1') {
            return <String, dynamic>{};
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      final post = CommunityPost.fromJson(communityPostJson(commentCount: 1));
      await pump(tester, CommunityCommentsScreen(api: api, post: post));
      expect(find.text('আমার মন্তব্য'), findsOneWidget);
      await tester.tap(find.byTooltip('মুছুন'));
      await tester.pumpAndSettle();
      expect(calls, contains('DELETE /api/mobile/community/comments/c1'));
      expect(find.text('আমার মন্তব্য'), findsNothing);
      expect(find.text('মন্তব্য (০)'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('report action posts to the reports endpoint', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (path == '/api/mobile/community/posts/p1/comments') {
            return <Map<String, dynamic>>[
              {
                'id': 'c1',
                'postId': 'p1',
                'authorId': 'u2',
                'authorName': 'করিম',
                'bodyText': 'রিপোর্টযোগ্য',
              },
            ];
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      final post = CommunityPost.fromJson(communityPostJson(commentCount: 1));
      await pump(tester, CommunityCommentsScreen(api: api, post: post));
      await tester.tap(find.byTooltip('রিপোর্ট করুন'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/reports'));
      expect(find.text('রিপোর্ট পাঠানো হয়েছে। ধন্যবাদ।'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('comments disabled shows notice and no input', (tester) async {
      final api = communityApi(handler: (m, p, b) => <String, dynamic>{});
      final post = CommunityPost.fromJson(
        communityPostJson(commentCount: 0)..['commentsEnabled'] = false,
      );
      await pump(tester, CommunityCommentsScreen(api: api, post: post));
      expect(find.text('এই পোস্টে মন্তব্য অক্ষম আছে।'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await unmount(tester);
    });
  });

  group('home feed', () {
    testWidgets('topic chips switch between home and feed', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          return {
            'items': [communityPostJson()],
            'nextCursor': null,
          };
        },
        calls: calls,
      );
      await pump(tester, PartnerHomeFeedScreen(api: api));
      expect(find.text('সব'), findsOneWidget);
      expect(find.text('গরু'), findsOneWidget);
      expect(find.text('ছাগল'), findsOneWidget);
      expect(find.text('মুরগি'), findsOneWidget);
      expect(find.text('হাঁস'), findsOneWidget);
      expect(find.text('খাবার'), findsOneWidget);
      expect(find.text('গরুর খাদ্য নিয়ে আলোচনা'), findsOneWidget);
      await tester.tap(find.text('গরু'));
      await tester.pumpAndSettle();
      expect(calls, contains('GET /api/mobile/community/feed?limit=20&tag=CATTLE'));
      await tester.tap(find.text('সব'));
      await tester.pumpAndSettle();
      expect(calls, contains('GET /api/mobile/community/home?limit=20'));
      await unmount(tester);
    });

    testWidgets('home unwraps posts, skips sections and loads the next page', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => path.contains('cursor=')
            ? {
                'items': [
                  {'type': 'post', 'post': communityPostJson(id: 'p2', bodyText: 'পরের পাতা')},
                ],
                'nextCursor': null,
              }
            : {
                'items': [
                  {'type': 'post', 'post': communityPostJson()},
                  {
                    'type': 'section',
                    'section': {'key': 'courses', 'title': 'পাঠশালা', 'items': <Object>[]},
                  },
                ],
                'nextCursor': 'c2',
              },
      );
      await pump(tester, PartnerHomeFeedScreen(api: api));
      expect(find.text('গরুর খাদ্য নিয়ে আলোচনা'), findsOneWidget);
      await tester.ensureVisible(find.text('আরও পোস্ট'));
      await tester.tap(find.text('আরও পোস্ট'));
      await tester.pumpAndSettle();
      expect(find.text('পরের পাতা'), findsOneWidget);
      expect(find.text('গরুর খাদ্য নিয়ে আলোচনা'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('share button hidden when sharing disabled or audience followers', (tester) async {
      var calls = 0;
      final api = communityApi(
        handler: (method, path, body) {
          calls++;
          return {
            'items': [
              communityPostJson(shareCount: 1),
              {
                ...communityPostJson(id: 'p2'),
                'sharingEnabled': false,
              },
              {
                ...communityPostJson(id: 'p3'),
                'audience': 'FOLLOWERS',
              },
            ],
            'nextCursor': null,
          };
        },
      );
      await pump(tester, PartnerHomeFeedScreen(api: api));
      // Only the first post (sharing enabled, everyone) shows a share button.
      expect(find.byIcon(CommunityIcons.share), findsOneWidget);
      expect(calls, greaterThanOrEqualTo(1));
      await unmount(tester);
    });

    testWidgets('tapping comment opens the comments screen', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.startsWith('/api/mobile/community/home')) {
            return {
              'items': [communityPostJson()],
              'nextCursor': null,
            };
          }
          if (path == '/api/mobile/community/posts/p1/comments') {
            return <Map<String, dynamic>>[];
          }
          return <String, dynamic>{};
        },
      );
      await pump(tester, PartnerHomeFeedScreen(api: api));
      await tester.tap(find.byIcon(CommunityIcons.chat).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('মন্তব্য'), findsWidgets);
      await unmount(tester);
    });
  });

  group('lesson player', () {
    testWidgets('fetches playback and shows controls', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (path == '/api/mobile/community/courses/c1/lessons/l1/playback') {
            return {
              'playlistUrl': '/api/media/playlist.m3u8',
              'posterUrl': '/api/media/poster.jpg',
              'expiresAt': '2099-01-01T00:00:00Z',
              'durationSec': 30,
              'resumeAt': 0,
            };
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      const lesson = CommunityLesson(
        id: 'l1',
        courseId: 'c1',
        title: 'ভূমিকা',
      );
      await pump(tester, LessonPlayerScreen(api: api, courseId: 'c1', lesson: lesson));
      expect(calls, contains('GET /api/mobile/community/courses/c1/lessons/l1/playback'));
      expect(find.text('00:00 / 00:30'), findsOneWidget);
      expect(find.byIcon(Icons.play_circle_fill_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.play_circle_fill_rounded));
      // The player runs a periodic 1s ticker; settle via bounded pumps instead
      // of pumpAndSettle so the test does not wait forever.
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.play_circle_fill_rounded), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 20));
    });
  });

  group('course labels', () {
    testWidgets('access badges use Bengali labels', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => [
          // owned paid course
          communityCourseJson(),
          // locked paid course
          communityCourseJson(id: 'c2', locked: true, owned: false),
          // free course
          communityCourseJson(id: 'c3', priceBdt: 0, owned: false),
        ],
      );
      await pump(tester, PartnerCoursesScreen(api: api));
      expect(find.text('কেনা আছে'), findsWidgets);
      expect(find.text('পেইড'), findsWidgets);
      expect(find.text('ফ্রি'), findsWidgets);
      await unmount(tester);
    });

    test('bnRole maps DOCTOR', () {
      expect(bnRole('DOCTOR'), 'ডাক্তার');
      expect(bnRole('FARMER'), 'FARMER');
    });
  });

  group('chat delivery', () {
    testWidgets('shows time and delivery labels from status', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => [
          communityMessageJson(
            id: 'm1',
            bodyText: 'হ্যালো',
            status: 'READ',
            mine: true,
            senderId: 'u1',
          ),
          communityMessageJson(
            id: 'm2',
            bodyText: 'আরে ভাই',
            status: 'DELIVERED',
            mine: true,
            senderId: 'u1',
          ),
          communityMessageJson(
            id: 'm3',
            bodyText: 'আছে আছে',
            status: 'SENT',
            mine: true,
            senderId: 'u1',
          ),
        ],
      );
      await pump(
        tester,
        PartnerChatScreen(
          api: api,
          conversationId: 'c1',
          peerName: 'করিম',
        ),
      );
      expect(find.textContaining('দেখা হয়েছে'), findsOneWidget);
      expect(find.textContaining('পৌঁছেছে'), findsOneWidget);
      expect(find.textContaining('পাঠানো হয়েছে'), findsOneWidget);
      expect(find.textContaining('বার্তাটি আটকে যাবে'), findsOneWidget);
      await unmount(tester);
    });
  });
}
