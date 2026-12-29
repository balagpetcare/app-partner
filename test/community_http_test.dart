// Real local HTTP coverage for the partner community client. Starts a
// `dart:io` HttpServer on 127.0.0.1, gives the app its address as the base
// URL (no injected transport), answers exact paths with the contract's
// envelopes and records what the client sent. Unknown paths return 404.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
// The platform-interface package is already in the app's dependency graph via
// flutter_secure_storage; importing it here does not add a new package.
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/community/community_api.dart';

class _Server {
  _Server(this.server, {this.videoMode = 'SINGLE'});
  final HttpServer server;
  final String videoMode;
  final paths = <String>[];
  final bodies = <String, Map<String, dynamic>>{};

  Future<void> handle(HttpRequest request) async {
    paths.add(
      '${request.method} ${request.uri.path}${request.uri.hasQuery ? '?${request.uri.query}' : ''}',
    );
    final raw = await utf8.decoder.bind(request).join();
    if (raw.isNotEmpty &&
        request.headers.contentType?.mimeType == 'application/json') {
      bodies[request.uri.path] = jsonDecode(raw) as Map<String, dynamic>;
    }
    final path = request.uri.path;
    if (request.method == 'PUT' && path.startsWith('/signed/')) {
      request.response.statusCode = 200;
      request.response.headers.set(HttpHeaders.etagHeader, '"etag1"');
      await request.response.close();
      return;
    }
    if (request.uri.path != '/api/mobile/community/status' &&
        request.uri.path != '/api/mobile/community/home' &&
        request.uri.path != '/api/mobile/community/feed' &&
        request.uri.path != '/api/mobile/community/posts' &&
        !request.uri.path.endsWith('/comments') &&
        !request.uri.path.contains('/messages/conversations') &&
        request.uri.path != '/api/media/uploads' &&
        request.uri.path != '/api/mobile/community/courses' &&
        !request.uri.path.endsWith('/lessons') &&
        !request.uri.path.endsWith('/submit') &&
        !request.uri.path.endsWith('/playback') &&
        request.uri.path != '/api/mobile/community/reports' &&
        !request.uri.path.endsWith('/shares') &&
        !request.uri.path.endsWith('/complete') &&
        !request.uri.path.endsWith('/parts') &&
        !request.uri.path.endsWith('/abort') &&
        !request.uri.path.startsWith('/api/mobile/community/comments/') &&
        !request.uri.path.endsWith('/publish') &&
        !request.uri.path.endsWith('/cancel') &&
        !request.uri.path.endsWith('/reactions') &&
        !request.uri.path.contains('/api/mobile/community/posts/')) {
      request.response.statusCode = 404;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'not found'}}));
      await request.response.close();
      return;
    }

    dynamic data = <String, dynamic>{};
    if (path == '/api/mobile/community/status') {
      data = {'enabled': true, 'userId': 'u1', 'isDoctor': true, 'tags': ['CATTLE']};
    } else if (path == '/api/mobile/community/home' ||
        path == '/api/mobile/community/feed') {
      data = {
        'items': [
          {
            'id': 'p1',
            'authorId': 'u1',
            'authorName': 'ডা. রহমান',
            'authorIsDoctor': true,
            'bodyText': 'hello',
            'kind': 'TEXT',
            'status': 'PUBLISHED',
            'audience': 'EVERYONE',
            'commentsEnabled': true,
            'sharingEnabled': true,
            'media': [],
          },
        ],
        'nextCursor': null,
      };
    } else if (path == '/api/mobile/community/posts') {
      data = {
        'id': 'p1',
        'authorId': 'u1',
        'authorName': 'ডা. রহমান',
        'bodyText': (bodies['/api/mobile/community/posts']?['bodyText'] ?? 'hello'),
        'kind': 'TEXT',
        'status': 'PUBLISHED',
        'audience': 'EVERYONE',
        'commentsEnabled': true,
        'sharingEnabled': true,
        'media': [],
      };
    } else if (path == '/api/mobile/community/courses') {
      data = {
        'id': 'c1',
        'doctorId': 'doc1',
        'title': 'কোর্স',
        'description': 'desc',
        'priceBdt': 0,
        'status': 'DRAFT',
        'lessons': [],
        'owned': false,
        'mine': true,
      };
    } else if (path.endsWith('/lessons')) {
      data = {
        'id': 'l1',
        'courseId': 'c1',
        'title': 'পাঠ',
        'mediaAssetId': 'video1',
        'isFree': true,
        'videoStatus': 'READY',
      };
    } else if (path.endsWith('/playback')) {
      data = {
        'playlistUrl': '/api/media/playlist.m3u8',
        'posterUrl': '/api/media/poster.jpg',
        'expiresAt': '2099-01-01T00:00:00Z',
        'durationSec': 30,
        'resumeAt': 0,
      };
    } else if (path.endsWith('/submit') ||
        path.endsWith('/publish') ||
        path.endsWith('/cancel') ||
        path.endsWith('/abort') ||
        path.endsWith('/reactions')) {
      data = <String, dynamic>{};
    } else if (path == '/api/mobile/community/reports') {
      data = <String, dynamic>{};
    } else if (path.endsWith('/shares')) {
      data = {'shareCount': 1};
    } else if (path == '/api/media/uploads') {
      if (videoMode == 'MULTIPART') {
        data = {
          'uploadId': 'u1',
          'mode': 'MULTIPART',
          'partSizeBytes': 2,
          'partCount': 2,
        };
      } else {
        data = {
          'uploadId': 'u1',
          'mode': 'SINGLE',
          'uploadUrl': 'http://${server.address.host}:${server.port}/signed/u1',
        };
      }
    } else if (path.endsWith('/parts')) {
      data = {
        'parts': [
          {'partNumber': 1, 'url': 'http://${server.address.host}:${server.port}/signed/u1'},
          {'partNumber': 2, 'url': 'http://${server.address.host}:${server.port}/signed/u1'},
        ],
      };
    } else if (path.endsWith('/complete')) {
      data = {'mediaId': 'video1'};
    } else if (path.endsWith('/comments')) {
      if (request.method == 'POST') {
        data = {
          'id': 'c1',
          'postId': 'p1',
          'authorId': 'u1',
          'authorName': 'ডা. রহমান',
          'bodyText': (bodies[path]?['bodyText'] ?? 'nice'),
          'mine': true,
          'clientCommentId': bodies[path]?['clientCommentId'],
        };
      } else {
        data = {'items': <Map<String, dynamic>>[]};
      }
    } else if (path.startsWith('/api/mobile/community/comments/')) {
      data = <String, dynamic>{};
    } else if (path.contains('/messages/conversations')) {
      if (path.endsWith('/messages')) {
        data = {
          'id': 'm1',
          'conversationId': 'c1',
          'senderId': 'u1',
          'clientMessageId': bodies[path]?['clientMessageId'],
          'bodyText': bodies[path]?['bodyText'],
          'status': 'SENT',
          'mine': true,
        };
      } else if (path.endsWith('/conversations')) {
        data = <Map<String, dynamic>>[];
      } else {
        data = <String, dynamic>{};
      }
    } else if (path.startsWith('/api/mobile/community/posts/')) {
      data = {
        'id': 'p1',
        'authorId': 'u1',
        'authorName': 'ডা. রহমান',
        'bodyText': 'detail',
        'kind': 'TEXT',
        'status': 'PUBLISHED',
        'audience': 'EVERYONE',
        'commentsEnabled': true,
        'sharingEnabled': true,
        'media': [],
      };
    }

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({'ok': true, 'data': data}));
    await request.response.close();
  }
}

void _useInMemoryStorage() {
  FlutterSecureStoragePlatform.instance =
      TestFlutterSecureStoragePlatform({'partner_access': 'test-token'});
}

PartnerApi _partnerApi(HttpServer server) => PartnerApi(
  baseUrl: 'http://127.0.0.1:${server.port}',
  storage: const FlutterSecureStorage(),
);

void main() {
  test('real HTTP: status, home, feed, post+photo, course, lesson, submit, '
      'comments add/delete, share, report, message', () async {
    _useInMemoryStorage();
    final server = await HttpServer.bind('127.0.0.1', 0);
    final harness = _Server(server);
    server.listen(harness.handle);
    try {
      final api = PartnerCommunityApi(_partnerApi(server));
      expect((await api.status()).enabled, isTrue);

      expect((await api.homeFeed()).posts.length, 1);
      expect((await api.feed(tag: 'CATTLE')).posts.length, 1);

      final created = await api.createPost(
        bodyText: 'hello',
        clientPostId: 'client-1',
      );
      expect(created.id, 'p1');

      final photoId = await api.uploadPhoto([1, 2, 3], 'image/jpeg');
      expect(photoId, 'video1'); // media service returns mediaId in this fixture

      final videoFile = File('${Directory.systemTemp.path}/community-http.mp4')
        ..writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4]));
      final videoId = await api.uploadVideo(
        PlatformFile(name: 'x.mp4', size: 4, path: videoFile.path),
      );
      expect(videoId, 'video1');

      final course = await api.createCourse(
        title: 'কোর্স',
        description: 'desc',
        priceBdt: 0,
      );
      expect(course.id, 'c1');

      final lesson = await api.createLesson(
        'c1',
        title: 'পাঠ',
        mediaAssetId: 'video1',
        isFree: true,
      );
      expect(lesson.id, 'l1');

      await api.submitCourse('c1');

      expect(await api.comments('p1'), isEmpty);
      final comment = await api.addComment('p1', 'nice', clientCommentId: 'comment-1');
      expect(comment.id, 'c1');
      await api.deleteComment('c1');

      await api.share('p1');
      await api.report('POST', 'p1', 'CONTENT');

      expect(await api.inbox(), isEmpty);
      final sent = await api.sendMessage('c1', 'hi', 'cm-1');
      expect(sent.clientMessageId, 'cm-1');

      expect(harness.paths, contains('GET /api/mobile/community/status'));
      expect(harness.paths, contains('GET /api/mobile/community/home?limit=20'));
      expect(
        harness.paths,
        contains('GET /api/mobile/community/feed?limit=20&tag=CATTLE'),
      );
      expect(harness.paths, contains('POST /api/mobile/community/posts'));
      expect(harness.paths, contains('POST /api/media/uploads'));
      expect(harness.paths, contains('PUT /signed/u1'));
      expect(harness.paths, contains('POST /api/media/uploads/u1/complete'));
      expect(harness.paths, contains('POST /api/mobile/community/courses'));
      expect(
        harness.paths,
        contains('POST /api/mobile/community/courses/c1/lessons'),
      );
      expect(
        harness.paths,
        contains('POST /api/mobile/community/courses/c1/submit'),
      );
      expect(
        harness.paths,
        contains('GET /api/mobile/community/posts/p1/comments'),
      );
      expect(
        harness.paths,
        contains('POST /api/mobile/community/posts/p1/comments'),
      );
      expect(
        harness.paths,
        contains('DELETE /api/mobile/community/comments/c1'),
      );
      expect(
        harness.paths,
        contains('POST /api/mobile/community/posts/p1/shares'),
      );
      expect(harness.paths, contains('POST /api/mobile/community/reports'));
      expect(
        harness.bodies['/api/mobile/community/posts']!['clientPostId'],
        'client-1',
      );
      expect(
        harness.bodies['/api/mobile/community/posts/p1/comments']![
            'clientCommentId'],
        'comment-1',
      );
      videoFile.deleteSync();
    } finally {
      await server.close(force: true);
    }
  });

  test('real HTTP video upload MULTIPART includes signed part PUTs', () async {
    _useInMemoryStorage();
    final server = await HttpServer.bind('127.0.0.1', 0);
    final harness = _Server(server, videoMode: 'MULTIPART');
    server.listen(harness.handle);
    try {
      final api = PartnerCommunityApi(_partnerApi(server));
      final file = File('${Directory.systemTemp.path}/community-http-mp.mp4')
        ..writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4]));
      final id = await api.uploadVideo(
        PlatformFile(name: 'x.mp4', size: 4, path: file.path),
      );
      expect(id, 'video1');
      expect(harness.paths, contains('POST /api/media/uploads'));
      expect(harness.paths, contains('POST /api/media/uploads/u1/parts'));
      // 2 parts → 2 signed PUTs + the init upload.
      expect(harness.paths.where((p) => p == 'PUT /signed/u1').length, 2);
      expect(harness.paths, contains('POST /api/media/uploads/u1/complete'));
      file.deleteSync();
    } finally {
      await server.close(force: true);
    }
  });

  test('real HTTP error envelope {ok:false}', () async {
    _useInMemoryStorage();
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((request) async {
      request.response.statusCode = 422;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'ok': false,
          'error': {'code': 'BAD', 'message': 'bad'},
        }),
      );
      await request.response.close();
    });
    try {
      final api = PartnerCommunityApi(_partnerApi(server));
      await expectLater(
        api.createPost(bodyText: 'x', clientPostId: 'x'),
        throwsA(isA<ApiFailure>()),
      );
    } finally {
      await server.close(force: true);
    }
  });

  test('real HTTP error envelope {success:false}', () async {
    _useInMemoryStorage();
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((request) async {
      request.response.statusCode = 422;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'success': false,
          'error': {'code': 'BAD', 'message': 'bad'},
        }),
      );
      await request.response.close();
    });
    try {
      final api = PartnerCommunityApi(_partnerApi(server));
      await expectLater(
        api.createPost(bodyText: 'x', clientPostId: 'x'),
        throwsA(isA<ApiFailure>()),
      );
    } finally {
      await server.close(force: true);
    }
  });
}
