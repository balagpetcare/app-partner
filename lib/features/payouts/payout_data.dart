/// What the earnings and payout screens read from the server.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../otp/otp_dialog.dart';
import '../packages/package_data.dart';

const _base = '/api/mobile/partner';

class PayoutApi {
  const PayoutApi(this._api);
  final PartnerApi _api;

  Future<Json> summary() => _api.request('GET', '$_base/payouts');
  Future<void> setAuto(bool enabled, String grant) => _api.request('PUT', '$_base/payouts/auto', body: {'enabled': enabled, 'otpToken': grant});
  Future<List<Json>> accounts() async => jsonList((await _api.request('GET', '$_base/payout-accounts'))['accounts']);
  Future<void> addAccount(Json body, String grant) => _api.request('POST', '$_base/payout-accounts', body: {...body, 'otpToken': grant});
  Future<void> makeDefault(String id, String grant) => _api.request('POST', '$_base/payout-accounts/${Uri.encodeComponent(id)}/default', body: {'otpToken': grant});
  Future<void> remove(String id, String grant) => _api.request('DELETE', '$_base/payout-accounts/${Uri.encodeComponent(id)}', body: {'otpToken': grant});

  /// Asks for the code sent to the partner's phone and answers the one-use grant, or null if they cancel.
  Future<String?> grant(BuildContext context, String purpose, {required bool english}) => askOtp<String>(
    context,
    title: english ? 'Verify with a code' : 'কোড দিয়ে যাচাই',
    english: english,
    send: () => _api.request('POST', '$_base/otp/request', body: {'purpose': purpose}),
    verify: (code) async => '${(await _api.request('POST', '$_base/otp/verify', body: {'purpose': purpose, 'code': code}))['grant']}',
  );
}

/// A server message for a failed call, in the partner's language where the server gave one.
String payoutError(Object e, {required bool english}) {
  if (e is ApiFailure) {
    if (e.status == 0) return english ? 'Check your internet and try again.' : 'ইন্টারনেট দেখে আবার চেষ্টা করুন।';
    if (e.status >= 400 && e.status < 500 && e.message != 'Request failed') return e.message;
  }
  return english ? 'Something went wrong. Please try again.' : 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।';
}
