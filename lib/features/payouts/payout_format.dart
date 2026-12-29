/// Taka, dates and words for the payout screens. Dates are shown in Dhaka time (UTC+6).
library;

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
const _bnMonths = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];
const _enMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _bnWeekdays = ['সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার'];
const _enWeekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String digits(String s, {required bool english}) =>
    english ? s : s.replaceAllMapped(RegExp(r'\d'), (m) => _bnDigits[int.parse(m[0]!)]);

/// `৳১৭,৫৫০` (or `৳17,550.50` when there are paisa).
String taka(num value, {required bool english}) {
  final fixed = value.abs().toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final text = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  return '${value < 0 ? '−' : ''}৳${digits(text, english: english)}';
}

DateTime? dhaka(String? iso) => iso == null ? null : DateTime.tryParse(iso)?.toUtc().add(const Duration(hours: 6));

String dayMonth(String? iso, {required bool english, bool year = false, bool weekday = false}) {
  final d = dhaka(iso);
  if (d == null) return '—';
  final month = (english ? _enMonths : _bnMonths)[d.month - 1];
  final wd = weekday ? '${(english ? _enWeekdays : _bnWeekdays)[d.weekday - 1]} ' : '';
  final text = english ? '$wd${d.day} $month${year ? ' ${d.year}' : ''}' : '$wd${digits('${d.day}', english: false)} $month${year ? ' ${digits('${d.year}', english: false)}' : ''}';
  return text;
}

/// `2026-12` as "December 2026" / "ডিসেম্বর ২০২৬".
String monthYear(String? key, {required bool english}) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key ?? '');
  if (m == null) return '—';
  final month = (english ? _enMonths : _bnMonths)[int.parse(m[2]!) - 1];
  return english ? '$month ${m[1]}' : '$month ${digits(m[1]!, english: false)}';
}

String methodName(String? code, {required bool english}) => switch (code) {
  'BKASH' => english ? 'bKash' : 'বিকাশ',
  'NAGAD' => english ? 'Nagad' : 'নগদ',
  'ROCKET' => english ? 'Rocket' : 'রকেট',
  'BANK' => english ? 'Bank' : 'ব্যাংক',
  _ => '—',
};

/// `বিকাশ ••৫৬৭৮`
String accountLabel(String? method, String? last4, {required bool english}) =>
    '${methodName(method, english: english)}${last4 == null || last4.isEmpty ? '' : ' ••${digits(last4, english: english)}'}';

double asDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
