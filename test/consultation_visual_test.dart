import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

File materialFont() {
  var dir = File(Platform.resolvedExecutable).parent;
  while (true) {
    for (final suffix in [
      'material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}/$suffix');
      if (file.existsSync()) return file;
    }
    if (dir.parent.path == dir.path) throw StateError('Material font missing');
    dir = dir.parent;
  }
}

Future<TelemedJson> fixture(
  String method,
  String path, [
  TelemedJson? body,
]) async {
  if (path == '/api/telemed/chat/sessions') {
    return {
      'sessions': [
        {
          'consultationId': 'c1',
          'peerName': 'রহিম উদ্দিন',
          'consultationStatus': 'IN_PROGRESS',
          'unread': 2,
          'lastMessage': {
            'type': 'TEXT',
            'text': 'বিড়ালটি এখন কেমন আছে?',
            'createdAt': '2026-12-18T09:30:00Z',
          },
        },
        {
          'consultationId': 'c2',
          'peerName': 'সুমাইয়া আক্তার',
          'consultationStatus': 'COMPLETED',
          'unread': 0,
          'sessionDate': '2026-12-17T09:30:00Z',
        },
      ],
      'nextCursor': null,
    };
  }
  if (path.endsWith('/chat/inbox')) return {'conversations': []};
  if (path.endsWith('/direct/threads')) return {'threads': []};
  if (path.endsWith('/conversation')) {
    return {
      'id': 'conv_c1',
      'status': 'IN_PROGRESS',
      'canMessage': true,
      'isDoctor': true,
      'peer': {'userId': 'patient', 'name': 'রহিম উদ্দিন'},
      'readUpTo': {},
    };
  }
  if (path.contains('/messages?')) {
    return {
      'messages': [
        {
          'id': 'm1',
          'seq': 1,
          'mine': false,
          'type': 'TEXT',
          'text': 'আমার বিড়ালটি খাচ্ছে না।',
          'createdAt': '2026-12-18T09:30:00Z',
        },
        {
          'id': 'm2',
          'seq': 2,
          'mine': true,
          'type': 'TEXT',
          'text': 'কতক্ষণ ধরে এমন হচ্ছে?',
          'createdAt': '2026-12-18T09:31:00Z',
        },
      ],
    };
  }
  if (path.endsWith('/reactions')) return {'reactions': []};
  throw StateError('Unexpected request $method $path');
}

Future<Uint8List> noDownload(String path) async => throw StateError('No file');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(
          Future.value(
            ByteData.sublistView(await materialFont().readAsBytes()),
          ),
        ))
        .load();
  });
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        for (final surface in ['inbox', 'chat', 'request']) {
          testWidgets(
            'partner consultation $surface $width ${brightness.name} $english',
            (tester) async {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = Size(width.toDouble(), 800);
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);
              final key = GlobalKey();
              await tester.pumpWidget(
                MaterialApp(
                  theme: const PraniDoctorPartnerApp().theme(brightness),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(english ? 1 : 1.3),
                    ),
                    child: RepaintBoundary(key: key, child: child!),
                  ),
                  home: Builder(
                    builder: (context) => Scaffold(
                      body: Center(
                        child: TextButton(
                          onPressed: () {
                            if (surface == 'request') {
                              showDialog<String>(
                                context: context,
                                builder: (_) => InstantCallDialog(
                                  english: english,
                                  request: {
                                    'peerName': 'রহিম উদ্দিন',
                                    'intakeAnimalType': 'বিড়াল',
                                    'respondBy': DateTime.now()
                                        .add(const Duration(minutes: 10))
                                        .toIso8601String(),
                                  },
                                ),
                              );
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => surface == 'inbox'
                                      ? TelemedInbox(
                                          request: fixture,
                                          download: noDownload,
                                          english: english,
                                          isDoctor: true,
                                        )
                                      : TelemedChatPage(
                                          request: fixture,
                                          download: noDownload,
                                          english: english,
                                          conversationId: 'conv_c1',
                                          consultationId: 'c1',
                                          peer: 'রহিম উদ্দিন',
                                        ),
                                ),
                              );
                            }
                          },
                          child: const Text('Open'),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 500));
              await tester.tap(find.text('Open'));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 500));
              expect(tester.takeException(), isNull);
              if (surface == 'request') {
                expect(find.byType(InstantCallDialog), findsOneWidget);
              }
              if (surface == 'inbox') {
                expect(find.text('রহিম উদ্দিন'), findsOneWidget);
              }
              if (surface == 'chat') {
                expect(find.text('আমার বিড়ালটি খাচ্ছে না।'), findsOneWidget);
              }
              if (Platform.environment['PD_CAPTURE_VISUALS'] == '1') {
                await tester.runAsync(() async {
                  final boundary =
                      key.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary;
                  final image = await boundary.toImage(pixelRatio: 1);
                  final bytes = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  final dir = Directory('../reports/consultation-ui')
                    ..createSync(recursive: true);
                  File(
                    '${dir.path}/partner-$surface-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
                  ).writeAsBytesSync(bytes!.buffer.asUint8List());
                  image.dispose();
                });
              }
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }
  }
}
