import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_workspace.dart';
import 'package:pranidoctor_partner/features/home/partner_dashboard.dart';
import 'package:pranidoctor_partner/main.dart';

class _VisualApi extends PartnerApi {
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
            ('bird_blue_gold_macaw', 'নীল-হলুদ ম্যাকাও', 'Blue-and-gold macaw'),
            ('bird_cockatiel', 'কোকাটেল', 'Cockatiel'),
            ('bird_budgerigar', 'বাজরিগার', 'Budgerigar'),
            ('bird_ringneck', 'টিয়া', 'Ringneck'),
          ])
            {
              'bookingSpecies': animal.$1,
              'imageKey': animal.$1,
              'labelBn': animal.$2,
              'labelEn': animal.$3,
            },
        ],
      };
    }
    if (path.endsWith('/doctor/emergency-review')) {
      final scopes = [
        ('dog', 'কুকুর', 'Dog'),
        ('cat', 'বিড়াল', 'Cat'),
        ('rabbit', 'খরগোশ', 'Rabbit'),
        ('bird', 'পোষা পাখি', 'Pet bird'),
        ('cattle', 'গরু', 'Cattle'),
        ('goat', 'ছাগল', 'Goat'),
      ];
      return {
        'review': null,
        'practiceScopes': [for (final s in scopes) s.$1],
        'options': [
          for (final s in scopes)
            {'key': s.$1, 'labelBn': s.$2, 'labelEn': s.$3},
        ],
        'minimum': 6,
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
        for (final page in [
          'approval-footer',
          'services-drawer',
          'emergency',
        ]) {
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
                home: page == 'services-drawer'
                    ? PartnerDashboard(
                        api: _VisualApi(),
                        summary: {'primaryRole': 'DOCTOR', 'profiles': []},
                        english: english,
                        openSection: (_) async {},
                        openDocuments: ([type]) {},
                        openAccount: () {},
                        signOut: () {},
                        changeLanguage: () {},
                      )
                    : const Scaffold(),
              ),
            );
            await tester.pumpAndSettle();
            if (page != 'services-drawer') {
              unawaited(
                navigator.currentState!.push<void>(
                  MaterialPageRoute(
                    builder: (_) => PartnerWorkspace(
                      api: _VisualApi(),
                      english: english,
                      role: 'DOCTOR',
                      section: page == 'emergency'
                          ? 'emergency_approval'
                          : 'approvals',
                      openDocuments: () {},
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
            }
            if (page == 'approval-footer') {
              await tester.runAsync(() async {
                await Future.wait([
                  for (final path in [
                    'category_dog',
                    'category_cat',
                    'bird_blue_gold_macaw',
                    'bird_cockatiel',
                    'bird_budgerigar',
                    'bird_ringneck',
                  ])
                    precacheImage(
                      AssetImage('assets/images/animals/${path}_photo.webp'),
                      boundary.currentContext!,
                    ),
                ]);
              });
              final button = find.text(
                english
                    ? 'Apply for multiple species'
                    : 'একাধিক প্রজাতির আবেদন',
              );
              await tester.scrollUntilVisible(
                button,
                400,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.ensureVisible(button);
            } else if (page == 'services-drawer') {
              tester
                  .state<ScaffoldState>(find.byType(Scaffold).first)
                  .openDrawer();
              await tester.pumpAndSettle();
              final services = find.widgetWithText(
                ExpansionTile,
                english ? 'Services' : 'সেবা',
              );
              await tester.scrollUntilVisible(
                services,
                250,
                scrollable: find.byType(Scrollable).last,
              );
              await tester.tap(services);
              await tester.pumpAndSettle();
              await tester.ensureVisible(
                find.text(
                  english ? 'Emergency approval' : 'জরুরি সেবার অনুমোদন',
                ),
              );
            }
            await tester.pumpAndSettle();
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
