import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_approval_forms.dart';
import 'package:pranidoctor_partner/features/auth/pet_batch_application.dart';
import 'package:pranidoctor_partner/main.dart';

const animals = [
  {
    'bookingSpecies': 'bird_blue_gold_macaw',
    'imageKey': 'bird_blue_gold_macaw',
    'labelEn': 'Blue-and-gold macaw',
    'labelBn': 'নীল-হলুদ ম্যাকাও',
  },
  {
    'bookingSpecies': 'bird_cockatiel',
    'imageKey': 'bird_cockatiel',
    'labelEn': 'Cockatiel',
    'labelBn': 'কোকাটেল',
  },
  {
    'bookingSpecies': 'bird_budgerigar',
    'imageKey': 'bird_budgerigar',
    'labelEn': 'Budgerigar',
    'labelBn': 'বাজরিগার',
  },
  {
    'bookingSpecies': 'bird_ringneck',
    'imageKey': 'bird_ringneck',
    'labelEn': 'Ringneck',
    'labelBn': 'টিয়া',
  },
  {
    'bookingSpecies': 'bird_scarlet_macaw',
    'imageKey': 'bird_scarlet_macaw',
    'labelEn': 'Scarlet macaw',
    'labelBn': 'স্কারলেট ম্যাকাও',
  },
  {
    'bookingSpecies': 'bird_zebra_finch',
    'imageKey': 'bird_zebra_finch',
    'labelEn': 'Zebra finch',
    'labelBn': 'জেব্রা ফিঞ্চ',
  },
  {
    'bookingSpecies': 'bird_rock_pigeon',
    'imageKey': 'bird_rock_pigeon',
    'labelEn': 'Pigeon',
    'labelBn': 'কবুতর',
  },
  {
    'bookingSpecies': 'bird_canary',
    'imageKey': 'bird_canary',
    'labelEn': 'Canary',
    'labelBn': 'ক্যানারি',
  },
];
const reviews = {
  'cat': {
    'submittedAt': '2026-12-17T00:00:00Z',
    'practiceName': 'City Clinic',
    'practiceType': 'CLINIC',
    'practiceAddress': 'Dhaka central',
    'evidenceDocumentIds': ['e', 'p'],
  },
};

class _Api extends PartnerApi {
  final batches = <Json>[];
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
      batches.add(body!);
      final apps = (body['applications'] as List).cast<Map>();
      return {
        'results': [
          for (final app in apps)
            {
              'species': (app['petSpecies'] as List).single,
              'ok':
                  batches.length > 1 ||
                  (app['petSpecies'] as List).single != 'bird_cockatiel',
              if (batches.length == 1 &&
                  (app['petSpecies'] as List).single == 'bird_cockatiel')
                'message': 'Please revise evidence',
            },
        ],
      };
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
              'title': 'Experience certificate',
            },
            {
              'id': 'p',
              'fileId': 'file-p',
              'mimeType': 'image/png',
              'type': 'PET_PRACTICE_PROOF',
              'reviewStatus': 'APPROVED',
              'title': 'Practice proof',
            },
          ],
        },
      ],
    };
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fillExperience(WidgetTester tester) async {
  for (final entry in {
    'Years of experience': '3',
    'Treatment experience': 'Three years of relevant veterinary experience.',
  }.entries) {
    final field = find.widgetWithText(TextFormField, entry.key);
    await _tap(tester, field);
    await tester.enterText(field, entry.value);
  }
  await tester.pumpAndSettle();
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

  testWidgets(
    'selection supports search, multiple choice and guided partial retry',
    (tester) async {
      final api = _Api();
      await tester.pumpWidget(
        MaterialApp(
          home: PetBatchApplicationScreen(
            api: api,
            english: true,
            animals: animals,
            reviews: reviews,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'cockatiel');
      await tester.pumpAndSettle();
      expect(find.text('Blue-and-gold macaw'), findsNothing);
      await _tap(tester, find.text('Cockatiel'));
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Blue-and-gold macaw'));
      // Put the successful species first to exercise partial retry.
      await _tap(tester, find.text('Cockatiel'));
      await _tap(tester, find.text('Cockatiel'));
      await _tap(tester, find.textContaining('Next · Selected'));
      expect(find.text('Species 1 of 2'), findsOneWidget);
      await _tap(tester, find.text('Practice and address'));
      expect(find.text('City Clinic · Dhaka central'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Workplace address'),
        'New address in Dhaka',
      );
      await _tap(tester, find.text('Practice and address'));
      await _fillExperience(tester);
      for (final name in ['Experience certificate', 'Practice proof']) {
        await _tap(tester, find.widgetWithText(CheckboxListTile, name));
      }
      await _tap(tester, find.text('Next species'));
      expect(find.text('Species 2 of 2'), findsOneWidget);
      await _tap(tester, find.text('Practice and address'));
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Workplace address'),
            )
            .controller!
            .text,
        'New address in Dhaka',
      );
      await _tap(tester, find.text('Practice and address'));
      await _fillExperience(tester);
      for (final name in ['Experience certificate', 'Practice proof']) {
        await _tap(tester, find.widgetWithText(CheckboxListTile, name));
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Species 1 of 2'), findsOneWidget);
      await _tap(tester, find.text('Next species'));
      expect(find.text('Species 2 of 2'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'Experience certificate'),
            )
            .value,
        isTrue,
      );
      await _tap(tester, find.text('Submit applications'));
      expect(api.batches.single['applications'], hasLength(2));
      expect(find.text('Please revise evidence'), findsOneWidget);
      await _tap(tester, find.text('Submit applications'));
      final retry = (api.batches.last['applications'] as List).single as Map;
      expect(retry['petSpecies'], ['bird_cockatiel']);
      expect(retry['practiceAddress'], 'New address in Dhaka');
      expect(
        retry['confirmedReusableDocumentIds'],
        unorderedEquals(['e', 'p']),
      );
    },
  );

  testWidgets('empty practice expands and validates before proceeding', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PetBatchApplicationScreen(
          api: _Api(),
          english: true,
          animals: animals,
          reviews: const {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cockatiel'));
    await _tap(tester, find.textContaining('Next · Selected'));
    expect(find.text('Practice and address'), findsOneWidget);
    await _tap(tester, find.text('Submit applications'));
    expect(find.text('Select a workplace type.'), findsOneWidget);
    expect(find.text('Enter the required information.'), findsWidgets);
  });

  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        for (final page in ['selection', 'details', 'documents']) {
          testWidgets('$page $width ${brightness.name} $english', (
            tester,
          ) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width.toDouble(), 800);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final boundary = GlobalKey();
            final navigator = GlobalKey<NavigatorState>();
            await tester.pumpWidget(
              MaterialApp(
                navigatorKey: navigator,
                debugShowCheckedModeBanner: false,
                theme: const PraniDoctorPartnerApp().theme(brightness),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                  child: RepaintBoundary(key: boundary, child: child!),
                ),
                home: const Scaffold(),
              ),
            );
            await tester.pumpAndSettle();
            unawaited(
              navigator.currentState!.push<void>(
                MaterialPageRoute(
                  builder: (_) => page == 'selection'
                      ? PetBatchApplicationScreen(
                          api: _Api(),
                          english: english,
                          animals: animals,
                          reviews: reviews,
                        )
                      : PetSpeciesApplicationScreen(
                          api: _Api(),
                          english: english,
                          species: 'bird_cockatiel',
                          label: english ? 'Cockatiel' : 'কোকাটেল',
                          imageKey: 'bird_cockatiel',
                          practiceOverride: reviews['cat'],
                          recent: reviews['cat']!,
                          draftOnly: true,
                          batchPosition: 1,
                          batchTotal: 3,
                          onDraftSaved: (_) {},
                        ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.runAsync(() async {
              await Future.wait([
                for (final animal in animals)
                  precacheImage(
                    AssetImage(
                      'assets/images/animals/${animal['imageKey']}_photo.webp',
                    ),
                    boundary.currentContext!,
                  ),
              ]);
            });
            await tester.pumpAndSettle();
            if (page == 'selection') {
              await _tap(tester, find.text(english ? 'Cockatiel' : 'কোকাটেল'));
            } else if (page == 'documents') {
              await tester.scrollUntilVisible(
                find.text('Experience certificate').first,
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.ensureVisible(
                find.text('Experience certificate').first,
              );
              await tester.pumpAndSettle();
            }
            expect(tester.takeException(), isNull);
            await expectLater(
              find.byKey(boundary),
              matchesGoldenFile(
                '../../reports/pet-guided-visual/$page-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
              ),
            );
          });
        }
      }
    }
  }
}
