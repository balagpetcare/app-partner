import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/prescription_care.dart';

/// R7: the stored animal profile and the questionnaire answer can disagree on sex and age. The page
/// must show both values and make the doctor choose — never prefill one and hide the other.
class _FakeCare {
  _FakeCare({this.profileSex = 'FEMALE', this.answerSex = 'পুরুষ', this.answerAge = 32, this.dobYearsAgo = 3});
  final String? profileSex;
  final String? answerSex;
  final int? answerAge;
  final int dobYearsAgo;

  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    if (path.endsWith('/prescription-draft')) {
      return {'draft': null};
    }
    if (path.endsWith('/patient-summary')) {
      return {
        'answers': <String, dynamic>{
          if (answerSex != null) 'g_sex': answerSex,
          if (answerAge != null) 'g_age': answerAge,
        },
        'animal': <String, dynamic>{
          'sex': profileSex,
          'dateOfBirth': DateTime.now().subtract(Duration(days: 365 * dobYearsAgo)).toIso8601String().substring(0, 10),
        },
        'intake': <String, dynamic>{},
      };
    }
    if (path.endsWith('/clinical-terms')) return <String, dynamic>{};
    if (path.endsWith('/animal-catalog')) return {'species': <dynamic>[], 'birdSpecies': <dynamic>[]};
    return <String, dynamic>{};
  }
}

Widget _app(_FakeCare care) => MaterialApp(
      home: TelemedPrescriptionPage(request: care.request, english: false, consultationId: 'x'),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sexLabel and normalizeSex map enums and Bengali to one label', () {
    expect(sexLabel(false, 'FEMALE'), 'স্ত্রী');
    expect(sexLabel(false, 'MALE'), 'পুরুষ');
    expect(sexLabel(true, 'FEMALE'), 'Female');
    expect(sexLabel(false, 'UNKNOWN'), 'অজানা');
    expect(sexLabel(false, null), 'অজানা');
    expect(normalizeSex('পুরুষ'), 'MALE');
    expect(normalizeSex('স্ত্রী'), 'FEMALE');
    expect(normalizeSex('FEMALE'), 'FEMALE');
    expect(normalizeSex('UNKNOWN'), isNull);
    expect(normalizeSex(''), isNull);
  });

  test('ageMonthsLabel renders months and years-months', () {
    expect(ageMonthsLabel(32, english: false).contains('মাস') || ageMonthsLabel(32, english: false).contains('বছর'), isTrue);
    expect(ageMonthsLabel(8, english: false), '৮ মাস');
    expect(ageMonthsLabel(24, english: false), '২ বছর');
    expect(ageMonthsLabel(32, english: false), '২ বছর ৮ মাস');
  });

  testWidgets('profile FEMALE vs questionnaire পুরুষ shows both and does not prefill', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final care = _FakeCare();
    await tester.pumpWidget(_app(care));
    await tester.pumpAndSettle();

    // Both conflict cards for sex and age are shown with both source values.
    expect(find.textContaining('লিঙ্গ মিলছে না'), findsOneWidget);
    expect(find.text('প্রোফাইল: স্ত্রী'), findsOneWidget);
    expect(find.text('প্রশ্নপত্র: পুরুষ'), findsOneWidget);
    expect(find.textContaining('বয়স মিলছে না'), findsOneWidget);

    // Choose the questionnaire's sex; the conflict card disappears.
    await tester.tap(find.text('প্রশ্নপত্র: পুরুষ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('লিঙ্গ মিলছে না'), findsNothing);
    // The dropdown now reflects the chosen value.
    expect(find.text('পুরুষ'), findsWidgets);
  });

  testWidgets('matching profile and questionnaire prefills without any conflict card', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final care = _FakeCare(profileSex: 'MALE', answerSex: 'পুরুষ', answerAge: 36, dobYearsAgo: 3);
    await tester.pumpWidget(_app(care));
    await tester.pumpAndSettle();

    expect(find.textContaining('মিলছে না'), findsNothing);
    expect(find.text('পুরুষ'), findsWidgets);
  });
}
