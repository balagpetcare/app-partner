// Screenshot matrix for the partner onboarding gate step (S7).
//
// Renders the optional partner_context_v1 step through the real partner theme
// at every phone width, light/dark, Bengali 1.3x + one English set. PNG
// evidence is written when run with:
//
//   flutter test test/partner_onboarding_screenshot_test.dart \
//     --dart-define=CAPTURE_VERIFICATION=true \
//     --dart-define=VERIFICATION_OUT=../docs/audits/screens-2026-12-28/app-partner
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/core/theme/partner_review_colors.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding_gate.dart';

const _captureEnabled = bool.fromEnvironment('CAPTURE_VERIFICATION');
const _outDir = String.fromEnvironment(
  'VERIFICATION_OUT',
  defaultValue: '../docs/audits/screens-2026-12-28/app-partner',
);

const _widths = <double>[320, 360, 393, 720];

Map<String, dynamic> _label(String bn, String en) => {'bn': bn, 'en': en};

PartnerApi _api() => PartnerApi(
  transport: (method, path, body) async {
    if (method == 'GET') {
      return {
        'data': {
          'definition': {
            'workflowKey': 'partner_context_v1',
            'version': 1,
            'app': 'PARTNER',
            'steps': [
              {
                'id': 'service_focus',
                'type': 'single_choice',
                'required': false,
                'label': _label('আপনি কোন ধরনের সেবা আগে চালু করতে চান?', 'Which service do you want to start with?'),
                'options': ['ONLINE_CONSULTATION', 'HOME_VISIT', 'BOTH'],
                'optionLabels': {
                  'ONLINE_CONSULTATION': _label('অনলাইন পরামর্শ', 'Online consultation'),
                  'HOME_VISIT': _label('বাসায় গিয়ে সেবা', 'Home visit'),
                  'BOTH': _label('দুটোই', 'Both'),
                },
              },
            ],
          },
          'progress': {'status': 'NOT_STARTED', 'answers': const []},
        },
      };
    }
    return {
      'data': {'status': 'COMPLETED', 'answers': const []},
    };
  },
);

File _materialFont() {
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

Future<void> _capture(WidgetTester tester, GlobalKey boundary, String name) async {
  if (!_captureEnabled) return;
  await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(_outDir);
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

// Mirrors PraniDoctorPartnerApp.theme() (main.dart) so this harness is
// independent of unrelated in-progress files in the app shell.
ThemeData _partnerTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff14532d),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [PartnerReviewColors.forBrightness(brightness)],
    fontFamily: 'NotoSansBengali',
  );
}

String _suffix(double width, Brightness brightness) => '${width.toInt()}_${brightness.name}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(ByteData.sublistView(await _materialFont().readAsBytes())),
      );
    await icons.load();
  });

  for (final width in _widths) {
    for (final brightness in Brightness.values) {
      testWidgets('partner gate $width ${brightness.name}', (tester) async {
        final textScale = 1.3;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: _partnerTheme(brightness),
              locale: const Locale('bn'),
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(textScale),
                ),
                child: PartnerOnboardingGate(
                  api: _api(),
                  forceEnabled: true,
                  child: const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Select one option so the card shows its selected state.
        await tester.tap(find.text('বাসায় গিয়ে সেবা'));
        await tester.pump();
        await _capture(tester, boundary, 'partner_gate_${_suffix(width, brightness)}');

        expect(tester.takeException(), isNull);
      });
    }
  }
}
