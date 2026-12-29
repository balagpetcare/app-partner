import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding_gate.dart';

const _partnerWorkflowKey = 'partner_context_v1';

Map<String, dynamic> _label(String bn, String en) => {'bn': bn, 'en': en};

Map<String, dynamic> _definition() => {
  'workflowKey': _partnerWorkflowKey,
  'version': 1,
  'app': 'PARTNER',
  'steps': [
    {
      'id': 'service_focus',
      'type': 'single_choice',
      'required': false,
      'label': _label('আপনি কোন ধরনের সেবা আগে চালু করতে চান?', 'Which service do you want to start with?'),
      'options': ['ONLINE_CONSULTATION', 'HOME_VISIT', 'BOTH'],
      'optionLabels': {
        'ONLINE_CONSULTATION': _label('অনলাইন পরামর্শ', 'Online consultation'),
        'HOME_VISIT': _label('বাসায় গিয়ে সেবা', 'Home visit'),
        'BOTH': _label('দুটোই', 'Both'),
      },
    },
  ],
};

({List<String> calls, Map<String, dynamic> state}) _harness() {
  final state = <String, dynamic>{
    'status': 'NOT_STARTED',
    'answers': <Map<String, dynamic>>[],
  };
  return (calls: <String>[], state: state);
}

PartnerApi _api(List<String> calls, Map<String, dynamic> state,
    {Object? failGetWith, Object? failPutWith}) {
  return PartnerApi(
    transport: (method, path, body) async {
      calls.add('$method $path');
      if (method == 'GET') {
        if (failGetWith != null) throw failGetWith;
        return {
          'data': {
            'definition': _definition(),
            'progress': {
              'status': state['status'],
              'answers': state['answers'],
            },
          },
        };
      }
      if (method == 'PUT') {
        if (failPutWith != null) throw failPutWith;
        final match = RegExp(r'^/api/mobile/partner/onboarding/' + _partnerWorkflowKey + r'/answers/([A-Za-z0-9_]+)$').firstMatch(path);
        final stepId = match?.group(1);
        if (stepId == null) throw const ApiFailure('bad path');
        state['answers'] = [
          {'stepId': stepId, 'value': body?['value']},
        ];
        return {
          'data': {
            'status': 'IN_PROGRESS',
            'answers': state['answers'],
          },
        };
      }
      // POST complete
      state['status'] = 'COMPLETED';
      return {
        'data': {
          'status': 'COMPLETED',
          'answers': state['answers'],
        },
      };
    },
  );
}

const _child = Text('Existing partner flow');

Future<void> _pump(WidgetTester tester, PartnerApi api,
    {bool forceEnabled = true}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PartnerOnboardingGate(
        api: api,
        forceEnabled: forceEnabled,
        child: _child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('flag off falls straight through to the existing flow', (
    tester,
  ) async {
    final harness = _harness();
    await _pump(tester, _api(harness.calls, harness.state), forceEnabled: false);
    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, isEmpty);
  });

  testWidgets('shows the optional step once and completes it', (tester) async {
    final harness = _harness();
    final api = _api(harness.calls, harness.state);
    await _pump(tester, api);

    expect(find.text('আপনি কোন ধরনের সেবা আগে চালু করতে চান?'), findsOneWidget);
    expect(find.text('অনলাইন পরামর্শ'), findsOneWidget);
    expect(find.text('Existing partner flow'), findsNothing);

    await tester.tap(find.text('বাসায় গিয়ে সেবা'));
    await tester.pump();
    await tester.tap(find.text('সংরক্ষণ করে চালিয়ে যান'));
    await tester.pumpAndSettle();

    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, [
      'GET /api/mobile/partner/onboarding/$_partnerWorkflowKey',
      'PUT /api/mobile/partner/onboarding/$_partnerWorkflowKey/answers/service_focus',
      'POST /api/mobile/partner/onboarding/$_partnerWorkflowKey/complete',
    ]);
    final saved = (harness.state['answers'] as List).cast<Map>().first;
    expect(saved['stepId'], 'service_focus');
    expect(saved['value'], 'HOME_VISIT');
  });

  testWidgets('Skip falls through without calling the API', (tester) async {
    final harness = _harness();
    await _pump(tester, _api(harness.calls, harness.state));

    await tester.tap(find.text('এড়িয়ে যান'));
    await tester.pumpAndSettle();

    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, [
      'GET /api/mobile/partner/onboarding/$_partnerWorkflowKey',
    ]);
  });

  testWidgets('a completed workflow skips the step', (tester) async {
    final harness = _harness();
    harness.state['status'] = 'COMPLETED';
    await _pump(tester, _api(harness.calls, harness.state));

    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, [
      'GET /api/mobile/partner/onboarding/$_partnerWorkflowKey',
    ]);
  });

  testWidgets('network failure fails open to the existing flow', (tester) async {
    final harness = _harness();
    final api = _api(
      harness.calls,
      harness.state,
      failGetWith: const ApiFailure('Network unavailable'),
    );
    await _pump(tester, api);

    expect(find.text('Existing partner flow'), findsOneWidget);
  });

  testWidgets('save failure still falls through to the existing flow', (
    tester,
  ) async {
    final harness = _harness();
    final api = _api(
      harness.calls,
      harness.state,
      failPutWith: const ApiFailure('Network unavailable', status: 0),
    );
    await _pump(tester, api);

    await tester.tap(find.text('অনলাইন পরামর্শ'));
    await tester.pump();
    await tester.tap(find.text('সংরক্ষণ করে চালিয়ে যান'));
    await tester.pumpAndSettle();

    expect(find.text('Existing partner flow'), findsOneWidget);
  });

  testWidgets('a sign-in that happens later opens the step over the flow', (
    tester,
  ) async {
    final harness = _harness();
    final api = _api(harness.calls, harness.state);
    api.testSession = false;
    await _pump(tester, api);

    // Nobody is signed in: the existing flow (its login) shows, no API call.
    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, isEmpty);

    api.testSession = true; // the person signs in inside the existing flow
    await tester.pumpAndSettle();

    expect(find.text('আপনি কোন ধরনের সেবা আগে চালু করতে চান?'), findsOneWidget);
    expect(harness.calls, [
      'GET /api/mobile/partner/onboarding/$_partnerWorkflowKey',
    ]);

    await tester.tap(find.text('এড়িয়ে যান'));
    await tester.pumpAndSettle();

    expect(find.text('আপনি কোন ধরনের সেবা আগে চালু করতে চান?'), findsNothing);
    expect(find.text('Existing partner flow'), findsOneWidget);
  });

  testWidgets('a later sign-in with a completed workflow shows nothing', (
    tester,
  ) async {
    final harness = _harness();
    harness.state['status'] = 'COMPLETED';
    final api = _api(harness.calls, harness.state);
    api.testSession = false;
    await _pump(tester, api);

    api.testSession = true;
    await tester.pumpAndSettle();

    expect(find.text('আপনি কোন ধরনের সেবা আগে চালু করতে চান?'), findsNothing);
    expect(find.text('Existing partner flow'), findsOneWidget);
    expect(harness.calls, [
      'GET /api/mobile/partner/onboarding/$_partnerWorkflowKey',
    ]);
  });
}
