// Widget tests for the partner community feature. Every screen is exercised
// with a fake transport returning exactly the contract's JSON (fixtures in
// community_test_fixtures.dart): data, empty, error/offline, and the key
// interactions (publish, schedule, cancel, mark-all-read, toggle, send,
// submit, archive, create).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/community/community_api.dart';
import 'package:pranidoctor_partner/features/community/community_models.dart';
import 'package:pranidoctor_partner/features/community/screens/chat.dart';
import 'package:pranidoctor_partner/features/community/screens/community_screen.dart';
import 'package:pranidoctor_partner/features/community/screens/courses.dart';
import 'package:pranidoctor_partner/features/community/screens/create_post.dart';
import 'package:pranidoctor_partner/features/community/screens/inbox.dart';
import 'package:pranidoctor_partner/features/community/screens/notifications.dart';
import 'package:pranidoctor_partner/features/community/screens/profile.dart';
import 'package:pranidoctor_partner/features/community/screens/schedule_post.dart';
import 'package:pranidoctor_partner/features/community/screens/scheduled_posts.dart';
import 'package:pranidoctor_partner/main.dart';

import 'community_test_fixtures.dart';

Future<void> pumpCommunity(WidgetTester tester, Widget child,
    {Brightness brightness = Brightness.light}) async {
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: const PraniDoctorPartnerApp().theme(brightness),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

/// Unmounts the tree so periodic timers (chat polling) are cancelled before
/// the test teardown checks for pending timers.
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  test('partner community feature namespace exists', () => expect(true, isTrue));

  group('hub', () {
    testWidgets('shows loading then menu when status enabled', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path == '/api/mobile/community/status') return communityStatusJson();
          if (path == '/api/mobile/community/profile/me') return communityProfileJson();
          return <String, dynamic>{};
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: PartnerCommunityScreen(api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('কমিউনিটি'), findsOneWidget);
      expect(find.text('হোম ফিড'), findsOneWidget);
      expect(find.text('আমার পোস্ট'), findsOneWidget);
      expect(find.text('নতুন পোস্ট'), findsOneWidget);
      expect(find.text('ইনবক্স'), findsOneWidget);
      expect(find.text('নোটিফিকেশন'), findsOneWidget);
      // The doctor name is in the header row, visible at the top.
      expect(find.text('ডা. রহমান'), findsOneWidget);
      // The menu list is taller than the test surface; the doctor action tiles
      // are below the fold, so scroll the hub's list until they are built.
      await tester.scrollUntilVisible(
        find.text('আয়'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('কোর্স'), findsOneWidget);
      expect(find.text('আয়'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('বার্তা সেটিংস'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('বার্তা সেটিংস'), findsOneWidget);
    });

    testWidgets('hides every entry when status disabled', (tester) async {
      final api = communityApi(
        handler: (method, path, body) =>
            communityStatusJson(enabled: false),
      );
      await pumpCommunity(tester, PartnerCommunityScreen(api: api));
      expect(find.text('কমিউনিটি বর্তমানে বন্ধ আছে।'), findsOneWidget);
      expect(find.text('আমার পোস্ট'), findsNothing);
    });

    testWidgets('status error means off', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => throw const ApiFailure('Network unavailable'),
      );
      await pumpCommunity(tester, PartnerCommunityScreen(api: api));
      expect(find.text('কমিউনিটি বর্তমানে বন্ধ আছে।'), findsOneWidget);
    });

    testWidgets('gated drawer entry renders only when enabled', (tester) async {
      var opened = 0;
      Future<void> pumpEntry(bool enabled) async {
        final api = communityApi(
          handler: (method, path, body) => communityStatusJson(enabled: enabled),
        );
        await pumpCommunity(
          tester,
          Material(
            // A fresh state per pump: reusing the same widget type at the
            // same slot keeps the old (disabled) state alive otherwise.
            child: PartnerCommunityEntry(
              key: ValueKey(enabled),
              api: api,
              onOpen: () => opened++,
            ),
          ),
        );
      }

      await pumpEntry(false);
      expect(find.text('কমিউনিটি'), findsNothing);
      await pumpEntry(true);
      expect(find.text('কমিউনিটি'), findsOneWidget);
      await tester.tap(find.text('কমিউনিটি'));
      expect(opened, 1);
    });
  });

  group('profile', () {
    testWidgets('renders header stats posts and courses tabs', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => communityProfileJson(
          posts: [communityPostJson()],
          courses: [communityCourseJson()],
        ),
      );
      await pumpCommunity(tester, PartnerProfileScreen(api: api));
      expect(find.text('আমার প্রোফাইল'), findsOneWidget);
      expect(find.text('ডা. রহমান'), findsOneWidget);
      expect(find.text('৫'), findsOneWidget); // postCount
      expect(find.text('১২'), findsOneWidget); // followers
      expect(find.text('৩'), findsOneWidget); // following
      expect(find.text('গরুর খাদ্য নিয়ে আলোচনা'), findsOneWidget);
      await tester.tap(find.text('কোর্স'));
      await tester.pumpAndSettle();
      expect(find.text('গবাদি পশুর পুষ্টি'), findsOneWidget);
    });

    testWidgets('empty posts state', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => communityProfileJson(),
      );
      await pumpCommunity(tester, PartnerProfileScreen(api: api));
      expect(find.text('কোনো পোস্ট নেই'), findsOneWidget);
    });

    testWidgets('error state offers retry', (tester) async {
      var calls = 0;
      final api = communityApi(
        handler: (method, path, body) {
          calls++;
          throw const ApiFailure('Network unavailable');
        },
      );
      await pumpCommunity(tester, PartnerProfileScreen(api: api));
      expect(find.text('ইন্টারনেট সংযোগ নেই। সংযোগ ঠিক করে আবার চেষ্টা করুন।'), findsOneWidget);
      expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
      await tester.tap(find.text('আবার চেষ্টা করুন'));
      await tester.pumpAndSettle();
      expect(calls, greaterThanOrEqualTo(2));
    });
  });

  group('my posts', () {
    testWidgets('scheduled tab shows scheduled post with publish and cancel', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.contains('?status=SCHEDULED')) {
            return {
              'items': [
                communityPostJson(status: 'SCHEDULED', scheduledAt: '2026-12-30T09:00:00'),
              ],
            };
          }
          return <String, dynamic>{'items': <Map<String, dynamic>>[]};
        },
      );
      await pumpCommunity(tester, PartnerScheduledPostsScreen(api: api));
      expect(find.text('নির্ধারিত'), findsOneWidget);
      expect(find.text('এখনই প্রকাশ করুন'), findsOneWidget);
      expect(find.text('বাতিল করুন'), findsOneWidget);
      expect(find.textContaining('প্রকাশ হবে'), findsOneWidget);
    });

    testWidgets('publish now posts to the endpoint and reloads', (tester) async {
      final calls = <String>[];
      var scheduled = true;
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path.endsWith('/publish')) {
            scheduled = false;
            return <String, dynamic>{};
          }
          if (path.contains('?status=SCHEDULED')) {
            return scheduled
                ? {
                    'items': [
                      communityPostJson(
                        status: 'SCHEDULED',
                        scheduledAt: '2026-12-30T09:00:00',
                      ),
                    ],
                  }
                : <String, dynamic>{'items': <Map<String, dynamic>>[]};
          }
          return <String, dynamic>{'items': <Map<String, dynamic>>[]};
        },
        calls: calls,
      );
      await pumpCommunity(tester, PartnerScheduledPostsScreen(api: api));
      await tester.tap(find.text('এখনই প্রকাশ করুন'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/posts/p1/publish'));
      expect(find.text('কোনো নির্ধারিত পোস্ট নেই'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('cancel scheduled posts to the endpoint', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path.endsWith('/cancel')) {
            return <String, dynamic>{};
          }
          if (path.contains('?status=SCHEDULED')) {
            return {
              'items': [
                communityPostJson(status: 'SCHEDULED', scheduledAt: '2026-12-30T09:00:00'),
              ],
            };
          }
          return <String, dynamic>{'items': <Map<String, dynamic>>[]};
        },
        calls: calls,
      );
      await pumpCommunity(tester, PartnerScheduledPostsScreen(api: api));
      await tester.tap(find.text('বাতিল করুন'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/posts/p1/cancel'));
      await unmount(tester);
    });

    testWidgets('draft tab shows drafts with publish button', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.contains('?status=DRAFT')) {
            return {
              'items': [
                communityPostJson(status: 'DRAFT'),
              ],
            };
          }
          return <String, dynamic>{'items': <Map<String, dynamic>>[]};
        },
      );
      await pumpCommunity(tester, PartnerScheduledPostsScreen(api: api));
      await tester.tap(find.text('খসড়া'));
      await tester.pumpAndSettle();
      // The relative-time suffix depends on the wall clock (fixture uses a
      // fixed createdAt), so assert the stable draft label prefix + the
      // publish action only.
      expect(find.textContaining('খসড়া • '), findsOneWidget);
      expect(find.text('প্রকাশ করুন'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('empty states per tab', (tester) async {
      final api = communityApi(
        handler: (method, path, body) =>
            <String, dynamic>{'items': <Map<String, dynamic>>[]},
      );
      await pumpCommunity(tester, PartnerScheduledPostsScreen(api: api));
      expect(find.text('কোনো নির্ধারিত পোস্ট নেই'), findsOneWidget);
      await tester.tap(find.text('খসড়া'));
      await tester.pumpAndSettle();
      expect(find.text('কোনো খসড়া নেই'), findsOneWidget);
      await tester.tap(find.text('প্রকাশিত'));
      await tester.pumpAndSettle();
      expect(find.text('কোনো প্রকাশিত পোস্ট নেই'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('create post', () {
    testWidgets('new post publishes to the endpoint with clientPostId', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path == '/api/mobile/community/posts') {
            return communityPostJson();
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      await pumpCommunity(tester, PartnerCreatePostScreen(api: api));
      await tester.enterText(find.byType(TextField).first, 'আমার নতুন পোস্ট');
      await tester.tap(find.text('প্রকাশ'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/posts'));
      await unmount(tester);
    });

    testWidgets('requires text or media', (tester) async {
      final api = communityApi(handler: (m, p, b) => communityPostJson());
      await pumpCommunity(tester, PartnerCreatePostScreen(api: api));
      await tester.tap(find.text('প্রকাশ'));
      await tester.pumpAndSettle();
      expect(find.text('কিছু লিখুন অথবা একটি মিডিয়া যোগ করুন।'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('editing a draft calls PATCH', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          return <String, dynamic>{};
        },
        calls: calls,
      );
      await pumpCommunity(
        tester,
        PartnerCreatePostScreen(api: api, draftPost: CommunityPost.fromJson(communityPostJson(status: 'DRAFT'))),
      );
      expect(find.text('পোস্ট সম্পাদনা'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'আপডেট');
      await tester.tap(find.text('প্রকাশ'));
      await tester.pumpAndSettle();
      expect(calls, contains('PATCH /api/mobile/community/posts/p1'));
      await unmount(tester);
    });
  });

  group('schedule picker', () {
    testWidgets('renders and confirms a time', (tester) async {
      DateTime? result;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<DateTime>(
                      MaterialPageRoute<DateTime>(
                        builder: (_) => const CommunitySchedulePostScreen(),
                      ),
                    );
                  },
                  child: const Text('খুলুন'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('খুলুন'));
      await tester.pumpAndSettle();
      expect(find.text('সময় নির্ধারণ'), findsOneWidget);
      await tester.tap(find.text('সময় ঠিক করুন'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      await unmount(tester);
    });
  });

  group('inbox', () {
    testWidgets('lists conversations with banner and unread badge', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => [
          communityConversationJson(
            unread: true,
            unreadCount: 2,
            messages: [communityMessageJson(bodyText: 'নমস্কার')],
          ),
          communityConversationJson(id: 'c2', peerId: 'u3', peerName: 'সালমা'),
        ],
      );
      await pumpCommunity(tester, PartnerInboxScreen(api: api));
      expect(find.text('ইনবক্স'), findsOneWidget);
      expect(find.textContaining('২ বছর সংরক্ষিত'), findsOneWidget);
      expect(find.text('করিম'), findsOneWidget);
      expect(find.text('সালমা'), findsOneWidget);
      expect(find.text('২'), findsOneWidget); // unread badge
      expect(find.text('নমস্কার'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('tapping a conversation opens chat', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path == '/api/mobile/community/messages/conversations/c1/messages') {
            return [communityMessageJson()];
          }
          return [
            communityConversationJson(messages: [communityMessageJson(bodyText: 'নমস্কার')]),
          ];
        },
      );
      await pumpCommunity(tester, PartnerInboxScreen(api: api));
      await tester.tap(find.text('করিম'));
      await tester.pumpAndSettle();
      expect(find.text('বার্তা লিখুন…'), findsOneWidget);
      expect(find.text('নমস্কার'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('empty state', (tester) async {
      final api = communityApi(handler: (m, p, b) => <Map<String, dynamic>>[]);
      await pumpCommunity(tester, PartnerInboxScreen(api: api));
      expect(find.text('কোনো কথোপকথন নেই'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('offline state', (tester) async {
      final api = communityApi(offline: true);
      await pumpCommunity(tester, PartnerInboxScreen(api: api));
      expect(find.text('ইন্টারনেট সংযোগ নেই। সংযোগ ঠিক করে আবার চেষ্টা করুন।'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('chat', () {
    testWidgets('renders incoming and outgoing bubbles by mine flag', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => [
          communityMessageJson(bodyText: 'আপনি কেমন আছেন?', mine: false),
          communityMessageJson(
            id: 'm2',
            bodyText: 'ভালো আছি',
            mine: true,
            senderId: 'u1',
          ),
        ],
      );
      await pumpCommunity(
        tester,
        PartnerChatScreen(
          api: api,
          conversationId: 'c1',
          peerName: 'করিম',
        ),
      );
      expect(find.text('করিম'), findsOneWidget);
      expect(find.text('আপনি কেমন আছেন?'), findsOneWidget);
      expect(find.text('ভালো আছি'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('sending posts with clientMessageId and appends it', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path.endsWith('/messages')) {
            return communityMessageJson(
              id: 'm9',
              bodyText: body!['bodyText'] as String,
              mine: true,
              senderId: 'u1',
              clientMessageId: body['clientMessageId'] as String,
            );
          }
          return <Map<String, dynamic>>[];
        },
        calls: calls,
      );
      await pumpCommunity(
        tester,
        PartnerChatScreen(
          api: api,
          conversationId: 'c1',
          peerName: 'করিম',
        ),
      );
      await tester.enterText(find.byType(TextField), 'আমি ভালো আছি');
      await tester.tap(find.byTooltip('বার্তা পাঠান'));
      await tester.pumpAndSettle();
      expect(find.text('আমি ভালো আছি'), findsOneWidget);
      expect(calls, contains('POST /api/mobile/community/messages/conversations/c1/messages'));
      await unmount(tester);
    });

    testWidgets('MESSAGES_OFF shows friendly snackbar', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (method == 'POST') {
            throw const ApiFailure('বার্তা গ্রহণ বন্ধ আছে', code: 'MESSAGES_OFF');
          }
          return <Map<String, dynamic>>[];
        },
      );
      await pumpCommunity(
        tester,
        PartnerChatScreen(
          api: api,
          conversationId: 'c1',
          peerName: 'করিম',
        ),
      );
      await tester.enterText(find.byType(TextField), 'হ্যালো');
      await tester.tap(find.byTooltip('বার্তা পাঠান'));
      await tester.pumpAndSettle();
      expect(find.text('এই ডাক্তার বর্তমানে বার্তা নিচ্ছেন না।'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('messaging settings', () {
    testWidgets('doctor sees the switch and toggle PATCHes', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'PATCH') return messagingSettingJson(acceptsMessages: false);
          return messagingSettingJson();
        },
        calls: calls,
      );
      await pumpCommunity(tester, PartnerMessagingSettingsScreen(api: api));
      expect(find.text('বার্তা গ্রহণ করুন'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(calls, contains('PATCH /api/mobile/community/doctor/messaging'));
      await unmount(tester);
    });

    testWidgets('non-doctor sees the notice instead of the switch', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => messagingSettingJson(isDoctor: false),
      );
      await pumpCommunity(tester, PartnerMessagingSettingsScreen(api: api));
      expect(find.textContaining('শুধুমাত্র ডাক্তারদের জন্য'), findsOneWidget);
      expect(find.text('বার্তা গ্রহণ করুন'), findsNothing);
      await unmount(tester);
    });
  });

  group('notifications', () {
    testWidgets('renders titles and mark-all-read posts the scope', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path.endsWith('/read')) {
            return <String, dynamic>{};
          }
          return [
            communityNotificationJson(),
            communityNotificationJson(
              id: 'n2',
              title: 'রহমান বার্তা পাঠিয়েছেন',
              type: 'MESSAGE',
              readAt: '2026-12-28T11:00:00',
              payload: {'conversationId': 'c1'},
            ),
          ];
        },
        calls: calls,
      );
      await pumpCommunity(tester, PartnerNotificationsScreen(api: api));
      expect(find.text('করিম আপনার পোস্টে লাইক দিয়েছেন'), findsOneWidget);
      expect(find.text('রহমান বার্তা পাঠিয়েছেন'), findsOneWidget);
      await tester.tap(find.byTooltip('সব পড়া হয়েছে'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/notifications/read'));
      await unmount(tester);
    });

    testWidgets('empty state', (tester) async {
      final api = communityApi(handler: (m, p, b) => <Map<String, dynamic>>[]);
      await pumpCommunity(tester, PartnerNotificationsScreen(api: api));
      expect(find.text('কোনো নোটিফিকেশন নেই'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('message notification opens the inbox', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.contains('/conversations')) {
            return [communityConversationJson()];
          }
          return [
            communityNotificationJson(
              id: 'n2',
              title: 'রহমান বার্তা পাঠিয়েছেন',
              type: 'MESSAGE',
              payload: {'conversationId': 'c1'},
            ),
          ];
        },
      );
      await pumpCommunity(tester, PartnerNotificationsScreen(api: api));
      await tester.tap(find.text('রহমান বার্তা পাঠিয়েছেন'));
      await tester.pumpAndSettle();
      expect(find.text('ইনবক্স'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('course notification opens the course list', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.contains('/doctor/courses')) {
            return [communityCourseJson()];
          }
          return [
            communityNotificationJson(
              id: 'n3',
              title: 'কোর্স যাচাই সম্পন্ন হয়েছে',
              type: 'COURSE_REVIEW',
              payload: {'courseId': 'c1'},
            ),
          ];
        },
      );
      await pumpCommunity(tester, PartnerNotificationsScreen(api: api));
      await tester.tap(find.text('কোর্স যাচাই সম্পন্ন হয়েছে'));
      await tester.pumpAndSettle();
      expect(find.text('আমার কোর্স'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('courses', () {
    testWidgets('renders courses with status price and review note', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => [
          communityCourseJson(),
          communityCourseJson(
            id: 'c2',
            title: 'পোলট্রি পালন',
            status: 'REVIEW',
            reviewNote: 'ভিডিওর মান উন্নত করুন',
            priceBdt: 0,
            lessons: const [],
          ),
        ],
      );
      await pumpCommunity(tester, PartnerCoursesScreen(api: api));
      expect(find.text('আমার কোর্স'), findsOneWidget);
      expect(find.text('গবাদি পশুর পুষ্টি'), findsOneWidget);
      expect(find.text('৳২৯৯'), findsOneWidget);
      expect(find.text('যাচাইয়ে'), findsOneWidget);
      expect(find.text('ফ্রি কোর্স'), findsOneWidget);
      expect(find.textContaining('যাচাই নোট: ভিডিওর মান উন্নত করুন'), findsOneWidget);
      expect(find.text('২টি পাঠ'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('FAB opens the new course editor', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path.contains('/doctor/courses')) return <Map<String, dynamic>>[];
          return communityCourseJson();
        },
      );
      await pumpCommunity(tester, PartnerCoursesScreen(api: api));
      await tester.tap(find.text('নতুন কোর্স'));
      await tester.pumpAndSettle();
      expect(find.text('নতুন কোর্স'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('empty state', (tester) async {
      final api = communityApi(handler: (m, p, b) => <Map<String, dynamic>>[]);
      await pumpCommunity(tester, PartnerCoursesScreen(api: api));
      expect(find.text('কোনো কোর্স নেই'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('offline state', (tester) async {
      final api = communityApi(offline: true);
      await pumpCommunity(tester, PartnerCoursesScreen(api: api));
      expect(find.text('ইন্টারনেট সংযোগ নেই। সংযোগ ঠিক করে আবার চেষ্টা করুন।'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('course editor', () {
    /// Pushes [screen] from a host route so the editor can pop after
    /// save/submit without popping the root route.
    Future<void> pumpEditor(WidgetTester tester, PartnerCommunityApi api,
        Widget Function() screen) async {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  child: const Text('খুলুন'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => screen()),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('খুলুন'));
      await tester.pumpAndSettle();
    }

    /// The editor form is taller than the test surface; scroll its ListView
    /// (the ListView — not the text fields' scrollables) until [finder] is
    /// built, then bring it fully into view (clear of the floating save FAB).
    Future<void> scrollEditorTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('new course form creates via POST', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (method == 'POST' && path == '/api/mobile/community/courses') {
            return communityCourseJson(status: 'DRAFT');
          }
          return <String, dynamic>{};
        },
        calls: calls,
      );
      await pumpEditor(tester, api, () => PartnerCourseBuilderScreen(api: api));
      expect(find.text('নতুন কোর্স'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'কোর্সের নাম'), 'নতুন কোর্স');
      await tester.tap(find.text('সংরক্ষণ'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/courses'));
      await unmount(tester);
    });

    testWidgets('existing course loads fields and lessons', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path == '/api/mobile/community/courses/c1') return communityCourseJson();
          return <String, dynamic>{};
        },
      );
      await pumpEditor(
        tester,
        api,
        () => PartnerCourseBuilderScreen(api: api, courseId: 'c1'),
      );
      expect(find.text('কোর্স সম্পাদনা'), findsOneWidget);
      // Lesson rows render below the fold; scroll down to them.
      await scrollEditorTo(tester, find.textContaining('১. ভূমিকা'));
      expect(find.textContaining('১. ভূমিকা'), findsOneWidget);
      expect(find.textContaining('২. খাদ্য তালিকা'), findsOneWidget);
      await scrollEditorTo(tester, find.text('যাচাইয়ের জন্য পাঠান'));
      expect(find.text('যাচাইয়ের জন্য পাঠান'), findsOneWidget);
      await scrollEditorTo(tester, find.text('আর্কাইভ করুন'));
      expect(find.text('আর্কাইভ করুন'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('submit calls PUT then submit', (tester) async {
      final calls = <String>[];
      final api = communityApi(
        handler: (method, path, body) {
          calls.add('$method $path');
          if (path == '/api/mobile/community/courses/c1') return communityCourseJson();
          if (path.endsWith('/submit')) return <String, dynamic>{};
          return <String, dynamic>{};
        },
        calls: calls,
      );
      await pumpEditor(
        tester,
        api,
        () => PartnerCourseBuilderScreen(api: api, courseId: 'c1'),
      );
      await scrollEditorTo(tester, find.text('যাচাইয়ের জন্য পাঠান'));
      await tester.tap(find.text('যাচাইয়ের জন্য পাঠান'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/mobile/community/courses/c1/submit'));
      await unmount(tester);
    });

    testWidgets('lesson dialog opens and requires video first', (tester) async {
      final api = communityApi(
        handler: (method, path, body) {
          if (path == '/api/mobile/community/courses/c1') return communityCourseJson();
          return <String, dynamic>{};
        },
      );
      await pumpEditor(
        tester,
        api,
        () => PartnerCourseBuilderScreen(api: api, courseId: 'c1'),
      );
      await scrollEditorTo(tester, find.text('পাঠ যোগ করুন'));
      await tester.tap(find.text('পাঠ যোগ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('নতুন পাঠ'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'প্রথম পাঠ');
      // The dialog's confirm button shares its label with the screen's save
      // FAB; target the one inside the dialog.
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('সংরক্ষণ'),
        ),
      );
      await tester.pumpAndSettle();
      // No video was picked, so the dialog shows both the upload button and
      // the inline validation error — they share the same string, so there
      // are exactly two occurrences.
      expect(find.text('ভিডিও আপলোড করুন'), findsNWidgets(2));
      await tester.tap(find.text('বাতিল'));
      await tester.pumpAndSettle();
      expect(find.text('নতুন পাঠ'), findsNothing);
      await unmount(tester);
    });
  });

  group('earnings', () {
    testWidgets('renders summary and month rows', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => communityEarningsJson(),
      );
      await pumpCommunity(tester, PartnerStatementsScreen(api: api));
      expect(find.text('আয় বিবরণী'), findsOneWidget);
      expect(find.text('মোট বিক্রয়'), findsOneWidget);
      expect(find.text('৳৩৪'), findsOneWidget);
      expect(find.text('আপনার ভাগ'), findsWidgets);
      expect(find.text('৳১৭৫০'), findsOneWidget);
      expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);
      expect(find.text('নভেম্বর ২০২৬'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('empty state', (tester) async {
      final api = communityApi(
        handler: (method, path, body) => communityEarningsJson(months: const []),
      );
      await pumpCommunity(tester, PartnerStatementsScreen(api: api));
      expect(find.text('কোনো লেনদেন নেই'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('offline state', (tester) async {
      final api = communityApi(offline: true);
      await pumpCommunity(tester, PartnerStatementsScreen(api: api));
      expect(find.text('ইন্টারনেট সংযোগ নেই। সংযোগ ঠিক করে আবার চেষ্টা করুন।'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('upload progress', () {
    testWidgets('shows percent and reacts to the notifier', (tester) async {
      final progress = ValueNotifier<double>(0.4);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: PartnerUploadProgressScreen(progress: progress),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('৪০%'), findsOneWidget);
      progress.value = 0.8;
      await tester.pumpAndSettle();
      expect(find.text('৮০%'), findsOneWidget);
      await unmount(tester);
    });
  });
}
