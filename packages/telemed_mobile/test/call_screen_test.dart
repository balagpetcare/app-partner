import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/call_screen.dart';
import 'package:telemed_mobile/telemed_mobile.dart'
    show TelemedChatPage, TelemedJson;

File materialFont() {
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
  late Uint8List illustration;
  setUpAll(() async {
    final bengali = FontLoader('NotoSansBengali')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            await File('../../app-user/assets/fonts/NotoSansBengali.ttf')
                .readAsBytes(),
          ),
        ),
      );
    await bengali.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(ByteData.sublistView(await materialFont().readAsBytes())),
      );
    await icons.load();
    illustration = await File(
      '../../app-user/assets/brand/illustrations/doctor_visit_cow_farm.png',
    ).readAsBytes();
  });

  Widget app({
    required GlobalKey boundary,
    required Brightness brightness,
    required double scale,
    required String mode,
    bool english = false,
    VoidCallback? onAction,
  }) {
    final connected = mode != 'ringing';
    final video = mode != 'audio';
    return MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff087f5b),
          brightness: brightness,
        ),
        fontFamily: 'NotoSansBengali',
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: RepaintBoundary(key: boundary, child: child!),
      ),
      home: PraniCallScreen(
        english: english,
        peer: english ? 'Dr. Sumaiya Rahman' : 'ডা. সুমাইয়া রহমান',
        video: video,
        connected: connected,
        mic: true,
        camera: video && connected,
        speaker: true,
        busy: false,
        status: connected ? null : (english ? 'Ringing' : 'কল যাচ্ছে'),
        startedAt: connected
            ? DateTime.now().subtract(const Duration(minutes: 2, seconds: 34))
            : null,
        remoteVideo: mode == 'video'
            ? Image.memory(
                illustration,
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
              )
            : null,
        localVideo: mode == 'video'
            ? Image.memory(
                illustration,
                fit: BoxFit.cover,
                alignment: Alignment.centerLeft,
              )
            : null,
        onBack: onAction ?? () {},
        onEnd: onAction ?? () {},
        onMic: onAction,
        onCamera: onAction,
        onSpeaker: onAction,
        onSwitchCamera: mode == 'video' ? onAction : null,
      ),
    );
  }

  for (final width in [320, 360, 393, 768]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.3]) {
        for (final english in [false, true]) {
          for (final mode in ['video', 'audio', 'ringing']) {
            testWidgets(
              '$mode $width ${brightness.name} ${scale}x ${english ? 'en' : 'bn'}',
              (tester) async {
                tester.view.devicePixelRatio = 1;
                tester.view.physicalSize = Size(width.toDouble(), 800);
                addTearDown(tester.view.resetPhysicalSize);
                addTearDown(tester.view.resetDevicePixelRatio);
                final boundary = GlobalKey();
                await tester.pumpWidget(
                  app(
                    boundary: boundary,
                    brightness: brightness,
                    scale: scale,
                    mode: mode,
                    english: english,
                    onAction: () {},
                  ),
                );
                await tester.runAsync(() async {
                  await Future<void>.delayed(const Duration(milliseconds: 100));
                });
                await tester.pump();
                expect(tester.takeException(), isNull);
                expect(
                  find.byTooltip(english ? 'End call' : 'কল শেষ করুন'),
                  findsOneWidget,
                );
                if (mode == 'video' &&
                    width == 393 &&
                    brightness == Brightness.light &&
                    scale == 1.0 &&
                    !english) {
                  await expectLater(
                    find.byKey(boundary),
                    matchesGoldenFile('goldens/call_video.png'),
                  );
                }
                final capture =
                    !english &&
                    ((mode == 'video' && scale == 1.3) ||
                        (width == 393 && scale == 1.0));
                if (capture) {
                  await tester.runAsync(() async {
                    final render =
                        boundary.currentContext!.findRenderObject()!
                            as RenderRepaintBoundary;
                    final image = await render.toImage(pixelRatio: 1);
                    final bytes = await image.toByteData(
                      format: ui.ImageByteFormat.png,
                    );
                    final dir = Directory('../../reports/call-design')
                      ..createSync(recursive: true);
                    await File(
                      '${dir.path}/$mode-$width-${brightness.name}-bn-$scale.png',
                    ).writeAsBytes(bytes!.buffer.asUint8List());
                    image.dispose();
                  });
                }
                await tester.pumpWidget(const SizedBox());
                await tester.pump();
              },
            );
          }
        }
      }
    }
  }

  testWidgets('video controls, preview and actions', (tester) async {
    var actions = 0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      app(
        boundary: GlobalKey(),
        brightness: Brightness.light,
        scale: 1,
        mode: 'video',
        english: true,
        onAction: () => actions++,
      ),
    );
    await tester.tap(find.byTooltip('Mute microphone'));
    expect(actions, 1);
    await tester.tap(find.byTooltip('Switch camera'));
    expect(actions, 2);
    await tester.tap(find.byTooltip('End call'));
    expect(actions, 3);
    final main = find.byKey(const ValueKey('call-main-video'));
    final preview = find.byKey(const ValueKey('call-preview'));
    Image mainImage() => tester.widget<Image>(
      find.descendant(of: main, matching: find.byType(Image)),
    );
    expect(mainImage().alignment, Alignment.centerRight);
    await tester.tapAt(tester.getCenter(preview));
    await tester.pump();
    expect(mainImage().alignment, Alignment.centerLeft);
    final before = tester.getTopLeft(preview);
    await tester.drag(preview, const Offset(-160, -120));
    await tester.pump();
    expect(tester.getTopLeft(preview).dx, lessThan(before.dx));
    await tester.pump(const Duration(seconds: 6));
    expect(find.byTooltip('End call'), findsNothing);
    await tester.tapAt(const Offset(180, 350));
    await tester.pump();
    expect(find.byTooltip('End call'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Return to chat'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chat shows and clears the ongoing call banner', (tester) async {
    final active = ValueNotifier(true);
    var returned = false;
    Future<TelemedJson> request(
      String method,
      String path, [
      TelemedJson? body,
    ]) async => {'messages': []};
    Future<Uint8List> download(String path) async => Uint8List(0);
    await tester.pumpWidget(
      MaterialApp(
        home: TelemedChatPage(
          request: request,
          download: download,
          english: true,
          conversationId: 'test',
          consultationId: 'test',
          peer: 'Dr. Rahman',
          callActive: active,
          onReturnToCall: () => returned = true,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Call in progress · Return to call'));
    expect(returned, isTrue);
    active.value = false;
    await tester.pump();
    expect(find.text('Call in progress · Return to call'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    active.dispose();
  });
}
