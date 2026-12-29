import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';
import 'package:pranidoctor_partner/main.dart';

import 'widget_test.dart' show FakeApi;

class VisualApi extends PartnerApi {
  @override
  bool get configured => true;
  @override
  Future<bool> restore() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  for (final width in [320, 360, 393, 600]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets('login visual $width ${brightness.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: PartnerOnboarding(api: VisualApi()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await precacheImage(
            const ResizeImage(
              AssetImage('assets/brand/logos/app_header_logo.png'),
              width: 640,
            ),
            boundary.currentContext!,
          );
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/qa');
          await dir.create(recursive: true);
          await File('${dir.path}/login_${width}_${brightness.name}_bn13.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      });
    }
  }

  testWidgets('review onboarding screens', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: PartnerOnboarding(api: FakeApi()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory('build/qa');
        await dir.create(recursive: true);
        await File('${dir.path}/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    final createLink = find.text('নতুন অ্যাকাউন্ট খুলুন');
    await tester.ensureVisible(createLink);
    await tester.pumpAndSettle();
    await tester.tap(createLink);
    await tester.pumpAndSettle();
    await capture('register_393');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Test User');
    await tester.enterText(fields.at(1), '01700000000');
    await tester.enterText(fields.at(2), 'test@example.com');
    await tester.enterText(fields.at(3), 'Password123');
    final createAccount = find.widgetWithText(FilledButton, 'অ্যাকাউন্ট খুলুন');
    await tester.ensureVisible(createAccount);
    await tester.tap(createAccount);
    await tester.pumpAndSettle();
    await tester.tap(find.text('পেশাগত আবেদন'));
    await tester.pumpAndSettle();
    await capture('roles_393');
    final healthWorker = find.text('প্রাণী স্বাস্থ্যকর্মী').first;
    await tester.ensureVisible(healthWorker);
    await tester.pumpAndSettle();
    await tester.tap(healthWorker);
    await tester.pumpAndSettle();
    final applyAsRole = find.text('প্রাণী স্বাস্থ্যকর্মী হিসেবে আবেদন');
    await tester.ensureVisible(applyAsRole);
    await tester.pumpAndSettle();
    await tester.tap(applyAsRole);
    await tester.pumpAndSettle();
    await capture('health_worker_form_393');
    await tester.enterText(
      find.byType(TextFormField).first,
      'Training certificate',
    );
    await tester.ensureVisible(find.text('আবেদন পাঠিয়ে ডকুমেন্ট দিন'));
    await tester.tap(find.text('আবেদন পাঠিয়ে ডকুমেন্ট দিন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ডকুমেন্ট দেখুন'));
    await tester.pumpAndSettle();
    await capture('documents_393');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await capture('status_393');
    await tester.tap(find.text('প্রোফাইল ও সেবা সেটআপ'));
    await tester.pumpAndSettle();
    await capture('workspace_393');
  });
}
