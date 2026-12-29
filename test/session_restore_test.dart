import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';

class _UnavailableSessionApi extends PartnerApi {
  int restores = 0;

  @override
  bool get configured => true;

  @override
  Future<bool> restore() async => ++restores == 1;

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async => throw const ApiFailure('Network unavailable');
}

void main() {
  testWidgets('session verification can be retried after a network failure', (
    tester,
  ) async {
    final api = _UnavailableSessionApi();
    await tester.pumpWidget(MaterialApp(home: PartnerOnboarding(api: api)));
    await tester.pumpAndSettle();
    final retry = find.text('সেশন আবার যাচাই করুন');
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(api.restores, 2);
    expect(retry, findsNothing);
    expect(find.text('প্রাণী ডাক্তার পার্টনার'), findsOneWidget);
  });
}
