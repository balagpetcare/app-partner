import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/animal_artwork.dart';
import 'package:pranidoctor_partner/features/auth/partner_workspace.dart';
import 'package:pranidoctor_partner/main.dart';

class _CategoryApi extends PartnerApi {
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
        'track': {'petReviews': <String, dynamic>{}},
        'animals': [
          for (final animal in [
            ('dog', 'কুকুর', 'Dog'),
            ('cat', 'বিড়াল', 'Cat'),
            ('rabbit', 'খরগোশ', 'Rabbit'),
            ('bird', 'পোষা পাখি', 'Pet bird'),
            ('reptile', 'সরীসৃপ', 'Reptile'),
            ('other_pet', 'অন্যান্য পোষা প্রাণী', 'Other pets'),
          ])
            {
              'code': animal.$1,
              'bookingSpecies': animal.$1,
              'imageKey': animal.$1,
              'labelBn': animal.$2,
              'labelEn': animal.$3,
            },
        ],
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
        testWidgets('category approvals $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 800);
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
                api: _CategoryApi(),
                english: english,
                role: 'DOCTOR',
                section: 'approvals',
                openDocuments: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            for (final key in [
              'dog',
              'cat',
              'rabbit',
              'bird',
              'reptile',
              'other_pet',
            ]) {
              await precacheImage(
                AssetImage(animalArtworkPath(key)),
                boundary.currentContext!,
              );
            }
          });
          final title = find.text(
            english ? 'Pet species approvals' : 'পোষা প্রাণীর অনুমোদন',
          );
          await tester.scrollUntilVisible(
            title,
            400,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(tester.element(title), alignment: 0);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(boundary),
            matchesGoldenFile(
              '../../reports/pet-guided-visual/partner-categories-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
            ),
          );
        });
      }
    }
  }
}
