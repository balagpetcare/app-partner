import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_workspace.dart';
import 'package:pranidoctor_partner/main.dart';

class _Api extends PartnerApi {
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/doctor/pet-track')) {
      return {
        'track': {
          'petReviews': {
            'cat': {'status': 'ACTIVE'},
            'dog': {'status': 'PENDING_VERIFICATION'},
          },
        },
        'animals': [
          {
            'bookingSpecies': 'cat',
            'imageKey': 'cat',
            'labelBn': 'বিড়াল',
            'labelEn': 'Cat',
          },
          {
            'bookingSpecies': 'dog',
            'imageKey': 'dog',
            'labelBn': 'কুকুর',
            'labelEn': 'Dog',
          },
        ],
      };
    }
    if (path.endsWith('/services')) {
      return {
        'catalog': [
          {
            'id': 'c1',
            'titleBn': 'গরুর অপারেশন',
            'category': 'SURGERY',
            'mode': 'HOME_VISIT',
            'species': ['cattle_goat'],
            'speciesOptions': [
              {'code': 'cow', 'labelBn': 'গরু', 'labelEn': 'Cow'},
            ],
          },
        ],
        'gigSpecies': [
          {'code': 'cow', 'labelBn': 'গরু', 'labelEn': 'Cow'},
        ],
        'offerings': [],
        'allowedSpecies': ['cattle_goat'],
      };
    }
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('pet approvals $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: boundary, child: child!),
              ),
              home: PartnerWorkspace(
                api: _Api(),
                english: english,
                role: 'DOCTOR',
                section: 'approvals',
                openDocuments: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          final heading = find.text(
            english ? 'Pet species approvals' : 'পোষা প্রাণীর অনুমোদন',
          );
          await tester.scrollUntilVisible(
            heading,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text(english ? 'Approved' : 'অনুমোদিত'), findsOneWidget);
          expect(
            find.text(english ? 'Under review' : 'যাচাই চলছে'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await render.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-discovery-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/pet-approvals-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          final apply = find.text(english ? 'Apply' : 'আবেদন').first;
          await tester.ensureVisible(apply);
          await tester.tap(apply);
          await tester.pumpAndSettle();
          expect(
            find.text(english ? 'Species application' : 'প্রজাতির আবেদন'),
            findsOneWidget,
          );
        });
      }
    }
  }
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('surgery approval $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: boundary, child: child!),
              ),
              home: PartnerWorkspace(
                api: _Api(),
                english: english,
                role: 'DOCTOR',
                section: 'home_services',
                openDocuments: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          final service = find.text('গরুর অপারেশন');
          await tester.scrollUntilVisible(
            service,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(service);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await render.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-discovery-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/partner-surgery-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }
}
