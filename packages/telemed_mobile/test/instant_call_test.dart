import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

Future<Uint8List> _download(String _) async => Uint8List(0);

void main() {
  testWidgets('doctor can answer an instant request from appointments', (
    tester,
  ) async {
    final requests = <String>[];
    Future<TelemedJson> request(
      String method,
      String path, [
      TelemedJson? body,
    ]) async {
      requests.add('$method $path');
      if (path.endsWith('/instant/mine?role=doctor')) {
        return {
          'consultations': [
            {'id': 'instant-test', 'status': 'AWAITING_DOCTOR'},
          ],
        };
      }
      if (path.endsWith('/calls')) return {'id': 'call-test'};
      if (path.contains('/calls/')) return {'status': 'MISSED'};
      return {};
    }

    await tester.pumpWidget(
      MaterialApp(
        home: TelemedAppointmentsPage(
          request: request,
          download: _download,
          english: true,
          isDoctor: true,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Video call'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      requests,
      containsAllInOrder([
        'POST /api/telemed/instant/consultations/instant-test/accept',
        'POST /api/telemed/consultations/instant-test/calls',
      ]),
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final video in [false, true]) {
    testWidgets(
      'instant acceptance precedes ${video ? 'video' : 'audio'} ringing',
      (tester) async {
        final requests = <String>[];
        Future<TelemedJson> request(
          String method,
          String path, [
          TelemedJson? body,
        ]) async {
          requests.add('$method $path');
          if (path.endsWith('/calls')) {
            expect(body?['mode'], video ? 'VIDEO' : 'AUDIO');
            return {'id': 'call-test'};
          }
          if (method == 'GET') return {'status': 'MISSED'};
          return {};
        }

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => acceptInstantAndCall(
                    context,
                    request: request,
                    download: _download,
                    english: true,
                    consultationId: 'instant-test',
                    video: video,
                  ),
                  child: const Text('Start'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Start'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(requests.take(2), [
          'POST /api/telemed/instant/consultations/instant-test/accept',
          'POST /api/telemed/consultations/instant-test/calls',
        ]);
      },
    );
  }

  testWidgets('failed acceptance never rings the customer', (tester) async {
    final requests = <String>[];
    Future<TelemedJson> request(
      String method,
      String path, [
      TelemedJson? body,
    ]) async {
      requests.add(path);
      throw StateError('Unavailable');
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                try {
                  await acceptInstantAndCall(
                    context,
                    request: request,
                    download: _download,
                    english: true,
                    consultationId: 'instant-test',
                    video: true,
                  );
                } catch (_) {}
              },
              child: const Text('Start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(requests, [
      '/api/telemed/instant/consultations/instant-test/accept',
    ]);
  });
}
