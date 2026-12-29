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

const _district = {
  'id': 'gopalganj',
  'name': 'Gopalganj',
  'nameBn': 'গোপালগঞ্জ',
  'type': 'DISTRICT',
  'parentNameBn': 'ঢাকা',
};
const _upazila = {
  'id': 'kashiani',
  'name': 'Kashiani',
  'nameBn': 'কাশিয়ানী',
  'type': 'UPAZILA',
  'parentNameBn': 'গোপালগঞ্জ',
};
const _cat = {'code': 'cat', 'labelBn': 'বিড়াল', 'labelEn': 'Cat'};
const _cow = {'code': 'cow', 'labelBn': 'গরু', 'labelEn': 'Cow'};

Map<String, Object?> _item(String id, String title, String mode, String category) => {
  'id': id,
  'titleBn': title,
  'mode': mode,
  'category': category,
  'species': ['cow'],
  'speciesOptions': [_cow],
  'minPriceBdt': 100,
  'maxPriceBdt': 3000,
};

class _Api extends PartnerApi {
  final writes = <(String, String, Json)>[];
  List<Object?> entries = [
    {
      'date': '2026-12-31',
      'startMinute': 540,
      'endMinute': 720,
      'area': _upazila,
      'freeSlots': 5,
    },
  ];
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (method != 'GET') writes.add((method, path, body ?? {}));
    if (path.contains('/area/children')) {
      return {
        'items': [_upazila],
      };
    }
    if (path.endsWith('/home-plan')) {
      return {
        'from': '2026-12-29',
        'to': '2027-01-28',
        'days': 31,
        'entries': entries,
        'approvedAreas': [_district],
      };
    }
    if (path.endsWith('/services')) {
      return {
        'gigSpecies': [_cow, _cat],
        'instantPermission': true,
        'clinic': {'name': null, 'address': null},
        'catalog': [
          _item('on', 'অনলাইন পরামর্শ', 'ONLINE_CONSULTATION', 'CONSULTATION'),
          _item('visit', 'সাধারণ হোম ভিজিট', 'HOME_VISIT', 'CONSULTATION'),
          _item('worm', 'কৃমিনাশক প্রয়োগ', 'HOME_VISIT', 'DEWORMING'),
          _item('op', 'গরুর অপারেশন', 'HOME_VISIT', 'SURGERY'),
          {
            ..._item('vac', 'টিকাদান', 'HOME_VISIT', 'VACCINATION'),
            'speciesOptions': [],
          },
          _item('clinic', 'চেম্বারে পরামর্শ', 'CLINIC_VISIT', 'CONSULTATION'),
        ],
        'offerings': [
          {
            'id': 'o1',
            'title': 'গরু — টিকাদান',
            'mode': 'HOME_VISIT',
            'catalogId': 'vac',
            'species': ['cow'],
            'priceBdt': 400,
            'approval': 'APPROVED',
            'isActive': true,
          },
          {
            'id': 'o2',
            'title': 'বিড়াল — অনলাইন পরামর্শ',
            'mode': 'ONLINE_CONSULTATION',
            'catalogId': 'on',
            'species': ['cat'],
            'priceBdt': 500,
            'instantPriceBdt': 800,
            'bookingModes': ['SCHEDULED', 'INSTANT'],
            'approval': 'APPROVED',
            'isActive': true,
          },
        ],
      };
    }
    return {};
  }
}

Widget _app(
  _Api api,
  String section, {
  bool english = false,
  Brightness brightness = Brightness.light,
  Key? boundary,
}) => MaterialApp(
  theme: const PraniDoctorPartnerApp().theme(brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
    child: RepaintBoundary(key: boundary, child: child!),
  ),
  home: PartnerWorkspace(
    api: api,
    english: english,
    role: 'DOCTOR',
    section: section,
    openDocuments: () {},
  ),
);

void _size(WidgetTester tester, double width, [double height = 1600]) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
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

  testWidgets('plans several days in one area and saves the whole plan', (
    tester,
  ) async {
    _size(tester, 393);
    final api = _Api();
    await tester.pumpWidget(_app(api, 'home_plan', english: true));
    await tester.pumpAndSettle();
    expect(find.text('Kashiani'), findsOneWidget);
    expect(find.text('Save schedule'), findsNothing);
    await tester.tap(find.text('1 week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set area and time for 7 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Whole district'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kashiani').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to schedule'));
    await tester.pumpAndSettle();
    // 31 December already has an overlapping time, so it is reported and left alone.
    expect(find.textContaining('already scheduled'), findsOneWidget);
    await tester.tap(find.text('Save schedule'));
    await tester.pumpAndSettle();
    final (method, path, body) = api.writes.single;
    expect((method, path), ('PUT', '/api/mobile/partner/home-plan'));
    final saved = body['entries'] as List;
    expect(saved, hasLength(7));
    expect(saved.first, {
      'date': '2026-12-29',
      'startMinute': 540,
      'endMinute': 1020,
      'areaId': 'kashiani',
    });
    expect(saved[2], containsPair('endMinute', 720));
  });

  testWidgets('catalog goes from service type to animal to category', (
    tester,
  ) async {
    _size(tester, 393);
    await tester.pumpWidget(_app(_Api(), 'home_services', english: true));
    await tester.pumpAndSettle();
    expect(find.text('Home visit schedule'), findsOneWidget);
    for (final name in ['Consultation', 'Vaccination', 'Deworming', 'Surgery']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('গরু — টিকাদান'), findsOneWidget);
    expect(find.text('চেম্বারে পরামর্শ'), findsNothing);
    await tester.tap(find.text('Cow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cat').last);
    await tester.pumpAndSettle();
    expect(find.text('গরু — টিকাদান'), findsNothing);
  });

  testWidgets('a clinic service asks for the chamber address first', (
    tester,
  ) async {
    _size(tester, 393);
    final api = _Api();
    await tester.pumpWidget(_app(api, 'clinic_services', english: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('চেম্বারে পরামর্শ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'সদর রোড, গোপালগঞ্জ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.writes.single.$2, '/api/mobile/partner/clinic');
    expect(api.writes.single.$3, {'name': null, 'address': 'সদর রোড, গোপালগঞ্জ'});
    expect(find.text('Service setup'), findsOneWidget);
  });

  testWidgets('online card shows both fees and no legacy split box', (
    tester,
  ) async {
    _size(tester, 393);
    await tester.pumpWidget(_app(_Api(), 'online_consultation', english: true));
    await tester.pumpAndSettle();
    expect(find.text('৳500'), findsOneWidget);
    expect(find.text('৳800'), findsOneWidget);
    expect(find.textContaining('split'), findsNothing);
  });

  for (final section in ['home_plan', 'home_services', 'clinic_services', 'online_consultation']) {
    for (final width in [320, 360, 393, 720]) {
      for (final brightness in Brightness.values) {
        testWidgets('$section $width ${brightness.name}', (tester) async {
          _size(tester, width.toDouble());
          final boundary = GlobalKey();
          await tester.pumpWidget(
            _app(_Api(), section, brightness: brightness, boundary: boundary),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory(
                '../reports/agent-work/service-catalog-modes/screenshots',
              )..createSync(recursive: true);
              File('${dir.path}/partner-$section-$width-${brightness.name}.png')
                  .writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }
}
