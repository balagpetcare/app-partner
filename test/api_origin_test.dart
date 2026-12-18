import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';

void main() {
  test('accepts development LAN origins and validates deployment origins', () {
    expect(
      PartnerApi(baseUrl: 'http://192.168.10.111:3000').configured,
      isTrue,
    );
    expect(PartnerApi(baseUrl: 'http://10.0.2.2:3000').configured, isTrue);
    expect(PartnerApi(baseUrl: 'http://example.com').configured, isFalse);
    expect(PartnerApi(baseUrl: 'https://example.com').configured, isTrue);
    expect(PartnerApi(baseUrl: 'https://example.com/api').configured, isFalse);
    expect(PartnerApi(baseUrl: 'https://user@example.com').configured, isFalse);
    expect(PartnerApi(baseUrl: '').configured, isFalse);
  });
}
