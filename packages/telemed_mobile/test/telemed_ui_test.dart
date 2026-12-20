import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

Future<TelemedJson> _request(
  String method,
  String path, [
  TelemedJson? body,
]) async {
  if (method == 'POST') return {};
  if (path == '/api/telemed/instant/mine?role=doctor') {
    return {
      'consultations': [
        {
          'id': 'example',
          'status': 'AWAITING_DOCTOR',
          'intakeProblem': 'গরুর খাওয়া কমে গেছে।',
        },
      ],
    };
  }
  if (path == '/api/telemed/calls/incoming') {
    return {
      'calls': [
        {
          'id': 'example',
          'mode': 'VIDEO',
          'peer': {'name': 'ডা. সুমাইয়া রহমান'},
        },
      ],
    };
  }
  if (path == '/api/telemed/chat/inbox') {
    return {
      'conversations': [
        {
          'conversationId': 'example',
          'consultationId': 'example',
          'peerName': 'ডা. সুমাইয়া রহমান',
          'unread': 2,
          'lastMessage': {'text': 'এখন ভালো আছে, ধন্যবাদ।'},
        },
      ],
    };
  }
  if (path.startsWith('/api/telemed/calls/')) return {'status': 'RINGING'};
  if (path.contains('/messages')) {
    return {
      'messages': [
        {
          'id': 'm1',
          'seq': 1,
          'mine': false,
          'type': 'TEXT',
          'text': 'আপনার প্রাণীর অবস্থা কেমন আছে?',
        },
        {
          'id': 'm2',
          'seq': 2,
          'mine': true,
          'type': 'TEXT',
          'text': 'এখন ভালো আছে, ধন্যবাদ।',
        },
      ],
    };
  }
  return {};
}

Future<Uint8List> _download(String path) async => Uint8List(0);

File _materialFont() {
  var directory = File(Platform.resolvedExecutable).parent;
  while (true) {
    for (final suffix in [
      'material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${directory.path}/$suffix');
      if (file.existsSync()) return file;
    }
    if (directory.parent.path == directory.path) {
      throw StateError('Flutter material font not found');
    }
    directory = directory.parent;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            await File('../../app-user/assets/fonts/NotoSansBengali.ttf')
                .readAsBytes(),
          ),
        ),
      );
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(ByteData.sublistView(await _materialFont().readAsBytes())),
      );
    await icons.load();
  });

  for (final width in [320, 360, 393, 768]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.3]) {
        for (final surface in [
          'chat',
          'inbox',
          'ringing',
          'incoming',
          'instant',
          'instantRequest',
        ]) {
          testWidgets('Bengali $surface $width ${brightness.name} at ${scale}x', (
            tester,
          ) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width.toDouble(), 800);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final key = GlobalKey();
            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData(
                  useMaterial3: true,
                  brightness: brightness,
                  colorScheme: ColorScheme.fromSeed(
                    seedColor: const Color(0xFF087F5B),
                    brightness: brightness,
                  ),
                  fontFamily: 'NotoSansBengali',
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: RepaintBoundary(key: key, child: child!),
                ),
                home: surface == 'instantRequest'
                    ? TelemedAppointmentsPage(
                        request: _request,
                        download: _download,
                        english: false,
                        isDoctor: true,
                      )
                    : surface == 'instant'
                    ? const Scaffold(
                        body: Center(child: InstantCallDialog(english: false)),
                      )
                    : surface == 'incoming'
                    ? TelemedCallMonitor(
                        request: _request,
                        download: _download,
                        english: false,
                        child: const Scaffold(body: SizedBox.expand()),
                      )
                    : surface == 'inbox'
                    ? TelemedInbox(
                        request: _request,
                        download: _download,
                        english: false,
                        userId: 'example-id',
                      )
                    : surface == 'ringing'
                    ? TelemedCallPage(
                        request: _request,
                        download: _download,
                        english: false,
                        callId: 'example',
                        video: true,
                      )
                    : TelemedChatPage(
                        request: _request,
                        download: _download,
                        english: false,
                        conversationId: 'example',
                        consultationId: 'example',
                        peer: 'ডা. সুমাইয়া রহমান',
                      ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            if (surface == 'chat')
              expect(
                find.text('আপনার প্রাণীর অবস্থা কেমন আছে?'),
                findsOneWidget,
              );
            if (surface == 'inbox')
              expect(find.text('ডা. সুমাইয়া রহমান'), findsOneWidget);
            if (surface == 'ringing')
              expect(find.text('কল যাচ্ছে'), findsOneWidget);
            if (surface == 'incoming')
              expect(find.text('ইনকামিং ভিডিও কল'), findsOneWidget);
            if (surface == 'instant')
              expect(find.text('জরুরি পরামর্শের অনুরোধ'), findsOneWidget);
            if (surface == 'instantRequest')
              expect(find.text('ভিডিও কল'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final directory = Directory('../../reports/telemed-ui')
                ..createSync(recursive: true);
              await File(
                '${directory.path}/$surface-$width-${brightness.name}-bn-$scale.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
            await tester.pumpWidget(const SizedBox());
            await tester.pump();
          });
        }
      }
    }
  }
}
