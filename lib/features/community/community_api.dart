// Partner community API client. The partner app's `PartnerApi` unwraps the
// `{ok, data}` envelope but only accepts Map payloads, while several community
// routes answer with list payloads (`/courses`, conversations, messages,
// notifications …). This client therefore performs its own HTTP calls with
// the partner session token (read from secure storage) and the same envelope
// rules as the contract, with one refresh-and-retry on a 401.
//
// A `PartnerTransport` can be injected for tests (the same seam the rest of
// the partner app uses): it receives (method, path, body) and returns the
// unwrapped `data` payload.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// file_picker is a direct dependency of this app (used by the media manager).
// ignore_for_file: depend_on_referenced_packages
import 'package:file_picker/file_picker.dart';

import '../../core/network/partner_api.dart';
import 'community_models.dart';

/// Thrown when the community backend is unreachable (no network / offline).
class CommunityOfflineError implements Exception {
  const CommunityOfflineError();
  @override
  String toString() => 'CommunityOfflineError';
}

class PartnerCommunityApi {
  PartnerCommunityApi(this.api, {PartnerTransport? transport})
    // ignore: prefer_initializing_formals
    : _transport = transport;

  final PartnerApi api;
  final PartnerTransport? _transport;

  static const _timeout = Duration(seconds: 15);

  /// Resolves a relative media URL (`/api/…`) to an absolute one using the
  /// app's API origin. Absolute http(s) URLs pass through unchanged.
  String resolveUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('/api/')) return '${api.baseUrl}$trimmed';
    return trimmed;
  }

  /// Low-level call: returns the `data` payload of the envelope (any type).
  Future<dynamic> _call(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final transport = _transport;
    if (transport != null) {
      final result = await transport(method, path, body).timeout(_timeout);
      if (result == null) throw const ApiFailure('Invalid server response');
      return result;
    }
    if (!api.configured) throw const ApiFailure('API configuration required');
    final token = await api.readLocal('partner_access');
    if (token == null) throw const ApiFailure('Session expired', status: 401);

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .openUrl(method, Uri.parse(api.baseUrl).resolve(path))
          .timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(_timeout);
      final raw = await utf8.decoder.bind(response).join().timeout(_timeout);

      if (response.statusCode == 401) {
        final refreshed = await _tryRefresh();
        if (refreshed) return await _call(method, path, body: body);
        throw const ApiFailure('Session expired', status: 401);
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        throw ApiFailure(
          'Invalid server response',
          status: response.statusCode,
        );
      }
      if (decoded is! Map) throw const ApiFailure('Invalid server response');
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          ((decoded['ok'] != true) && (decoded['success'] != true))) {
        final error = decoded['error'];
        if (error is Map) {
          throw ApiFailure(
            error['message']?.toString() ?? 'Request failed',
            status: response.statusCode,
            code: error['code'] as String?,
            details: error['details'] is Map
                ? Map<String, dynamic>.from(error['details'] as Map)
                : null,
          );
        }
        throw ApiFailure('Request failed', status: response.statusCode);
      }
      final data = decoded['data'];
      return data ?? const <String, dynamic>{};
    } on ApiFailure {
      rethrow;
    } on SocketException {
      throw const ApiFailure('Network unavailable');
    } on HandshakeException {
      throw const ApiFailure('Secure connection failed');
    } on HttpException {
      throw const ApiFailure('Network unavailable');
    } on TimeoutException {
      throw const ApiFailure('Connection timed out');
    } catch (_) {
      throw const ApiFailure('Network unavailable');
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _tryRefresh() async {
    final refresh = await api.readLocal('partner_refresh');
    if (refresh == null) return false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .postUrl(Uri.parse(api.baseUrl).resolve('/api/mobile/auth/refresh'))
          .timeout(_timeout);
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode({'refreshToken': refresh})));
      final response = await request.close().timeout(_timeout);
      final raw = await utf8.decoder.bind(response).join().timeout(_timeout);
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['ok'] != true) return false;
      final data = decoded['data'];
      if (data is! Map) return false;
      await api.saveSession(CommunityJson.from(data));
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  // --- Switch --------------------------------------------------------------

  /// `GET /status` — the runtime feature switch. Always answers when the
  /// backend is reachable; any error means the community is off.
  Future<CommunityStatus> status() async {
    try {
      final value = await _call('GET', '/api/mobile/community/status');
      if (value is Map) {
        return CommunityStatus.fromJson(CommunityJson.from(value));
      }
      return const CommunityStatus();
    } catch (_) {
      return const CommunityStatus();
    }
  }

  // --- Posts ----------------------------------------------------------------

  Future<CommunityPost> createPost({
    required String bodyText,
    List<String> mediaAssetIds = const [],
    List<String> tags = const [],
    DateTime? scheduledAt,
    bool draft = false,
    String audience = 'EVERYONE',
    bool commentsEnabled = true,
    bool sharingEnabled = true,
    required String clientPostId,
  }) async {
    final value = await _call(
      'POST',
      '/api/mobile/community/posts',
      body: {
        'bodyText': bodyText,
        if (mediaAssetIds.isNotEmpty) 'mediaAssetIds': mediaAssetIds,
        if (tags.isNotEmpty) 'tags': tags,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        'draft': draft,
        'audience': audience,
        'commentsEnabled': commentsEnabled,
        'sharingEnabled': sharingEnabled,
        'clientPostId': clientPostId,
      },
    );
    return CommunityPost.fromJson(_requireMap(value, 'post'));
  }

  Future<void> updatePost(
    String id, {
    String? bodyText,
    String? audience,
    bool? commentsEnabled,
    bool? sharingEnabled,
    DateTime? scheduledAt,
    List<String>? tags,
    List<String>? mediaAssetIds,
  }) async {
    await _call(
      'PATCH',
      '/api/mobile/community/posts/$id',
      body: {
        'bodyText': ?bodyText,
        'audience': ?audience,
        'commentsEnabled': ?commentsEnabled,
        'sharingEnabled': ?sharingEnabled,
        'scheduledAt': ?(scheduledAt?.toUtc().toIso8601String()),
        'tags': ?tags,
        'mediaAssetIds': ?mediaAssetIds,
      },
    );
  }

  Future<void> publishNow(String id) =>
      _call('POST', '/api/mobile/community/posts/$id/publish');

  Future<void> cancelScheduled(String id) =>
      _call('POST', '/api/mobile/community/posts/$id/cancel');

  Future<void> deletePost(String id) =>
      _call('DELETE', '/api/mobile/community/posts/$id');

  Future<CommunityPost> post(String id) async => CommunityPost.fromJson(
    _requireMap(await _call('GET', '/api/mobile/community/posts/$id'), 'post'),
  );

  Future<List<CommunityPost>> myPosts({String? status}) async {
    final query = status == null ? '' : '?status=$status';
    final value = await _call('GET', '/api/mobile/community/posts/mine$query');
    final items = value is Map ? value['items'] : null;
    return items is List
        ? items
              .whereType<Map>()
              .map((e) => CommunityPost.fromJson(CommunityJson.from(e)))
              .toList()
        : const [];
  }

  Future<void> toggleReaction(String postId) =>
      _call('POST', '/api/mobile/community/posts/$postId/reactions');

  Future<CommunityJson> reaction(String postId, {required bool active}) async =>
      _requireMap(
        await _call(
          'POST',
          '/api/mobile/community/posts/$postId/reactions',
          body: {'active': active},
        ),
        'reaction',
      );

  // --- Feed & home ----------------------------------------------------------

  /// `/home` wraps every entry as `{type, post|section}`; `/feed` sends bare
  /// posts. The doctor app shows the posts of both.
  CommunityPostPage _postPage(dynamic value) {
    final map = value is Map ? value : const {};
    final items = map['items'];
    final cursor = (map['nextCursor'] ?? '').toString();
    final posts = <CommunityPost>[];
    if (items is List) {
      for (final item in items.whereType<Map>()) {
        final wrapped = item['post'];
        if (wrapped is Map) {
          posts.add(CommunityPost.fromJson(CommunityJson.from(wrapped)));
        } else if (item['type'] != 'section') {
          posts.add(CommunityPost.fromJson(CommunityJson.from(item)));
        }
      }
    }
    return (posts: posts, next: cursor.isEmpty ? null : cursor);
  }

  /// `GET /home?limit=&cursor=` — the interleaved home feed.
  Future<CommunityPostPage> homeFeed({String? cursor, int limit = 20}) async {
    final query = <String, String>{'limit': '$limit', 'cursor': ?cursor};
    return _postPage(
      await _call(
        'GET',
        '/api/mobile/community/home?${Uri(queryParameters: query).query}',
      ),
    );
  }

  /// `GET /feed?limit=&cursor=&tag=` — cursor-paginated post feed.
  Future<CommunityPostPage> feed({
    String? tag,
    String? cursor,
    int limit = 20,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      'cursor': ?cursor,
      'tag': ?tag,
    };
    return _postPage(
      await _call(
        'GET',
        '/api/mobile/community/feed?${Uri(queryParameters: query).query}',
      ),
    );
  }

  /// `GET /blocks` — the people this doctor has blocked.
  Future<List<CommunityJson>> blocks() async {
    final value = await _call('GET', '/api/mobile/community/blocks');
    return value is List
        ? value.whereType<Map>().map(CommunityJson.from).toList()
        : const [];
  }

  Future<void> unblock(String userId) =>
      _call('DELETE', '/api/mobile/community/profile/$userId/block');

  // --- Comments & sharing & reports ----------------------------------------

  /// `GET /posts/:id/comments` — the one-level comment tree.
  Future<List<CommunityComment>> comments(String postId) async {
    final value = await _call(
      'GET',
      '/api/mobile/community/posts/$postId/comments',
    );
    final items = value is List ? value : (value is Map ? value['items'] : null);
    return items is List
        ? items
              .whereType<Map>()
              .map((e) => CommunityComment.fromJson(CommunityJson.from(e)))
              .toList()
        : const [];
  }

  /// `POST /posts/:id/comments` — adds a comment (or a reply whose parent is
  /// a top-level comment; replying to a reply attaches to the same parent).
  Future<CommunityComment> addComment(
    String postId,
    String bodyText, {
    String? parentId,
    required String clientCommentId,
  }) async {
    final value = await _call(
      'POST',
      '/api/mobile/community/posts/$postId/comments',
      body: {
        'bodyText': bodyText,
        'clientCommentId': clientCommentId,
        'parentId': ?parentId,
      },
    );
    return CommunityComment.fromJson(_requireMap(value, 'comment'));
  }

  /// `DELETE /comments/:id` — removes one of your own comments.
  Future<void> deleteComment(String commentId) =>
      _call('DELETE', '/api/mobile/community/comments/$commentId');

  /// `POST /reports` — flags a post/comment/profile/course.
  Future<void> report(String targetType, String targetId, String reasonCode) =>
      _call(
        'POST',
        '/api/mobile/community/reports',
        body: {
          'targetType': targetType,
          'targetId': targetId,
          'reasonCode': reasonCode,
        },
      );

  /// `POST /posts/:id/shares` — records a share on a channel.
  Future<void> share(String postId, {String channel = 'system'}) => _call(
    'POST',
    '/api/mobile/community/posts/$postId/shares',
    body: {'channel': channel},
  );

  // --- Media ----------------------------------------------------------------

  /// Uploads one photo through the media service and returns the media asset
  /// id for `mediaAssetIds` (contract: `purpose=GENERAL_MEDIA`).
  Future<String> uploadPhoto(List<int> bytes, String mime) async {
    if (bytes.isEmpty ||
        bytes.length > 12 * 1024 * 1024 ||
        !['image/jpeg', 'image/png', 'image/webp'].contains(mime)) {
      throw const ApiFailure('ছবিটি আপলোড করা যায়নি।');
    }
    final extension = mime == 'image/png'
        ? 'png'
        : mime == 'image/webp'
        ? 'webp'
        : 'jpg';
    return _uploadViaMediaService(
      fileName: 'photo.$extension',
      mimeType: mime,
      sizeBytes: bytes.length,
      purpose: 'GENERAL_MEDIA',
      readPart: (start, end) async => bytes.sublist(start, end),
    );
  }

  /// Uploads one picked video to `/api/media/uploads` (init → parts → complete)
  /// with `purpose=EDUCATIONAL_CONTENT` and returns the media id.
  Future<String> uploadVideo(PlatformFile selected) async {
    final path = selected.path;
    final ext = selected.extension?.toLowerCase();
    final mime = {
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
    }[ext];
    if (path == null ||
        mime == null ||
        selected.size <= 0 ||
        selected.size > 200 * 1024 * 1024) {
      throw const ApiFailure('ভিডিওটি আপলোড করা যায়নি।');
    }
    final file = File(path);
    return _uploadViaMediaService(
      fileName: selected.name,
      mimeType: mime,
      sizeBytes: selected.size,
      purpose: 'EDUCATIONAL_CONTENT',
      readPart: (start, end) async =>
          (await file.openRead(start, end).toList()).expand((b) => b).toList(),
    );
  }

  Future<String> _uploadViaMediaService({
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required String purpose,
    required Future<List<int>> Function(int start, int end) readPart,
  }) async {
    final init = _requireMap(
      await _call(
        'POST',
        '/api/media/uploads',
        body: {
          'fileName': fileName,
          'mimeType': mimeType,
          'sizeBytes': sizeBytes,
          'purpose': purpose,
        },
      ),
      'upload',
    );
    final id = init['uploadId'] as String?;
    if (id == null || id.isEmpty) {
      throw const ApiFailure('আপলোড শুরু করা যায়নি।');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    Future<String?> put(String url, int start, int end) async {
      final uri = Uri.parse(url);
      if (uri.scheme != 'https' && uri.scheme != 'http') {
        throw const FormatException('Invalid upload URL');
      }
      final bytes = await readPart(start, end);
      final request = await client.putUrl(uri);
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close();
      final etag = response.headers
          .value(HttpHeaders.etagHeader)
          ?.replaceAll('"', '');
      await response.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const ApiFailure('আপলোড সম্পন্ন করা যায়নি।');
      }
      return etag;
    }

    try {
      final parts = <Map<String, dynamic>>[];
      if (_transport != null) {
        // With an injected transport there are no real signed upload URLs; the
        // fake's init already handed us an id, so skip the byte transfer.
      } else if (init['mode'] == 'SINGLE') {
        await put(init['uploadUrl'] as String, 0, sizeBytes);
      } else if (init['mode'] == 'MULTIPART') {
        final size = init['partSizeBytes'] as int;
        final count = init['partCount'] as int;
        for (var first = 1; first <= count; first += 20) {
          final numbers = [
            for (var n = first; n <= count && n < first + 20; n++) n,
          ];
          final signed = _requireMap(
            await _call(
              'POST',
              '/api/media/uploads/$id/parts',
              body: {'partNumbers': numbers},
            ),
            'parts',
          );
          for (final part in (signed['parts'] as List).whereType<Map>()) {
            final n = part['partNumber'] as int;
            final start = (n - 1) * size;
            final end = (start + size).clamp(0, sizeBytes);
            final etag = await put(part['url'] as String, start, end);
            if (etag == null || etag.isEmpty) {
              throw const FormatException('Missing upload ETag');
            }
            parts.add({
              'partNumber': n,
              'etag': etag,
              'sizeBytes': end - start,
            });
          }
        }
      } else {
        throw const FormatException('Unknown upload mode');
      }
      final done = _requireMap(
        await _call(
          'POST',
          '/api/media/uploads/$id/complete',
          body: {if (parts.isNotEmpty) 'parts': parts},
        ),
        'complete',
      );
      final mediaId = done['mediaId'] as String?;
      if (mediaId == null || mediaId.isEmpty) {
        throw const ApiFailure('আপলোড সম্পন্ন করা যায়নি।');
      }
      return mediaId;
    } catch (_) {
      try {
        await _call('POST', '/api/media/uploads/$id/abort', body: {});
      } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  // --- Messaging ------------------------------------------------------------

  Future<List<CommunityConversation>> inbox() async {
    final value = await _call(
      'GET',
      '/api/mobile/community/messages/conversations',
    );
    return value is List
        ? value
              .whereType<Map>()
              .map((e) => CommunityConversation.fromJson(CommunityJson.from(e)))
              .toList()
        : const [];
  }

  Future<CommunityJson> startConversation(String userId) async => _requireMap(
    await _call(
      'POST',
      '/api/mobile/community/messages/conversations',
      body: {'userId': userId},
    ),
    'conversation',
  );

  Future<List<CommunityMessage>> messages(
    String conversationId, {
    String? before,
  }) async {
    final query = before == null
        ? ''
        : '?before=${Uri.encodeQueryComponent(before)}';
    final value = await _call(
      'GET',
      '/api/mobile/community/messages/conversations/$conversationId/messages$query',
    );
    return value is List
        ? value
              .whereType<Map>()
              .map((e) => CommunityMessage.fromJson(CommunityJson.from(e)))
              .toList()
        : const [];
  }

  Future<CommunityMessage> sendMessage(
    String conversationId,
    String text,
    String clientMessageId,
  ) async => CommunityMessage.fromJson(
    _requireMap(
      await _call(
        'POST',
        '/api/mobile/community/messages/conversations/$conversationId/messages',
        body: {'bodyText': text, 'clientMessageId': clientMessageId},
      ),
      'message',
    ),
  );

  Future<void> markConversationRead(String conversationId, String messageId) =>
      _call(
        'POST',
        '/api/mobile/community/messages/conversations/$conversationId/read',
        body: {'messageId': messageId},
      );

  Future<void> hideConversation(String conversationId, String messageId) =>
      _call(
        'POST',
        '/api/mobile/community/messages/conversations/$conversationId/hide',
        body: {'messageId': messageId},
      );

  Future<void> muteConversation(String conversationId) => _call(
    'POST',
    '/api/mobile/community/messages/conversations/$conversationId/mute',
  );

  Future<CommunityJson> messagingSettingFull() async => _requireMap(
    await _call('GET', '/api/mobile/community/doctor/messaging'),
    'setting',
  );

  Future<void> setMessaging(bool accepts) => _call(
    'PATCH',
    '/api/mobile/community/doctor/messaging',
    body: {'acceptsMessages': accepts},
  );

  // --- Notifications --------------------------------------------------------

  Future<List<CommunityNotificationItem>> notifications(
    String scope, {
    int limit = 50,
  }) async {
    final value = await _call(
      'GET',
      '/api/mobile/community/notifications?scope=$scope&limit=$limit',
    );
    return value is List
        ? value
              .whereType<Map>()
              .map(
                (e) =>
                    CommunityNotificationItem.fromJson(CommunityJson.from(e)),
              )
              .toList()
        : const [];
  }

  Future<CommunityUnread> unreadCounts() async => CommunityUnread.fromJson(
    _requireMap(
      await _call('GET', '/api/mobile/community/notifications/unread'),
      'unread',
    ),
  );

  Future<void> markNotificationsRead(
    List<String> ids, {
    bool all = false,
    String? scope,
  }) async {
    if (ids.isEmpty && !all) return;
    await _call(
      'POST',
      '/api/mobile/community/notifications/read',
      body: all
          ? {'all': true, 'scope': scope ?? 'GENERAL'}
          : {'notificationIds': ids},
    );
  }

  // --- People ---------------------------------------------------------------

  Future<CommunityProfileSummary> profile(
    String userId, {
    String? cursor,
  }) async {
    final query = cursor == null
        ? ''
        : '?cursor=${Uri.encodeQueryComponent(cursor)}';
    return CommunityProfileSummary.fromJson(
      _requireMap(
        await _call('GET', '/api/mobile/community/profile/$userId$query'),
        'profile',
      ),
    );
  }

  // --- Courses, doctor ------------------------------------------------------

  Future<List<CommunityCourse>> doctorCourses() async {
    final value = await _call('GET', '/api/mobile/community/doctor/courses');
    return value is List
        ? value
              .whereType<Map>()
              .map((e) => CommunityCourse.fromJson(CommunityJson.from(e)))
              .toList()
        : const [];
  }

  Future<CommunityCourse> course(String id) async => CommunityCourse.fromJson(
    _requireMap(
      await _call('GET', '/api/mobile/community/courses/$id'),
      'course',
    ),
  );

  Future<CommunityCourse> createCourse({
    required String title,
    required String description,
    required int priceBdt,
    String? coverAssetId,
  }) async => CommunityCourse.fromJson(
    _requireMap(
      await _call(
        'POST',
        '/api/mobile/community/courses',
        body: {
          'title': title,
          'description': description,
          'priceBdt': priceBdt,
          'coverAssetId': ?coverAssetId,
        },
      ),
      'course',
    ),
  );

  Future<CommunityCourse> updateCourse(
    String id, {
    String? title,
    String? description,
    int? priceBdt,
    String? coverAssetId,
  }) async => CommunityCourse.fromJson(
    _requireMap(
      await _call(
        'PUT',
        '/api/mobile/community/courses/$id',
        body: {
          'title': ?title,
          'description': ?description,
          'priceBdt': ?priceBdt,
          'coverAssetId': ?coverAssetId,
        },
      ),
      'course',
    ),
  );

  Future<void> submitCourse(String id) =>
      _call('POST', '/api/mobile/community/courses/$id/submit');

  Future<void> archiveCourse(String id) =>
      _call('POST', '/api/mobile/community/courses/$id/archive');

  Future<CommunityLesson> createLesson(
    String courseId, {
    required String title,
    required String mediaAssetId,
    required bool isFree,
    int previewSeconds = 0,
  }) async => CommunityLesson.fromJson(
    _requireMap(
      await _call(
        'POST',
        '/api/mobile/community/courses/$courseId/lessons',
        body: {
          'title': title,
          'mediaAssetId': mediaAssetId,
          'isFree': isFree,
          'previewSeconds': previewSeconds,
        },
      ),
      'lesson',
    ),
  );

  Future<void> updateLesson(
    String courseId,
    String lessonId, {
    String? title,
    String? mediaAssetId,
    bool? isFree,
    int? previewSeconds,
  }) => _call(
    'PUT',
    '/api/mobile/community/courses/$courseId/lessons/$lessonId',
    body: {
      'title': ?title,
      'mediaAssetId': ?mediaAssetId,
      'isFree': ?isFree,
      'previewSeconds': ?previewSeconds,
    },
  );

  Future<void> deleteLesson(String courseId, String lessonId) => _call(
    'DELETE',
    '/api/mobile/community/courses/$courseId/lessons/$lessonId',
  );

  Future<void> orderLessons(String courseId, List<String> lessonIds) => _call(
    'PUT',
    '/api/mobile/community/courses/$courseId/lesson-order',
    body: {'lessonIds': lessonIds},
  );

  Future<CommunityEarnings> earnings() async => CommunityEarnings.fromJson(
    _requireMap(
      await _call('GET', '/api/mobile/community/doctor/earnings'),
      'earnings',
    ),
  );

  /// `GET /courses/:id/lessons/:lessonId/playback` — HLS playback for a lesson
  /// (`{playlistUrl,posterUrl,expiresAt,durationSec,resumeAt}`).
  Future<CommunityJson> lessonPlayback(String courseId, String lessonId) async =>
      _requireMap(
        await _call(
          'GET',
          '/api/mobile/community/courses/$courseId/lessons/$lessonId/playback',
        ),
        'playback',
      );

  // --- Helpers --------------------------------------------------------------

  CommunityJson _requireMap(dynamic value, String what) {
    if (value is! Map) {
      throw const ApiFailure('Invalid server response');
    }
    return CommunityJson.from(value);
  }
}
