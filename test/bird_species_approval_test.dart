import 'package:file_picker/file_picker.dart';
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
            'bird_blue_gold_macaw': {'status': 'ACTIVE'},
          },
        },
        'animals': [
          {
            'code': 'bird_blue_gold_macaw',
            'bookingSpecies': 'bird_blue_gold_macaw',
            'imageKey': 'bird_blue_gold_macaw',
            'labelBn': 'নীল-হলুদ ম্যাকাও',
            'labelEn': 'Blue-and-gold macaw',
            'scientificName': 'Ara ararauna',
            'aliases': ['Macaw'],
          },
          {
            'code': 'bird_scarlet_macaw',
            'bookingSpecies': 'bird_scarlet_macaw',
            'imageKey': 'bird_scarlet_macaw',
            'labelBn': 'স্কারলেট ম্যাকাও',
            'labelEn': 'Scarlet macaw',
            'scientificName': 'Ara macao',
            'aliases': ['Macaw'],
          },
          {
            'code': 'bird_budgerigar',
            'bookingSpecies': 'bird_budgerigar',
            'imageKey': 'bird_budgerigar',
            'labelBn': 'বাজরিগার',
            'labelEn': 'Budgerigar',
            'aliases': ['Budgie'],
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
        testWidgets('bird approvals $width ${brightness.name} $english', (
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
                api: _Api(),
                english: english,
                role: 'DOCTOR',
                section: 'approvals',
                openDocuments: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            await Future.wait([
              for (final name in ['bird_blue_gold_macaw', 'bird_scarlet_macaw'])
                precacheImage(
                  AssetImage('assets/images/animals/${name}_photo.webp'),
                  boundary.currentContext!,
                ),
            ]);
          });
          final field = find.byType(TextField).first;
          await tester.scrollUntilVisible(
            field,
            400,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.enterText(field, english ? 'Macaw' : 'ম্যাকাও');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(find.text(english ? 'Budgerigar' : 'বাজরিগার'), findsNothing);
          expect(
            find.text(english ? 'Blue-and-gold macaw' : 'নীল-হলুদ ম্যাকাও'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(boundary),
            matchesGoldenFile(
              '../../reports/pet-guided-visual/partner-birds-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
            ),
          );
        });
      }
    }
  }
}
