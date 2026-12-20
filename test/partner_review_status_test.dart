import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/theme/partner_review_colors.dart';
import 'package:pranidoctor_partner/features/auth/document_status_tile.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final width in [320.0, 360.0, 393.0, 800.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets('Review statuses at $width, $brightness', (tester) async {
        tester.view.physicalSize = Size(width, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final key = GlobalKey();
        final palette = PartnerReviewColors.forBrightness(brightness);
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
            brightness: brightness,
            fontFamily: 'NotoSansBengali',
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.green, brightness: brightness),
            extensions: [palette],
          ),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final entry in [
                        ('অনুমোদিত নথি', 'APPROVED'),
                        ('যাচাইাধীন নথি', 'PENDING_REVIEW'),
                        ('অসম্পূর্ণ নথি', 'MISSING'),
                      ])
                        DocumentStatusTile(
                          title: entry.$1,
                          state: entry.$2,
                          english: false,
                          icon: Icons.description_outlined,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('অনুমোদিত'), findsOneWidget);
        expect(find.text('যাচাই চলছে'), findsOneWidget);
        expect(find.text('জমা হয়নি'), findsOneWidget);
        expect(palette.forState('APPROVED'), palette.approved);
        expect(palette.forState('PENDING_REVIEW'), palette.pending);
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('CAPTURE_REVIEW_EVIDENCE')) {
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            final directory = Directory('../reports/partner-review-status');
            await directory.create(recursive: true);
            await File('${directory.path}/${width.toInt()}-${brightness.name}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
}
