import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/prescription_care.dart';

/// R1/R2/R3: the medicine step now adds and edits through the full-height sheet, one medicine at a
/// time. Four medicines must keep every typed field through add, scroll, step change and a draft
/// reload — the value lives in the model, not in a text field that a rebuild could drop.
class _FakeCare {
  Map<String, dynamic>? draft;
  int puts = 0;

  Map<String, dynamic> get initialData => {
        'patient': {'ownerName': 'মালিক', 'animalName': 'বাবুল', 'species': 'হায়াসিন্থ ম্যাকাও',
          'breed': 'ম্যাকাও', 'sex': 'MALE', 'ageText': '৩ বছর'},
        'vitals': <String, dynamic>{},
        'history': {'complaint': 'খাওয়া কমে গেছে', 'vaccination': [], 'deworming': []},
        'diagnosis': {'tentative': ['অজানা জ্বর'], 'confirmed': <String>[]},
        'clinicalSigns': <String>[], 'tests': <String>[], 'medicines': <dynamic>[], 'advice': '',
      };

  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    if (method == 'GET' && path.endsWith('/prescription-draft')) {
      return {'draft': draft == null ? null : {'id': 'd1', 'data': draft, 'followUpDays': null, 'chatWindowHours': 24}};
    }
    if (method == 'PUT' && path.endsWith('/prescription-draft')) {
      puts++;
      draft = jsonDecode(jsonEncode(body?['data'])) as Map<String, dynamic>;
      return {'id': 'd1', 'updatedAt': '2026-12-23T00:00:00Z'};
    }
    if (path.endsWith('/patient-summary')) return {'answers': <String, dynamic>{}, 'animal': null, 'intake': <String, dynamic>{}};
    if (path.endsWith('/clinical-terms')) return <String, dynamic>{};
    if (path.endsWith('/animal-catalog')) return {'species': <dynamic>[], 'birdSpecies': <dynamic>[]};
    if (path.endsWith('/my-medicines')) return {'items': <dynamic>[]};
    if (path.contains('/medicine-search')) {
      return {'items': [
        {'id': 'c1', 'name': 'Moxacil', 'generic': 'Amoxicillin', 'form': 'Pediatric Drops',
          'manufacturer': 'Square', 'strengths': <String>[], 'lastUsed': null},
      ]};
    }
    return <String, dynamic>{};
  }
}

Widget _app(_FakeCare care) => MaterialApp(
      home: TelemedPrescriptionPage(request: care.request, english: false, consultationId: 'x'),
    );


Future<void> _toMedicineStep(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('পরের ধাপ'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('পরের ধাপ'));
  await tester.pumpAndSettle();
}

Future<void> _addViaSheet(WidgetTester tester, String doseText) async {
  await tester.tap(find.byKey(const ValueKey('med-open')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('med-search')), 'mox');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('med-result-Moxacil')));
  await tester.pumpAndSettle();
  // Route, dose, timing and days in the same sheet; scroll each field into view first.
  Future<void> tapVisible(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pump();
  }
  await tapVisible(find.byKey(const ValueKey('route-PO')));
  final dose = find.byKey(const ValueKey('med-dose'));
  await tester.ensureVisible(dose);
  await tester.pumpAndSettle();
  await tester.enterText(dose, doseText);
  await tester.pump();
  await tapVisible(find.byKey(const ValueKey('slot-morning')));
  await tester.tap(find.byKey(const ValueKey('med-add')));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(Future.value(ByteData.sublistView(
          await File('../../app-user/assets/fonts/NotoSansBengali.ttf').readAsBytes())));
    await font.load();
  });

  testWidgets('R1/R2/R3: four medicines added through the sheet keep every value', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final care = _FakeCare();
    care.draft = care.initialData;
    await tester.pumpWidget(_app(care));
    await _toMedicineStep(tester);

    for (var i = 0; i < 4; i++) {
      await _addViaSheet(tester, 'dose $i');
      expect(find.textContaining('dose $i'), findsWidgets, reason: 'medicine ${i + 1} shows its dose');
    }

    // Scroll and jump to review and back.
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('জমা'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ওষুধ').first);
    await tester.pumpAndSettle();

    for (var i = 0; i < 4; i++) {
      expect(find.textContaining('dose $i'), findsWidgets,
          reason: 'dose of card ${i + 1} survived the step change');
    }

    final stored = (care.draft!['medicines'] as List).cast<Map>();
    expect(stored.length, 4);
    for (var i = 0; i < 4; i++) {
      expect(stored[i]['dose'], 'dose $i');
      expect(stored[i]['route'], 'PO');
      expect(stored[i]['morning'], 1, reason: 'morning toggle stored additively');
      expect(stored[i]['frequency'], '1+0+0', reason: 'frequency still carries the schedule for old clients');
      expect(stored[i]['durationDays'], 3);
    }

    // Reopen the page against the same server draft.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(care));
    await _toMedicineStep(tester);
    for (var i = 0; i < 4; i++) {
      expect(find.textContaining('dose $i'), findsWidgets, reason: 'dose of card ${i + 1} survived the reload');
    }
  });
}

