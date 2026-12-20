import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_approval_forms.dart';
import 'package:pranidoctor_partner/features/auth/partner_workspace.dart';
import 'package:pranidoctor_partner/features/auth/pet_batch_application.dart';
import 'package:pranidoctor_partner/features/home/partner_dashboard.dart';

class _Api extends PartnerApi {
  final paths = <String>[];
  bool failEmergency = false;

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    paths.add(path);
    if (path.endsWith('/doctor/emergency-review')) {
      if (failEmergency) throw const ApiFailure('Unavailable');
      return {
        'review': null,
        'practiceScopes': [],
        'options': [],
        'minimum': 6,
      };
    }
    if (path.endsWith('/doctor/pet-track')) {
      return {
        'track': {'petReviews': {}},
        'animals': [
          {'bookingSpecies': 'dog', 'imageKey': 'dog', 'labelEn': 'Dog'},
          {'bookingSpecies': 'cat', 'imageKey': 'cat', 'labelEn': 'Cat'},
        ],
      };
    }
    return {};
  }
}

void main() {
  testWidgets(
    'species page ends with batch entry and omits emergency and refresh',
    (tester) async {
      final api = _Api();
      await tester.pumpWidget(
        MaterialApp(
          home: PartnerWorkspace(
            api: api,
            english: true,
            role: 'DOCTOR',
            section: 'approvals',
            openDocuments: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Emergency approval'), findsNothing);
      expect(find.text('Refresh'), findsNothing);
      expect(
        api.paths.where((p) => p.endsWith('/doctor/emergency-review')),
        isEmpty,
      );
      final batch = find.text('Apply for multiple species');
      await tester.scrollUntilVisible(
        batch,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.getTopLeft(batch).dy,
        greaterThan(tester.getTopLeft(find.text('Dog')).dy),
      );
      await tester.tap(batch);
      await tester.pumpAndSettle();
      expect(find.byType(PetBatchApplicationScreen), findsOneWidget);
    },
  );

  testWidgets(
    'doctor services drawer opens the emergency approval destination',
    (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PartnerDashboard(
            api: _Api(),
            summary: {'primaryRole': 'DOCTOR', 'profiles': []},
            english: true,
            openSection: (section) async => opened.add(section),
            openDocuments: ([type]) {},
            openAccount: () {},
            signOut: () {},
            changeLanguage: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pumpAndSettle();
      final services = find.widgetWithText(ExpansionTile, 'Services');
      await tester.scrollUntilVisible(
        services,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(services);
      await tester.pumpAndSettle();
      final emergency = find.text('Emergency approval');
      await tester.ensureVisible(emergency);
      await tester.tap(emergency);
      await tester.pumpAndSettle();
      expect(opened, ['emergency_approval']);
    },
  );

  testWidgets('emergency destination retries its own request', (tester) async {
    final api = _Api()..failEmergency = true;
    await tester.pumpWidget(
      MaterialApp(
        home: PartnerWorkspace(
          api: api,
          english: true,
          role: 'DOCTOR',
          section: 'emergency_approval',
          openDocuments: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsOneWidget);
    api.failEmergency = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(DoctorEmergencyApplicationScreen), findsOneWidget);
    expect(api.paths, hasLength(2));
    expect(
      api.paths.every((p) => p.endsWith('/doctor/emergency-review')),
      isTrue,
    );
  });
}
