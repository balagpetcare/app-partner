import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/public_media_cache.dart';

void main() {
  test('only versioned upload paths without tokens are eligible', () {
    expect(
      PublicMediaCache.eligible(
        Uri.parse('https://example.org/api/mobile/uploads/abc-123'),
      ),
      isTrue,
    );
    for (final url in [
      'https://example.org/api/mobile/uploads/abc?token=secret',
      'https://example.org/api/telemed/chat/attachments/abc',
      'https://example.org/api/mobile/service-videos/a/hls/master.m3u8?pt=x',
      'https://user@example.org/api/mobile/uploads/abc',
    ]) {
      expect(PublicMediaCache.eligible(Uri.parse(url)), isFalse);
    }
  });

  test('reuses public bytes on disk, coalesces requests and respects no-store', () async {
    final directory = await Directory.systemTemp.createTemp(
      'prani-cache-test-',
    );
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = HttpClient();
    var requests = 0;
    server.listen((request) async {
      requests++;
      request.response.headers.set(
        HttpHeaders.cacheControlHeader,
        request.uri.path.endsWith('/private')
            ? 'private, no-store'
            : 'public, max-age=3600',
      );
      request.response.add([1, 2, 3]);
      await request.response.close();
    });
    try {
      final root =
          'http://${server.address.address}:${server.port}/api/mobile/uploads';
      final uri = Uri.parse('$root/public');
      final cache = PublicMediaCache(directory: directory, client: client);
      final results = await Future.wait([cache.load(uri), cache.load(uri)]);
      expect(results.first, [1, 2, 3]);
      expect(requests, 1);
      final restarted = PublicMediaCache(directory: directory, client: client);
      expect(await restarted.load(uri), [1, 2, 3]);
      expect(await restarted.cachedFile(uri), isNotNull);
      expect(requests, 1);
      final private = Uri.parse('$root/private');
      await cache.load(private);
      expect(await cache.cachedFile(private), isNull);
      expect(requests, 3);
    } finally {
      client.close(force: true);
      await server.close(force: true);
      await directory.delete(recursive: true);
    }
  });
}
