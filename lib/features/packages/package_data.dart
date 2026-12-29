/// What the package and visitor screens read from the server, and the words they use for it.
library;

import '../../core/network/partner_api.dart';
import '../technician/data/technician_format.dart';
import '../technician/widgets/technician_indicators.dart';

Json jsonMap(Object? raw) => raw is Map ? Json.from(raw) : {};

List<Json> jsonList(Object? raw) => raw is List ? raw.whereType<Map>().map(Json.from).toList() : [];

int jsonInt(Object? raw) => raw is num ? raw.toInt() : 0;

/// The server stores a limit as the moment its last day ends. This is an instant inside that last day.
DateTime? lastDayBefore(DateTime? end) => end?.subtract(const Duration(seconds: 1));

const _base = '/api/mobile/partner';

class PackageApi {
  const PackageApi(this._api);

  final PartnerApi _api;

  Future<Json> overview() => _api.request('GET', '$_base/package');

  Future<Json> traffic({String? month, String? kind}) {
    final query = {'month': ?month, 'kind': ?kind};
    final suffix = query.isEmpty ? '' : '?${Uri(queryParameters: query).query}';
    return _api.request('GET', '$_base/traffic$suffix');
  }

  /// Answers the id of the bill to pay.
  Future<String> choose(String packageCode) async {
    final data = await _api.request('POST', '$_base/package', body: {'packageCode': packageCode});
    return '${data['invoiceId']}';
  }

  Future<Json> pay(String invoiceId) => _api.request('POST', _invoice(invoiceId, 'pay'));

  /// Asks the server to check with the gateway. Answers the bill's status.
  Future<String> verify(String invoiceId) async =>
      '${(await _api.request('POST', _invoice(invoiceId, 'verify')))['status']}';

  Future<void> submitManual(String invoiceId, {required String method, required String trxRef, String? payer}) =>
      _api.request('POST', _invoice(invoiceId, 'manual'), body: {
        'method': method,
        'trxRef': trxRef,
        'payerNumber': ?payer,
      });

  String _invoice(String id, String action) => '$_base/package/invoices/${Uri.encodeComponent(id)}/$action';
}

String methodLabel(String? code, {required bool english}) => switch (code) {
  'BKASH' => english ? 'bKash' : 'বিকাশ',
  'NAGAD' => english ? 'Nagad' : 'নগদ',
  'ROCKET' => english ? 'Rocket' : 'রকেট',
  'BANK' => english ? 'Bank' : 'ব্যাংক',
  'CASH' => english ? 'Cash' : 'হাতে দেওয়া টাকা',
  'EPS' => english ? 'Online' : 'অনলাইন',
  _ => '',
};

(String, String, ChipTone) invoiceStatus(Json invoice) => switch (invoice['status']) {
  'PAID' => ('পরিশোধিত', 'Paid', ChipTone.success),
  'SUBMITTED' => ('যাচাই চলছে', 'Being checked', ChipTone.info),
  'WAIVED' => ('মওকুফ', 'Waived', ChipTone.neutral),
  'CANCELLED' => ('বাতিল', 'Cancelled', ChipTone.neutral),
  _ when invoice['overdue'] == true => ('সময় পেরিয়েছে', 'Overdue', ChipTone.danger),
  _ => ('বাকি', 'Due', ChipTone.warning),
};

/// `2026-12` as `ডিসেম্বর ২০২৬`.
String monthLabel(String month, TechnicianFormat format) {
  final day = format.date(TechnicianFormat.parse('$month-15T00:00:00Z'));
  return day.substring(day.indexOf(' ') + 1);
}

/// Whether customers can find this partner in the app's lists, and why.
class ListingState {
  const ListingState(this.visible, this.title, this.body, this.tone);

  final bool visible;
  final String title;
  final String body;
  final NoticeTone tone;

  static ListingState doctor(Json d, TechnicianFormat f) {
    String t(String bn, String en) => f.english ? en : bn;
    String day(String key) => f.date(TechnicianFormat.parse(d[key]));
    final free = f.date(lastDayBefore(TechnicianFormat.parse(d['freeUntil'])));
    final shown = t('ইউজার অ্যাপের তালিকায় আপনাকে দেখা যাচ্ছে', 'Customers can find you in the app');
    final hidden = t('ইউজার অ্যাপের তালিকায় আপনাকে দেখা যাচ্ছে না', 'Customers cannot find you in the app');
    return switch (d['state']) {
      'ACTIVE' => ListingState(
        true,
        shown,
        t('প্যাকেজের মেয়াদ ${day('visibleUntil')} পর্যন্ত।', 'Your package runs until ${day('visibleUntil')}.'),
        NoticeTone.success,
      ),
      'FREE' => ListingState(
        true,
        shown,
        t('$free পর্যন্ত প্যাকেজ লাগবে না।', 'No package needed until $free.'),
        NoticeTone.success,
      ),
      'GRACE' => ListingState(
        true,
        t('প্যাকেজের মেয়াদ শেষ', 'Your package has expired'),
        t(
          '${day('graceUntil')} পর্যন্ত তালিকায় থাকবেন। এর আগে প্যাকেজ নবায়ন করুন।',
          'You stay listed until ${day('graceUntil')}. Renew before then.',
        ),
        NoticeTone.warning,
      ),
      'NONE' => ListingState(
        false,
        hidden,
        t('একটি প্যাকেজ নিলে আবার দেখা যাবে।', 'Buy a package to be listed.'),
        NoticeTone.danger,
      ),
      'EXPIRED' => ListingState(
        false,
        hidden,
        t('প্যাকেজের মেয়াদ শেষ। নবায়ন করলে আবার দেখা যাবে।', 'Your package has expired. Renew to be listed again.'),
        NoticeTone.danger,
      ),
      _ => ListingState(
        true,
        shown,
        d['requiredFrom'] == null
            ? t('এখন প্যাকেজ ছাড়াই তালিকায় আছেন।', 'You are listed without a package for now.')
            : t(
                '${day('requiredFrom')} থেকে তালিকায় থাকতে প্যাকেজ লাগবে।',
                'From ${day('requiredFrom')} you need a package to stay listed.',
              ),
        NoticeTone.info,
      ),
    };
  }

  static ListingState technician(Json d, TechnicianFormat f) {
    String t(String bn, String en) => f.english ? en : bn;
    final free = f.date(lastDayBefore(TechnicianFormat.parse(d['freeUntil'])));
    final shown = t('ইউজার অ্যাপের তালিকায় আপনাকে দেখা যাচ্ছে', 'Customers can find you in the app');
    return switch (d['state']) {
      'OVERDUE' => ListingState(
        false,
        t('ইউজার অ্যাপের তালিকায় আপনাকে দেখা যাচ্ছে না', 'Customers cannot find you in the app'),
        t('বাকি বিল পরিশোধ করলে আবার দেখা যাবে।', 'Pay the overdue bill to be listed again.'),
        NoticeTone.danger,
      ),
      'DUE' => ListingState(
        true,
        t('মাসিক বিল বাকি আছে', 'A monthly bill is due'),
        t('শেষ তারিখের মধ্যে না দিলে তালিকায় দেখা যাবে না।', 'Pay by the due date to stay listed.'),
        NoticeTone.warning,
      ),
      'FREE' => ListingState(
        true,
        shown,
        t('$free পর্যন্ত মাসিক ফি লাগবে না।', 'No monthly fee until $free.'),
        NoticeTone.success,
      ),
      'CLEAR' => ListingState(true, shown, t('কোনো বিল বাকি নেই।', 'Nothing is due.'), NoticeTone.success),
      _ => ListingState(true, shown, t('মাসিক বিল এখনো শুরু হয়নি।', 'Monthly billing has not started yet.'), NoticeTone.info),
    };
  }
}
