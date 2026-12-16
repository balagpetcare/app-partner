import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/main.dart';

void main() {
  testWidgets('shows partner app foundation without claiming live capabilities', (tester) async {
    await tester.pumpWidget(const PraniDoctorPartnerApp());
    expect(find.text('Prani Doctor Partner'), findsOneWidget);
    expect(find.textContaining('অনুমোদিত সেশন'), findsOneWidget);
  });
}
