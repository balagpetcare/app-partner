import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/home/doctor_schedule.dart';
import 'package:pranidoctor_partner/main.dart';

class ScheduleApi extends PartnerApi {
  final writes = <String, Json>{};
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (method == 'PUT') {
      writes[path] = body ?? {};
      return {};
    }
    if (path.endsWith('/services')) {
      return {
        'fees': {
          'acceptsOnlineConsultation': true,
          'acceptsEmergency': true,
          'onlineFeeBdt': 500,
          'emergencyFeeBdt': 800,
        },
      };
    }
    return {
      'emergencyEnabled': true,
      'canDoEmergency': true,
      'slots': [
        {'weekday': 1, 'startMinute': 540, 'endMinute': 1020},
        {'weekday': 2, 'startMinute': 600, 'endMinute': 780},
      ],
    };
  }
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(ByteData.sublistView(await materialFont().readAsBytes())),
      );
    await icons.load();
  });
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('schedule $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = ScheduleApi(), key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: key, child: child!),
              ),
              home: DoctorSchedulePage(api: api, english: english),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (Platform.environment['PD_CAPTURE_VISUALS'] == '1') {
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-profile-ui')
                ..createSync(recursive: true);
              File(
                '${dir.path}/schedule-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (Platform.environment['PD_VERIFY_VISUALS'] == '1') {
            await expectLater(
              find.byKey(key),
              matchesGoldenFile(
                '../../reports/doctor-profile-ui/schedule-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
              ),
            );
          }
          final copies = find.text(
            english ? 'Copy to all days' : 'সব দিনে কপি করুন',
          );
          for (var i = 0; i < 12 && copies.evaluate().isEmpty; i++) {
            await tester.drag(find.byType(ListView), const Offset(0, -350));
            await tester.pumpAndSettle();
          }
          final copy = copies.first;
          await tester.ensureVisible(copy);
          await tester.pumpAndSettle();
          await tester.tap(copy);
          await tester.pumpAndSettle();
          final save = find.text(
            english ? 'Save weekly hours' : 'সময়সূচি সংরক্ষণ',
          );
          await tester.scrollUntilVisible(
            save,
            450,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(save);
          await tester.pumpAndSettle();
          final slots =
              api.writes['/api/mobile/partner/availability/schedule']!['slots']
                  as List;
          expect(slots.length, 7);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
