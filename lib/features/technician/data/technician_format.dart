/// Bengali-first formatting for the technician workspace: digits, taka, Dhaka dates and 12-hour time.
///
/// There is no `intl` package in this app, and the rest of it inlines a Bengali digit loop per call site. This is the
/// one place the technician screens ask, so a number reads the same on every screen: Bengali digits in Bengali mode,
/// Latin digits in English mode, and every timestamp rendered against Asia/Dhaka (UTC+6, no DST) rather than the
/// device's zone — a technician standing in Dhaka at 23:30 must not see tomorrow's date.
library;

/// The animal's name, in the workspace's words rather than the enum's.
String animalLabel(String animalType, {required bool english}) =>
    switch (animalType.toUpperCase()) {
      'COW' || 'CATTLE' => english ? 'Cow' : 'গরু',
      'GOAT' => english ? 'Goat' : 'ছাগল',
      'BUFFALO' => english ? 'Buffalo' : 'মহিষ',
      'SHEEP' => english ? 'Sheep' : 'ভেড়া',
      _ => english ? 'Animal' : 'প্রাণী',
    };

const _bnDigits = '০১২৩৪৫৬৭৮৯';

/// Asia/Dhaka is a fixed UTC+6 with no daylight saving, so an offset is exact and needs no tz database.
const _dhakaOffset = Duration(hours: 6);

const _monthsBn = [
  'জানুয়ারি',
  'ফেব্রুয়ারি',
  'মার্চ',
  'এপ্রিল',
  'মে',
  'জুন',
  'জুলাই',
  'আগস্ট',
  'সেপ্টেম্বর',
  'অক্টোবর',
  'নভেম্বর',
  'ডিসেম্বর',
];

const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _monthsShortBn = [
  'জানু',
  'ফেব',
  'মার্চ',
  'এপ্রি',
  'মে',
  'জুন',
  'জুলা',
  'আগ',
  'সেপ্ট',
  'অক্টো',
  'নভে',
  'ডিসে',
];

const _weekdaysBn = ['সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার'];
const _weekdaysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// The Bangla day parts, in the order the clock runs them. `রাত` wraps past midnight into the small hours.
String _dayPartBn(int hour) {
  if (hour >= 4 && hour < 6) return 'ভোর';
  if (hour >= 6 && hour < 12) return 'সকাল';
  if (hour >= 12 && hour < 16) return 'দুপুর';
  if (hour >= 16 && hour < 18) return 'বিকাল';
  if (hour >= 18 && hour < 20) return 'সন্ধ্যা';
  return 'রাত';
}

String _dayPartEn(int hour) {
  if (hour >= 4 && hour < 6) return 'early morning';
  if (hour >= 6 && hour < 12) return 'morning';
  if (hour >= 12 && hour < 16) return 'noon';
  if (hour >= 16 && hour < 18) return 'afternoon';
  if (hour >= 18 && hour < 20) return 'evening';
  return 'night';
}

class TechnicianFormat {
  const TechnicianFormat({required this.english});

  /// Bengali unless the workspace is in English mode.
  final bool english;

  /// Converts every ASCII digit to its Bengali counterpart in Bengali mode; leaves the string alone in English.
  ///
  /// A code such as a bull number or a batch number goes through this only when the operator asked for Bengali
  /// digits: those are stored values, and some of them must stay legible to a company clerk reading Latin digits.
  String digits(String value, {bool forceLatin = false}) {
    if (english || forceLatin) return value;
    final out = StringBuffer();
    for (final unit in value.codeUnits) {
      final digit = unit - 0x30;
      out.writeCharCode(digit >= 0 && digit <= 9 ? _bnDigits.codeUnitAt(digit) : unit);
    }
    return out.toString();
  }

  /// Bengali digits typed or shown in a field, turned back into the ASCII digits a parser and the server read.
  static String latinDigits(String value) {
    final out = StringBuffer();
    for (final unit in value.codeUnits) {
      final digit = _bnDigits.codeUnits.indexOf(unit);
      out.writeCharCode(digit >= 0 ? 0x30 + digit : unit);
    }
    return out.toString();
  }

  /// A typed amount in either script, `১২০০` or `1,200`. Null when it is not a number.
  static double? parseAmount(Object? raw) =>
      double.tryParse(latinDigits('${raw ?? ''}').replaceAll(',', '').trim());

  /// A typed whole number in either script.
  static int? parseCount(Object? raw) => int.tryParse(latinDigits('${raw ?? ''}').trim());

  /// A grouping-separated integer, in the script of the current mode.
  String number(num value, {int decimals = 0}) {
    final fixed = value.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final whole = parts.first;
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      final fromEnd = whole.length - i;
      buffer.write(whole[i]);
      if (fromEnd > 1 && fromEnd % 3 == 1) buffer.write(',');
    }
    final tail = parts.length > 1 ? '.${parts[1]}' : '';
    return '${value < 0 ? '-' : ''}${digits('$buffer$tail')}';
  }

  /// Taka with the sign in front: `৳১,২০০`. Zero is written out, not hidden — a zero price is real information.
  String taka(num value, {int decimals = 0}) => '৳${number(value, decimals: decimals)}';

  /// `২৩ ডিসেম্বর ২০২৬`
  String date(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'Not set' : 'তথ্য নেই';
    return english
        ? '${local.day} ${_monthsEn[local.month - 1]} ${local.year}'
        : '${digits('${local.day}')} ${_monthsBn[local.month - 1]} ${digits('${local.year}')}';
  }

  /// `২৩ ডিসে` — for a list row where the year is obvious.
  String shortDate(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'Not set' : 'তথ্য নেই';
    return english
        ? '${local.day} ${_monthsEn[local.month - 1].substring(0, 3)}'
        : '${digits('${local.day}')} ${_monthsShortBn[local.month - 1]}';
  }

  /// `সোমবার, ২৩ ডিসেম্বর`
  String weekdayDate(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'Not set' : 'তথ্য নেই';
    final weekday = english ? _weekdaysEn[local.weekday - 1] : _weekdaysBn[local.weekday - 1];
    return '$weekday, ${shortDate(at)}';
  }

  /// `বিকাল ৪:৩০` — the Bangla day part, then a 12-hour clock. 00:20 is `রাত ১২:২০`, as it is spoken.
  String time(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'Not set' : 'তথ্য নেই';
    final hour = local.hour;
    final twelve = hour % 12 == 0 ? 12 : hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final part = english ? _dayPartEn(hour) : _dayPartBn(hour);
    return '$part ${digits('$twelve:$minute')}';
  }

  /// `২৩ ডিসেম্বর, বিকাল ৪:৩০`
  String dateTime(DateTime? at) {
    if (dhaka(at) == null) return english ? 'Not set' : 'তথ্য নেই';
    return '${date(at)}, ${time(at)}';
  }

  /// `আজ`, `কাল`, `গতকাল`, otherwise the short date. Used where the technician thinks in days, not dates.
  String relativeDay(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'Not set' : 'তথ্য নেই';
    final today = dhaka(DateTime.now())!;
    final days = DateTime.utc(local.year, local.month, local.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    if (days == 0) return english ? 'Today' : 'আজ';
    if (days == 1) return english ? 'Tomorrow' : 'আগামীকাল';
    if (days == -1) return english ? 'Yesterday' : 'গতকাল';
    return shortDate(at);
  }

  /// `৩ দিন আগে` / `৩ দিন পরে`, for a follow-up date the technician is counting towards.
  String daysFromNow(DateTime? at) {
    final local = dhaka(at);
    if (local == null) return english ? 'No date set' : 'কোনো তারিখ দেওয়া হয়নি';
    final today = dhaka(DateTime.now())!;
    final days = DateTime.utc(local.year, local.month, local.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    if (days == 0) return english ? 'Today' : 'আজ';
    if (days > 0) return english ? 'In $days days' : '${digits('$days')} দিন পরে';
    return english ? '${-days} days ago' : '${digits('${-days}')} দিন আগে';
  }

  /// Converts an instant to Dhaka wall-clock fields. The returned value is UTC-flagged on purpose: only its
  /// year/month/day/hour fields are read, so the device's own zone never shifts them.
  static DateTime? dhaka(DateTime? at) {
    if (at == null) return null;
    return at.toUtc().add(_dhakaOffset);
  }

  /// Parses an ISO string from the API. Anything unparseable is null, which every formatter renders as `তথ্য নেই`.
  static DateTime? parse(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  /// Today's Dhaka date at midnight, used as a default for a "service date" field the technician confirms.
  static DateTime todayDhaka() {
    final local = dhaka(DateTime.now())!;
    return DateTime.utc(local.year, local.month, local.day);
  }
}
