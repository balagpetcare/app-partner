/// One place that turns a failure into something a technician can read.
///
/// The rest of the app shows `ApiFailure.message` raw, which is the server's own Bengali sentence — fine until the
/// server answers with a code the screen needs to act on (`ALREADY_TAKEN` is not "something went wrong", it means
/// another technician has the job). Every technician screen therefore asks this class, which maps the server code
/// first, then the transport failure, then falls back to a generic line that never leaks an exception.
library;

import '../../../core/network/partner_api.dart';

/// A failure already reduced to the two things a screen does with it: what to say, and which field to blame.
class TechnicianError {
  const TechnicianError(this.bn, this.en, {this.fieldErrors = const {}, this.code, this.blocking = true});

  final String bn;
  final String en;
  final Map<String, String> fieldErrors;
  final String? code;

  /// A field error belongs under its input; a blocking error goes in the centred dialog.
  final bool blocking;

  String text(bool english) => english ? en : bn;
}

const _transportGenericBn = 'সংযোগ করা যায়নি। ইন্টারনেট দেখে আবার চেষ্টা করুন।';
const _transportGenericEn = 'Could not reach the server. Check the connection and try again.';

/// Server codes the technician workspace acts on. Anything not listed falls back to the server's own message.
const _byCode = <String, (String, String)>{
  'NOT_FOUND': ('তথ্যটি পাওয়া যায়নি।', 'That item no longer exists.'),
  'FORBIDDEN': ('এই কাজটি আপনার জন্য নয়।', 'This action is not yours to take.'),
  'INVALID_STATUS': ('এই অবস্থায় এই কাজটি করা যাবে না।', 'That is not allowed in the current state.'),
  'INVALID_TRANSITION': (
    'ধাপটি ঠিক নেই। আগের ধাপটি আগে সম্পন্ন করুন।',
    'Wrong step. Finish the previous step first.',
  ),
  'AREA_MISMATCH': (
    'এই অনুরোধ আপনার এলাকার বাইরে।',
    'That request is outside your approved area.',
  ),
  'ALREADY_TAKEN': (
    'অন্য একজন কর্মী ইতিমধ্যে এই কাজটি নিয়েছেন।',
    'Another technician has already taken this job.',
  ),
  'ALREADY_COMPLETED': ('এই সেবার রেকর্ড আগেই লেখা হয়েছে।', 'This service already has a record.'),
  'INVALID_FEE': ('টাকার পরিমাণটি সঠিক নয়।', 'That amount is not valid.'),
  'BATCH_REQUIRED': ('ব্যাচ বেছে নিতে হবে।', 'Choose a batch.'),
  'INSUFFICIENT_STOCK': ('স্টকে যথেষ্ট স্ট্র নেই।', 'Not enough straws in stock.'),
  'STOCK_EXPIRED': ('এই ব্যাচের মেয়াদ শেষ।', 'That batch has expired.'),
  'NOT_INVITED': ('আপনি এই আমন্ত্রণের জন্য নির্বাচিত নন।', 'You were not invited to this.'),
  'NO_SEMEN_SERVICE': (
    'আগে একটি সিমেন সেবা যোগ করুন।',
    'Add a semen service first.',
  ),
  'OVER_CONFIRM': (
    'পাঠানোর চেয়ে বেশি সংখ্যা নিশ্চিত করা যাবে না।',
    'You cannot confirm more than was sent.',
  ),
  'ALREADY_SETTLED': ('এই ডেলিভারি আগেই নিষ্পত্তি হয়েছে।', 'This delivery is already settled.'),
  'REASON_REQUIRED': ('কারণ লিখতে হবে।', 'A reason is required.'),
  'INVALID_INPUT': ('তথ্যটি সঠিক নয়।', 'Some of that information is not valid.'),
  'VALIDATION_ERROR': ('কিছু তথ্য সঠিক নয়।', 'Some of the information is not valid.'),
  'NO_PROFILE': ('প্রজনন কর্মীর প্রোফাইল পাওয়া যায়নি।', 'No technician profile found.'),
  'NO_ACTIVE_PROFILE': ('অনুমোদিত প্রোফাইল নেই।', 'Your profile is not approved yet.'),
  'DATABASE_ERROR': ('সার্ভারে সমস্যা হয়েছে। আবার চেষ্টা করুন।', 'The server had a problem. Try again.'),
  'UNAUTHORIZED': ('আবার লগইন করুন।', 'Please sign in again.'),
};

class TechnicianErrors {
  const TechnicianErrors({required this.english});

  final bool english;

  TechnicianError of(Object error) {
    if (error is ApiFailure) return _fromFailure(error);
    return TechnicianError(_transportGenericBn, _transportGenericEn);
  }

  TechnicianError _fromFailure(ApiFailure failure) {
    final code = failure.code;
    final known = code == null ? null : _byCode[code];
    final fields = _fields(failure.details);
    if (fields.isNotEmpty) {
      return TechnicianError(
        'কিছু তথ্য সঠিক নয়।',
        'Some of the information is not valid.',
        fieldErrors: fields,
        code: code,
        blocking: false,
      );
    }
    if (known != null) {
      return TechnicianError(known.$1, known.$2, code: code);
    }
    // No code: the transport failed before the server answered.
    if (code == null) {
      if (failure.status == 401) {
        return const TechnicianError('আবার লগইন করুন।', 'Please sign in again.', code: 'UNAUTHORIZED');
      }
      if (failure.status == 403) {
        return const TechnicianError(
          'এই কাজটি আপনার জন্য অনুমোদিত নয়।',
          'Your account is not allowed to do that.',
          code: 'FORBIDDEN',
        );
      }
      if (failure.status >= 500) {
        return const TechnicianError(
          'সার্ভারে সমস্যা হয়েছে। কিছুক্ষণ পরে আবার চেষ্টা করুন।',
          'The server had a problem. Try again in a moment.',
        );
      }
    }
    // A code we do not know, or a server sentence: show it, because it is still more useful than a generic line.
    final text = failure.message.trim();
    if (text.isNotEmpty && text != 'Request failed') {
      return TechnicianError(text, text, code: code);
    }
    return TechnicianError(_transportGenericBn, _transportGenericEn, code: code);
  }

  /// The server sends `{fieldErrors: {field: [message]}}` from a Zod flatten, and `{fields: [{path, message}]}`
  /// from the telemed validators. Both are read, so the same map serves every route.
  Map<String, String> _fields(Map<String, dynamic>? details) {
    if (details == null) return const {};
    final out = <String, String>{};
    final byField = details['fieldErrors'];
    if (byField is Map) {
      for (final entry in byField.entries) {
        final messages = entry.value;
        if (messages is List && messages.isNotEmpty) {
          out['${entry.key}'] = '${messages.first}';
        } else if (messages is String && messages.isNotEmpty) {
          out['${entry.key}'] = messages;
        }
      }
    }
    final list = details['fields'];
    if (list is List) {
      for (final row in list) {
        if (row is! Map) continue;
        final path = row['path'];
        final message = row['message'];
        if (message is String && message.isNotEmpty) {
          out[path is String ? path : '$path'] = message;
        }
      }
    }
    return out.isEmpty ? const {} : out;
  }
}
