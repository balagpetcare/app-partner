import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_verification_page.dart';
import 'package:pranidoctor_partner/features/auth/document_preview.dart';
import 'package:pranidoctor_partner/features/auth/partner_document_sections.dart';

class _DocumentsApi extends PartnerApi {
  final document = <String, dynamic>{
    'type': 'NID_FRONT',
    'fileId': 'private-file',
    'mimeType': 'image/png',
    'reviewStatus': 'APPROVED',
    'originalName': 'ID image',
  };

  @override
  Future<Uint8List> documentPreview(String fileId) async {
    expect(fileId, 'private-file');
    return File('test/fixtures/sample-certificate.png').readAsBytesSync();
  }

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/documents')) {
      return {
        'roles': [
          {
            'role': 'DOCTOR',
            'providerStatus': 'PENDING_VERIFICATION',
            'checklist': [
              {'type': 'NID_FRONT', 'required': true, 'state': 'APPROVED'},
              {'type': 'NID_BACK', 'required': true, 'state': 'MISSING'},
            ],
            'documents': [document],
          },
        ],
      };
    }
    return {};
  }
}

void main() {
  testWidgets('verification previews submitted files and opens missing step', (
    tester,
  ) async {
    final api = _DocumentsApi();
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DoctorVerificationPage(
                  api: api,
                  english: true,
                  openDocuments: () {},
                  openSection: (_) {},
                  openDocument: (type) => selected = type,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Not submitted'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'View').first);
    await tester.pumpAndSettle();
    expect(find.byType(PartnerDocumentPreview), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Capture').first);
    await tester.pumpAndSettle();
    expect(selected, 'NID_BACK');
  });

  testWidgets('missing identity opens camera action', (tester) async {
    String? upload;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PartnerDocumentSections(
              api: _DocumentsApi(),
              english: true,
              busy: false,
              selected: 'NID_BACK',
              documents: const [],
              checklist: const [
                {'type': 'NID_BACK', 'required': true, 'state': 'MISSING'},
              ],
              select: (_) {},
              upload: (type) => upload = type,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Capture photo'));
    expect(upload, 'NID_BACK');
    expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
  });
}
