import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:material_ui/material_ui.dart';

class FakeApi extends PartnerApi {
  Json summary = {
    'user': {'name': 'Test'},
    'profiles': [],
  };
  final calls = <String>[];
  @override
  bool get configured => true;
  @override
  Future<bool> restore() async => false;
  @override
  Future<Json> auth(String path, Json body) async {
    calls.add(path);
    return summary;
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
    calls.add(path);
    if (path.endsWith('/apply')) {
      summary = {
        'user': {'name': 'Test'},
        'profiles': [
          {'role': body!['role'], 'providerStatus': 'PENDING_VERIFICATION'},
        ],
      };
      return summary;
    }
    if (path.endsWith('/documents')) {
      return {
        'roles': [
          {
            'role': 'HEALTH_WORKER',
            'checklist': [
              {
                'type': 'NID_FRONT',
                'labelBn': 'জাতীয় পরিচয়পত্র',
                'required': true,
                'state': 'MISSING',
              },
            ],
          },
        ],
      };
    }
    if (path.endsWith('/public-profile')) {
      return {'displayName': 'Test', 'bio': '', 'experienceYears': null};
    }
    if (path.endsWith('/area')) return {'selected': [], 'districts': []};
    if (path.endsWith('/health-worker/services')) return {'services': []};
    if (path.endsWith('/availability')) {
      return {
        'online': false,
        'readiness': [
          {
            'role': 'HEALTH_WORKER',
            'ready': false,
            'missing': ['PROFILE', 'VERIFICATION'],
          },
        ],
      };
    }
    return summary;
  }
}

void main() {
  testWidgets(
    'registration and health worker application reaches document checklist',
    (tester) async {
      final api = FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          theme: const PraniDoctorPartnerApp().theme(Brightness.light),
          home: PartnerOnboarding(api: api),
        ),
      );
      await tester.pumpAndSettle();
      final createLink = find.text('নতুন অ্যাকাউন্ট খুলুন');
      await tester.ensureVisible(createLink);
      await tester.pumpAndSettle();
      await tester.tap(createLink);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Test User');
      await tester.enterText(fields.at(1), '01700000000');
      await tester.enterText(fields.at(2), 'test@example.com');
      await tester.enterText(fields.at(3), 'Password123');
      final createAccount = find.widgetWithText(FilledButton, 'অ্যাকাউন্ট খুলুন');
      await tester.ensureVisible(createAccount);
      await tester.tap(createAccount);
      await tester.pumpAndSettle();
      expect(api.calls, contains('register'));
      await tester.tap(find.text('পেশাগত আবেদন'));
      await tester.pumpAndSettle();
      final healthWorker = find.text('প্রাণী স্বাস্থ্যকর্মী').first;
      await tester.ensureVisible(healthWorker);
      await tester.pumpAndSettle();
      await tester.tap(healthWorker);
      await tester.pumpAndSettle();
      final applyAsRole = find.text('প্রাণী স্বাস্থ্যকর্মী হিসেবে আবেদন');
      await tester.ensureVisible(applyAsRole);
      await tester.pumpAndSettle();
      await tester.tap(applyAsRole);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Training certificate',
      );
      await tester.ensureVisible(find.text('আবেদন পাঠিয়ে ডকুমেন্ট দিন'));
      await tester.tap(find.text('আবেদন পাঠিয়ে ডকুমেন্ট দিন'));
      await tester.pumpAndSettle();
      expect(api.calls, contains('/api/mobile/partner/apply'));
      await tester.tap(find.text('ডকুমেন্ট দেখুন'));
      await tester.pumpAndSettle();
      expect(find.text('জাতীয় পরিচয়পত্রের সামনের পাশ'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('যাচাই অপেক্ষমান'), findsOneWidget);
      await tester.tap(find.text('প্রোফাইল ও সেবা সেটআপ'));
      await tester.pumpAndSettle();
      expect(find.text('সেবা চালুর প্রস্তুতি'), findsOneWidget);
      expect(find.text('অনলাইন'), findsOneWidget);
    },
  );
}
