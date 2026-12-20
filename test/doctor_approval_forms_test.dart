import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_approval_forms.dart';
import 'package:pranidoctor_partner/main.dart';

class _Api extends PartnerApi {
  Json? submitted;
  @override
  Future<Uint8List> documentPreview(String fileId) async =>
      File('test/fixtures/sample-certificate.png').readAsBytesSync();
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (method == 'POST') {
      submitted = body;
      return {};
    }
    return {
      'roles': [
        {
          'role': 'DOCTOR',
          'documents': [
            {
              'id': 'e',
              'fileId': 'file-e',
              'mimeType': 'image/png',
              'type': 'PET_EXPERIENCE_CERTIFICATE',
              'reviewStatus': 'APPROVED',
              'title': 'Experience',
            },
            {
              'id': 'p',
              'fileId': 'file-p',
              'mimeType': 'application/pdf',
              'type': 'PET_PRACTICE_PROOF',
              'reviewStatus': 'PENDING_REVIEW',
              'title': 'Practice',
            },
            {
              'id': 'dog-e',
              'fileId': 'dog-file',
              'type': 'PET_EXPERIENCE_CERTIFICATE',
              'reviewStatus': 'APPROVED',
              'title': 'Dog certificate',
            },
          ],
        },
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('pranidoctor/document-preview'),
          (call) async => {
            'image': File('test/fixtures/sample-certificate.png')
                .readAsBytesSync(),
            'count': 1,
          },
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('pranidoctor/document-preview'),
          null,
        );
  });
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  testWidgets('species application submits selected evidence and experience', (
    tester,
  ) async {
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: PetSpeciesApplicationScreen(
          api: api,
          english: true,
          species: 'cat',
          label: 'Cat',
          previous: const {
            'evidenceDocumentIds': ['e', 'p'],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home or practice room').last);
    await tester.pumpAndSettle();
    for (final entry in {
      'Practice or organization name': 'Practice',
      'Workplace address': 'Gopalganj',
      'Years of experience': '3',
      'Describe your experience with this species':
          'Three years of feline consultations and clinical training.',
    }.entries) {
      final field = find.widgetWithText(TextFormField, entry.key);
      await tester.scrollUntilVisible(
        field,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(field, entry.value);
    }
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(find.text('Dog certificate'), findsNothing);
    final confirm = find.text(
      'The selected previous documents apply to this species',
    );
    await tester.scrollUntilVisible(
      confirm,
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(tester.element(confirm), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-reused-evidence')));
    await tester.pumpAndSettle();
    final submit = find.text('Submit for review');
    await tester.scrollUntilVisible(
      submit,
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.submitted?['petSpecies'], ['cat']);
    expect(api.submitted?['evidenceDocumentIds'], unorderedEquals(['e', 'p']));
    expect(api.submitted?['experienceSummary'], contains('feline'));
  });
  testWidgets('emergency application requires sufficient approved scopes', (
    tester,
  ) async {
    final api = _Api();
    final options = [
      {'key': 'cat', 'labelEn': 'Cat', 'labelBn': 'বিড়াল'},
      {'key': 'dog', 'labelEn': 'Dog', 'labelBn': 'কুকুর'},
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: DoctorEmergencyApplicationScreen(
          api: api,
          english: true,
          view: {
            'minimum': 2,
            'practiceScopes': ['cat', 'dog'],
            'options': options,
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cat'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Emergency consultation experience for both species.',
    );
    final submit = find.text('Submit for review');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.submitted, isNull);
    await tester.ensureVisible(find.text('Dog'));
    await tester.tap(find.text('Dog'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.submitted?['scopes'], unorderedEquals(['cat', 'dog']));
  });
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('species application $width ${brightness.name} $english', (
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
              home: PetSpeciesApplicationScreen(
                api: _Api(),
                english: english,
                species: 'cat',
                imageKey: 'cat',
                label: english ? 'Cat' : 'বিড়াল',
                previous: const {
                  'evidenceDocumentIds': ['e', 'p'],
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(
            () => precacheImage(
              const AssetImage('assets/images/animals/cat.png'),
              boundary.currentContext!,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(english ? 'Cat' : 'বিড়াল'), findsOneWidget);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await render.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-approval-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/partner-species-$width-${brightness.name}-$english.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -1200),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.scrollUntilVisible(
            find.text('Experience'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await tester.pumpAndSettle();
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-approval-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/partner-evidence-$width-${brightness.name}-$english.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }
}
