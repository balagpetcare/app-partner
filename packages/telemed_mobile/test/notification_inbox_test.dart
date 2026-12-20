import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/notification_inbox.dart';

void main() {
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
    final iconPath = Platform.environment['NOTIFICATION_ICON_FONT'];
    if (iconPath != null) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(
            ByteData.sublistView(await File(iconPath).readAsBytes()),
          ),
        );
      await icons.load();
    }
  });
  final item = PraniNotification.fromJson({
    'id': 'test',
    'title': 'যাচাই অনুমোদিত',
    'body': 'আপনার জমা দেওয়া তথ্য অনুমোদিত হয়েছে।',
    'type': 'SYSTEM',
    'createdAt': '2026-12-18T08:30:00Z',
    'metadata': {'action': 'approve', 'subject': 'document'},
  });

  for (final width in [320, 360, 393, 800]) {
    for (final dark in [false, true]) {
      for (final english in [false, true]) {
        testWidgets('notification $width dark=$dark english=$english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = ui.Size(width.toDouble(), 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                useMaterial3: true,
                fontFamily: 'NotoSansBengali',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xff14532d),
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: child!,
              ),
              home: RepaintBoundary(
                key: boundary,
                child: Scaffold(
                  appBar: AppBar(
                    title: Text(english ? 'Notifications' : 'নোটিফিকেশন'),
                  ),
                  body: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      PraniNotificationTile(
                        item: item,
                        english: english,
                        onOpen: () {},
                      ),
                      PraniNotificationTile(
                        item: PraniNotification.fromJson({
                          'title': english
                              ? 'Urgent consultation'
                              : 'জরুরি পরামর্শের অনুরোধ',
                          'body': english
                              ? 'Open appointments to review the request.'
                              : 'অনুরোধটি দেখতে অ্যাপয়েন্টমেন্ট খুলুন।',
                          'type': 'SYSTEM',
                          'createdAt': '2026-12-18T07:20:00Z',
                          'metadata': {
                            'kind': 'telemed_appointment',
                            'alertType': 'instant',
                          },
                        }),
                        english: english,
                        onOpen: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final directory = Platform.environment['NOTIFICATION_SCREENSHOT_DIR'];
          if (directory != null) {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await render.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final folder = Directory(directory)..createSync(recursive: true);
              await File(
                '${folder.path}/inbox-$width-${dark ? 'dark' : 'light'}-${english ? 'en' : 'bn'}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.pumpWidget(
            MaterialApp(
              home: PraniNotificationDetail(item: item, english: english),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(item.displayBody(english)), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  test(
    'classifies urgent and review notifications and handles missing time',
    () {
      final urgent = PraniNotification.fromJson({
        'title': 'জরুরি পরামর্শ',
        'metadata': {'alertType': 'instant'},
      });
      expect(urgent.icon, Icons.emergency_outlined);
      expect(item.statusLabel(true), 'Approved');
      expect(urgent.time(true), 'Time unavailable');
    },
  );

  testWidgets('notification card opens the matching detail and returns', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => PraniNotificationTile(
              item: item,
              english: true,
              onOpen: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PraniNotificationDetail(item: item, english: true),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Verification approved'));
    await tester.pumpAndSettle();
    expect(find.text('Document'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PraniNotificationTile), findsOneWidget);
  });
}
