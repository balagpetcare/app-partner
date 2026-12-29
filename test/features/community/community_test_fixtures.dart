// Partner community test fixtures. A fake [PartnerApi] transport that
// answers with exactly the contract's JSON (API-CONTRACT.md), plus named
// builders for each payload shape. The transport receives (method, path,
// body) and returns the unwrapped `data` payload; throw [ApiFailure] to
// simulate a failed request.

import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/community/community_api.dart';

/// Builds a [PartnerCommunityApi] whose transport is [handler]. The handler
/// must return the `data` payload of the `{ok, data}` envelope.
PartnerCommunityApi communityApi({
  Object? Function(String method, String path, Map<String, dynamic>? body)?
      handler,
  bool offline = false,
  Object? failWith,
  List<String>? calls,
}) {
  assert(handler != null || offline || failWith != null, 'need a handler or failure mode');
  return PartnerCommunityApi(
    PartnerApi(
      baseUrl: 'http://test',
      transport: (method, path, body) async {
        // Complete on a later event-loop turn so FutureBuilder (which attaches
        // its listener on the next frame) is already listening when the future
        // settles — otherwise a rejecting future reports an unhandled error.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        calls?.add('$method $path');
        if (offline) throw const ApiFailure('Network unavailable');
        if (failWith != null) throw failWith;
        return handler!(method, path, body);
      },
    ),
    transport: (method, path, body) async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      calls?.add('$method $path');
      if (offline) throw const ApiFailure('Network unavailable');
      if (failWith != null) throw failWith;
      return handler!(method, path, body);
    },
  );
}

/// `GET /status` payload.
Map<String, dynamic> communityStatusJson({
  bool enabled = true,
  String userId = 'u1',
  bool isDoctor = true,
  List<String> tags = const [],
}) =>
    {
      'enabled': enabled,
      'userId': userId,
      'isDoctor': isDoctor,
      'tags': tags,
    };

/// A post as the backend returns it.
Map<String, dynamic> communityPostJson({
  String id = 'p1',
  String authorId = 'u1',
  String authorName = 'ডা. রহমান',
  bool authorIsDoctor = true,
  String bodyText = 'গরুর খাদ্য নিয়ে আলোচনা',
  String status = 'PUBLISHED',
  String? scheduledAt,
  int likeCount = 4,
  int commentCount = 2,
  int shareCount = 1,
  bool liked = false,
  bool mine = true,
  String createdAt = '2026-12-28T10:00:00',
  List<Map<String, dynamic>> media = const [],
}) =>
    {
      'id': id,
      'authorId': authorId,
      'authorName': authorName,
      'authorIsDoctor': authorIsDoctor,
      'bodyText': bodyText,
      'kind': media.isEmpty ? 'TEXT' : 'IMAGE',
      'status': status,
      'scheduledAt': scheduledAt,
      'audience': 'EVERYONE',
      'commentsEnabled': true,
      'sharingEnabled': true,
      'likeCount': likeCount,
      'commentCount': commentCount,
      'shareCount': shareCount,
      'liked': liked,
      'mine': mine,
      'createdAt': createdAt,
      'media': media,
    };

/// A course as the backend returns it (doctor-visible fields).
Map<String, dynamic> communityCourseJson({
  String id = 'c1',
  String title = 'গবাদি পশুর পুষ্টি',
  String description = 'দুধ ও মাংসের জন্য সঠিক খাদ্য তালিকা।',
  int priceBdt = 299,
  String status = 'PUBLISHED',
  int freeLessonCount = 1,
  String? reviewNote,
  String? coverUrl,
  bool owned = true,
  bool locked = false,
  List<Map<String, dynamic>> lessons = const [
    {
      'id': 'l1',
      'courseId': 'c1',
      'title': 'ভূমিকা',
      'sortOrder': 1,
      'isFree': true,
      'videoStatus': 'READY',
      'durationSec': 120,
      'seconds': 0,
    },
    {
      'id': 'l2',
      'courseId': 'c1',
      'title': 'খাদ্য তালিকা',
      'sortOrder': 2,
      'isFree': false,
      'videoStatus': 'READY',
      'durationSec': 300,
      'seconds': 0,
    },
  ],
}) =>
    {
      'id': id,
      'doctorId': 'doc1',
      'title': title,
      'description': description,
      'priceBdt': priceBdt,
      'status': status,
      'freeLessonCount': freeLessonCount,
      'reviewNote': reviewNote,
      'coverUrl': coverUrl,
      'lessons': lessons,
      'publishedAt': '2026-12-01T09:00:00',
      'owned': owned,
      'mine': true,
      'locked': locked,
    };

/// Own profile summary as `GET /profile/me` returns it.
Map<String, dynamic> communityProfileJson({
  String name = 'ডা. রহমান',
  String role = 'DOCTOR',
  String area = 'ঢাকা',
  int followers = 12,
  int following = 3,
  int postCount = 5,
  bool acceptsMessages = true,
  bool canMessage = true,
  List<Map<String, dynamic>> posts = const [],
  List<Map<String, dynamic>> courses = const [],
}) =>
    {
      'name': name,
      'role': role,
      'area': area,
      'isDoctor': true,
      'headline': 'পশু চিকিৎসক',
      'mine': true,
      'profile': {
        'acceptsMessages': acceptsMessages,
        'canMessage': canMessage,
      },
      'posts': posts,
      'courses': courses,
      'postCount': postCount,
      'followers': followers,
      'following': following,
      'isFollowing': false,
      'isBlocked': false,
    };

/// One conversation as `/messages/conversations` returns it.
Map<String, dynamic> communityConversationJson({
  String id = 'c1',
  String peerId = 'u2',
  String peerName = 'করিম',
  bool peerIsDoctor = false,
  bool unread = false,
  int unreadCount = 0,
  String lastMessageAt = '2026-12-28T10:00:00',
  List<Map<String, dynamic>> messages = const [],
}) =>
    {
      'id': id,
      'peerId': peerId,
      'peerName': peerName,
      'peerIsDoctor': peerIsDoctor,
      'lastMessageAt': lastMessageAt,
      'messages': messages,
      'unread': unread,
      'unreadCount': unreadCount,
      'muted': false,
    };

/// One message as the backend returns it.
Map<String, dynamic> communityMessageJson({
  String id = 'm1',
  String conversationId = 'c1',
  String senderId = 'u2',
  String clientMessageId = 'x1',
  String bodyText = 'নমস্কার',
  String status = 'SENT',
  String createdAt = '2026-12-28T10:00:00',
  bool mine = false,
}) =>
    {
      'id': id,
      'conversationId': conversationId,
      'senderId': senderId,
      'clientMessageId': clientMessageId,
      'bodyText': bodyText,
      'status': status,
      'createdAt': createdAt,
      'mine': mine,
    };

/// One notification as `/notifications` returns it.
Map<String, dynamic> communityNotificationJson({
  String id = 'n1',
  String type = 'LIKE',
  String scope = 'GENERAL',
  String title = 'করিম আপনার পোস্টে লাইক দিয়েছেন',
  String body = '',
  Map<String, dynamic> payload = const {},
  String? readAt,
  String createdAt = '2026-12-28T10:00:00',
}) =>
    {
      'id': id,
      'type': type,
      'scope': scope,
      'title': title,
      'body': body,
      'payload': payload,
      'count': 0,
      'readAt': readAt,
      'createdAt': createdAt,
    };

/// Earnings payload as `/doctor/earnings` returns it.
Map<String, dynamic> communityEarningsJson({
  int totalSales = 34,
  int totalShareBdt = 1750,
  List<Map<String, dynamic>> months = const [
    {'month': 'ডিসেম্বর ২০২৬', 'sales': 20, 'gross': 10000, 'share': 1000},
    {'month': 'নভেম্বর ২০২৬', 'sales': 14, 'gross': 7500, 'share': 750},
  ],
}) =>
    {
      'months': months,
      'totalSales': totalSales,
      'totalShareBdt': totalShareBdt,
    };

/// Messaging setting payload.
Map<String, dynamic> messagingSettingJson({bool isDoctor = true, bool acceptsMessages = true}) =>
    {'isDoctor': isDoctor, 'acceptsMessages': acceptsMessages};
