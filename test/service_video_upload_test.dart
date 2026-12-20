import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/service_video_upload.dart';

class _MediaApi extends PartnerApi {
  _MediaApi(this.url, {required this.multipart});
  final String url;
  final bool multipart;
  Json? completed;
  bool aborted = false;

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path == '/api/media/uploads') {
      expect(body!['purpose'], 'SERVICE_OFFERING_VIDEO');
      return {
        'uploadId': 'upload1',
        'mode': multipart ? 'MULTIPART' : 'SINGLE',
        'uploadUrl': url,
        'partSizeBytes': 2,
        'partCount': 2,
      };
    }
    if (path.endsWith('/parts')) {
      return {
        'parts': [
          for (final n in body!['partNumbers'] as List<int>)
            {'partNumber': n, 'url': url},
        ],
      };
    }
    if (path.endsWith('/complete')) {
      completed = body;
      return {'mediaId': 'asset1'};
    }
    if (path.endsWith('/abort')) aborted = true;
    return {};
  }
}

void main() {
  for (final multipart in [false, true]) {
    test(
      'uploads a local clip in ${multipart ? 'parts' : 'one request'}',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final received = <int>[];
        server.listen((request) async {
          received.addAll(
            await request.fold<List<int>>([], (a, b) => a..addAll(b)),
          );
          request.response.headers.set(HttpHeaders.etagHeader, '"tag"');
          await request.response.close();
        });
        final dir = await Directory.systemTemp.createTemp('service-video-test');
        try {
          final file = File('${dir.path}/clip.mp4');
          await file.writeAsBytes([1, 2, 3, 4]);
          final api = _MediaApi(
            'http://127.0.0.1:${server.port}/upload',
            multipart: multipart,
          );
          final id = await uploadOfferingVideo(
            api,
            PlatformFile(name: 'clip.mp4', size: 4, path: file.path),
          );
          expect(id, 'asset1');
          expect(received, [1, 2, 3, 4]);
          expect(api.aborted, false);
          if (multipart) {
            expect((api.completed!['parts'] as List).length, 2);
          }
        } finally {
          await server.close(force: true);
          await dir.delete(recursive: true);
        }
      },
    );
  }
}
