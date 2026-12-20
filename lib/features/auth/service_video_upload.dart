import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../core/network/partner_api.dart';

/// Streams a selected clip to the media service's signed upload URLs.
Future<String> uploadOfferingVideo(
  PartnerApi api,
  PlatformFile selected,
) async {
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
    throw const ApiFailure('Select an MP4, MOV or WebM video up to 200 MB.');
  }
  final file = File(path);
  final init = await api.request(
    'POST',
    '/api/media/uploads',
    body: {
      'fileName': selected.name,
      'mimeType': mime,
      'sizeBytes': selected.size,
      'purpose': 'SERVICE_OFFERING_VIDEO',
    },
  );
  final id = init['uploadId'] as String;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  Future<String?> put(String url, int start, int end) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw const FormatException('Invalid upload URL');
    }
    final request = await client.putUrl(uri);
    request.contentLength = end - start;
    await request.addStream(file.openRead(start, end));
    final response = await request.close();
    final etag = response.headers
        .value(HttpHeaders.etagHeader)
        ?.replaceAll('"', '');
    await response.drain<void>();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiFailure('Video upload failed (${response.statusCode})');
    }
    return etag;
  }

  try {
    final parts = <Map<String, dynamic>>[];
    if (init['mode'] == 'SINGLE') {
      await put(init['uploadUrl'] as String, 0, selected.size);
    } else if (init['mode'] == 'MULTIPART') {
      final size = init['partSizeBytes'] as int;
      final count = init['partCount'] as int;
      for (var first = 1; first <= count; first += 20) {
        final numbers = [
          for (var n = first; n <= count && n < first + 20; n++) n,
        ];
        final signed = await api.request(
          'POST',
          '/api/media/uploads/$id/parts',
          body: {'partNumbers': numbers},
        );
        for (final part in (signed['parts'] as List).whereType<Map>()) {
          final n = part['partNumber'] as int;
          final start = (n - 1) * size;
          final end = (start + size).clamp(0, selected.size);
          final etag = await put(part['url'] as String, start, end);
          if (etag == null || etag.isEmpty) {
            throw const FormatException('Missing upload ETag');
          }
          parts.add({'partNumber': n, 'etag': etag, 'sizeBytes': end - start});
        }
      }
    } else {
      throw const FormatException('Unknown upload mode');
    }
    final done = await api.request(
      'POST',
      '/api/media/uploads/$id/complete',
      body: {if (parts.isNotEmpty) 'parts': parts},
    );
    return done['mediaId'] as String;
  } catch (_) {
    try {
      await api.request('POST', '/api/media/uploads/$id/abort', body: {});
    } catch (_) {}
    rethrow;
  } finally {
    client.close(force: true);
  }
}
