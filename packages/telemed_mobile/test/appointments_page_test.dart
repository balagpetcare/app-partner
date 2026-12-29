import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

/// Two booked appointments (live today, completed yesterday) and one refunded three days ago, plus the
/// empty instant list the page always asks for.
Future<TelemedJson> _request(
  String method,
  String path, [
  TelemedJson? body,
]) async {
  if (path == '/api/telemed/appointments/mine') {
    return {
      'appointments': [
        {
          'id': 'c-live',
          'status': 'IN_PROGRESS',
          'start': _at(0, 9, 30),
          'feeBdt': '500',
          'problem': 'জ্বর ও দুর্বলতা',
          'peerName': 'ডাঃ রহিম উদ্দিন',
          'peerDoctorProfileId': 'p1',
          'peerAvatarUrl': null,
          'intakeSpeciesCode': 'COW',
          'speciesName': 'গরু',
          'animalName': 'লালী',
          'unread': 3,
        },
        {
          'id': 'c-done',
          'status': 'COMPLETED',
          'start': _at(1, 18, 5),
          'feeBdt': '400',
          'problem': null,
          'peerName': 'ডাঃ সালমা আক্তার',
          'peerDoctorProfileId': 'p2',
          'intakeSpeciesCode': 'SHEEP',
          'speciesName': 'ভেড়া',
          'animalName': null,
          'unread': 0,
        },
        {
          'id': 'c-refund',
          'status': 'REFUNDED',
          'start': _at(3, 11, 0),
          'feeBdt': '300',
          'problem': 'খাওয়া কম',
          'peerName': 'ডাঃ করিম',
          'peerDoctorProfileId': 'p3',
          'intakeSpeciesCode': 'BUFFALO',
          'speciesName': 'মহিষ',
          'animalName': 'কালু',
          'unread': 0,
        },
      ],
    };
  }
  if (path.startsWith('/api/telemed/instant/mine')) return {'consultations': []};
  if (path == '/api/telemed/animal-catalog')
    return {
      'species': [
        {'code': 'COW', 'label': 'গরু'},
        {'code': 'SHEEP', 'label': 'ভেড়া'},
        {'code': 'BUFFALO', 'label': 'মহিষ'},
      ],
    };
  return {};
}

/// A Bangladesh-time timestamp `daysAgo` days back, expressed in UTC like the API does.
String _at(int daysAgo, int hour, int minute) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 6));
  final day = DateTime.utc(now.year, now.month, now.day)
      .subtract(Duration(days: daysAgo))
      .add(Duration(hours: hour, minutes: minute));
  return day.subtract(const Duration(hours: 6)).toIso8601String();
}

Widget _wrap(Widget child) => MaterialApp(home: child);

Future<WidgetTester> _open(WidgetTester tester, {bool doctor = false}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _wrap(
      TelemedAppointmentsPage(
        request: _request,
        download: (_) async => throw UnimplementedError(),
        english: false,
        isDoctor: doctor,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return tester;
}

void main() {
  Finder chip(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(ChoiceChip),
  );
  Finder chipCount(String label, String count) => find.descendant(
    of: chip(label),
    matching: find.text(count),
  );

  testWidgets('groups by day and counts every chip', (tester) async {
    await _open(tester);
    expect(find.text('আজ'), findsOneWidget);
    expect(find.text('গতকাল'), findsOneWidget);
    // Today, yesterday, then the date of the refunded one.
    expect(find.text('ডাঃ রহিম উদ্দিন'), findsOneWidget);
    expect(find.text('ডাঃ সালমা আক্তার'), findsOneWidget);
    expect(find.text('ডাঃ করিম'), findsOneWidget);
    // Counts are drawn in Bengali digits: সব ৩, চলমান ১, আসন্ন ০, সম্পন্ন ১, বাতিল/ফেরত ১.
    expect(chipCount('সব', '৩'), findsOneWidget);
    expect(chipCount('চলমান', '১'), findsOneWidget);
    expect(chipCount('আসন্ন', '০'), findsOneWidget);
    expect(chipCount('সম্পন্ন', '১'), findsOneWidget);
    expect(chipCount('বাতিল/ফেরত', '১'), findsOneWidget);
    // The live card carries the unread badge and the animal it is about.
    expect(find.text('লালী · গরু'), findsOneWidget);
    expect(find.text('কালু · মহিষ'), findsOneWidget);
    expect(find.text('৳ ৫০০'), findsOneWidget);
    // The time is shown in Bengali digits, on Bangladesh time (09:30 → 09:30 পূর্বাহ্ন).
    expect(find.textContaining('০৯:৩০'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the search narrows to a name, an animal or the problem', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'সালমা');
    await tester.pump();
    expect(find.text('ডাঃ সালমা আক্তার'), findsOneWidget);
    expect(find.text('ডাঃ রহিম উদ্দিন'), findsNothing);
    await tester.enterText(find.byType(TextField), 'জ্বর');
    await tester.pump();
    expect(find.text('ডাঃ রহিম উদ্দিন'), findsOneWidget);
    expect(find.text('ডাঃ সালমা আক্তার'), findsNothing);
    await tester.enterText(find.byType(TextField), 'মহিষ');
    await tester.pump();
    expect(find.text('ডাঃ করিম'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'কিছুই নেই');
    await tester.pump();
    expect(find.text('কিছু পাওয়া যায়নি।'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a chip filters to one bucket', (tester) async {
    await _open(tester);
    await tester.tap(chip('চলমান'));
    await tester.pump();
    expect(find.text('ডাঃ রহিম উদ্দিন'), findsOneWidget);
    expect(find.text('ডাঃ করিম'), findsNothing);
    // The last chip sits off-screen on a 393 dp phone; scroll it in before tapping.
    await tester.ensureVisible(chip('বাতিল/ফেরত'));
    await tester.pump();
    await tester.tap(chip('বাতিল/ফেরত'));
    await tester.pump();
    expect(find.text('ডাঃ করিম'), findsOneWidget);
    expect(find.text('ডাঃ রহিম উদ্দিন'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the doctor sees the day summary and the quick actions', (tester) async {
    await _open(tester, doctor: true);
    expect(find.text('আজ'), findsWidgets);
    expect(find.text('অপেক্ষমাণ'), findsOneWidget);
    expect(find.byTooltip('রোগীর তথ্য'), findsWidgets);
    expect(find.byTooltip('প্রেসক্রিপশন'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
