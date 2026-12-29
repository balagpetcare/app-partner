import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, kIsWeb;
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'public_media_cache.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'call_screen.dart';
import 'questionnaire_care.dart';
import 'prescription_care.dart';
import 'telemed_push.dart';
import 'telemed_review.dart';
import 'doctor_patient_summary.dart';
import 'doctor_complete_sheet.dart';
export 'telemed_theme.dart';
export 'telemed_tokens.g.dart';
export 'call_screen.dart' show PraniCallScreen;
export 'telemed_push.dart' show TelemedPush, TelemedNotificationSettingsTile;
export 'image_crop_editor.dart';
export 'notification_inbox.dart';
export 'public_media_cache.dart';
export 'questionnaire_care.dart';
export 'prescription_care.dart';
export 'prescription_scan.dart';
export 'prescription_verify.dart';
export 'telemed_review.dart';
export 'doctor_dashboard.dart';
export 'doctor_request_detail.dart';
export 'doctor_patient_summary.dart';
export 'doctor_complete_sheet.dart';
export 'service_description.dart';
export 'service_video_preview.dart';

typedef TelemedJson = Map<String, dynamic>;
typedef TelemedRequest = Future<TelemedJson> Function(
  String method,
  String path, [
  TelemedJson? body,
]);
typedef TelemedDownload = Future<Uint8List> Function(String path);

String _t(bool english, String bn, String en) => english ? en : bn;

const String _genericTelemedBn =
    'টেলিমেডিসিন অনুরোধ সম্পন্ন করা যায়নি। আবার চেষ্টা করুন।';
const String _genericTelemedEn =
    'Telemedicine request could not be completed. Please try again.';

String? _errorCode(Object e) {
  try {
    final c = (e as dynamic).code;
    return c is String ? c : null;
  } catch (_) {
    return null;
  }
}

String? _errorDetail(Object e, String key) {
  try {
    final details = (e as dynamic).details;
    final value = details is Map ? details[key] : null;
    return value is String ? value : null;
  } catch (_) {
    return null;
  }
}

String? friendlyTelemedError(Object e, bool english) {
  final code = _errorCode(e);
  if (code == 'NOT_AWAITING_DOCTOR') {
    switch (_errorDetail(e, 'currentStatus')) {
      case 'EXPIRED':
      case 'REFUND_PENDING':
      case 'REFUNDED':
        return _t(
          english,
          'সময় শেষ হয়ে গেছে, রোগীর টাকা ওয়ালেটে ফেরত দেওয়া হয়েছে',
          'The request expired and the patient was refunded to their wallet.',
        );
      case 'IN_PROGRESS':
        return _t(
          english,
          'অনুরোধটি অন্য ডিভাইস থেকে ইতিমধ্যে গ্রহণ করা হয়েছে',
          'The request was already accepted on another device.',
        );
      case 'CANCELLED':
      case 'DOCTOR_DECLINED':
        return _t(
          english,
          'রোগী অনুরোধটি বাতিল করেছেন',
          'The patient cancelled this request.',
        );
    }
  }
  if (code == null) return null;
  final messages = <String, (String, String)>{
    'NOT_AWAITING_DOCTOR': (
      'এই অনুরোধটি আর ডাক্তারের উত্তরের অপেক্ষায় নেই।',
      'This request is no longer waiting for the doctor’s response.',
    ),
    'DOCTOR_UNAVAILABLE': (
      'ডাক্তার এই মুহূর্তে অনুপলব্ধ।',
      'The doctor is unavailable right now.',
    ),
    'PROBLEM_TOO_LONG': (
      'সমস্যার বিবরণটি ছোট করে লিখুন।',
      'Shorten the problem description.',
    ),
    'ANIMAL_NOT_OWNED': (
      'বাছাই করা প্রাণীটি আপনার অ্যাকাউন্টের নয়।',
      'The selected animal does not belong to your account.',
    ),
    'ANIMAL_TYPE_INVALID': (
      'সঠিক প্রাণীর ধরন বাছাই করুন।',
      'Choose a valid animal type.',
    ),
    'PAYMENT_AMOUNT_MISMATCH': (
      'পেমেন্টের পরিমাণ মেলেনি। পেমেন্ট যাচাই করুন।',
      'Payment amount did not match. Verify the payment.',
    ),
    'INSUFFICIENT_WALLET': (
      'ওয়ালেটে পর্যাপ্ত টাকা নেই।',
      'Insufficient wallet balance.',
    ),
    'NOT_FOUND': (
      'টেলিমেডিসিনের তথ্য পাওয়া যায়নি।',
      'Telemedicine record was not found.',
    ),
    'OUT_OF_RADIUS': (
      'এই অবস্থান ডাক্তারের সেবা-সীমার বাইরে। অন্য ডাক্তার বা অবস্থান বাছুন।',
      'This location is outside the doctor’s service range. Choose another doctor or location.',
    ),
    'OUT_OF_AREA': (
      'ডাক্তার এই এলাকায় হোম ভিজিট দেন না। অন্য এলাকা বা ডাক্তার বাছুন।',
      'This doctor does not visit this area. Choose another area or doctor.',
    ),

    'DOCTOR_BUSY': (
      'ডাক্তার এই মুহূর্তে অন্য একটি কলে আছেন। একটু পরে আবার চেষ্টা করুন।',
      'The doctor is on another call right now. Please try again shortly.',
    ),
    'CALL_ALREADY_OPEN': (
      'এই পরামর্শে একটি কল ইতিমধ্যে চলছে।',
      'A call is already ringing or active on this consultation.',
    ),
    'CALL_NOT_JOINABLE': (
      'এই কলটিতে এখন যোগ দেওয়া যাচ্ছে না।',
      'This call cannot be joined now.',
    ),
    'NOT_PARTICIPANT': (
      'এই কলের অংশগ্রহণকারী নন।',
      'You are not a participant in this call.',
    ),
    'NOT_CALLEE': ('কল গ্রহণ করার অনুমতি নেই।', 'You cannot answer this call.'),
    'NOT_CALLER': (
      'কলটি বাতিল করার অনুমতি নেই।',
      'You cannot cancel this call.',
    ),
    'CONSULTATION_NOT_ACTIVE': (
      'পরামর্শটি এখন সক্রিয় নয়।',
      'This consultation is not active.',
    ),
    'DIRECT_UNAVAILABLE': (
      'এই সরাসরি কলটি আর পাওয়া যাচ্ছে না।',
      'This direct call is no longer available.',
    ),
    'INVALID_MODE': ('কলের ধরন সঠিক নয়।', 'Invalid call mode.'),
    'INVALID_BODY': ('কল অনুরোধটি সঠিক নয়।', 'Invalid call request.'),
    'UNAUTHENTICATED': (
      'টেলিমেডিসিন ব্যবহার করতে সাইন ইন করুন।',
      'Sign in to use telemedicine.',
    ),
    'INVALID_TRANSITION': (
      'কলের অবস্থা বদলে গেছে। আবার চেষ্টা করুন।',
      'Call state changed. Please try again.',
    ),
  };
  final message = messages[code];
  return message == null
      ? _t(english, _genericTelemedBn, _genericTelemedEn)
      : _t(english, message.$1, message.$2);
}

List<TelemedJson> _rows(TelemedJson data, String key) =>
    (data[key] as List? ?? []).whereType<Map>().map(TelemedJson.from).toList();
String _id() => List.generate(
  16,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

String _callLabel(Object? value, bool english) {
  Map? info;
  try {
    final decoded = jsonDecode(value?.toString() ?? '');
    if (decoded is Map) info = decoded;
  } catch (_) {}
  if (info?['mode'] != 'AUDIO' && info?['mode'] != 'VIDEO') {
    return _t(english, 'কলের তথ্য', 'Call record');
  }
  final video = info?['mode'] == 'VIDEO';
  final missed = info?['status'] == 'MISSED';
  final rejected = info?['status'] == 'REJECTED';
  if (missed) return _t(english, 'মিসড কল', 'Missed call');
  if (rejected) return _t(english, 'প্রত্যাখ্যাত কল', 'Declined call');
  final label = video
      ? _t(english, 'ভিডিও কল', 'Video call')
      : _t(english, 'অডিও কল', 'Audio call');
  final seconds = info?['durationSeconds'];
  if (seconds is num && seconds > 0) {
    final minutes = (seconds / 60).ceil();
    return label + ' · ' + _t(english, '$minutes মিনিট', '$minutes minutes');
  }
  return label;
}

Future<void> startTelemedCall(
  BuildContext context, {
  required TelemedRequest request,
  required TelemedDownload download,
  required bool english,
  required String consultationId,
  required bool video,
}) async {
  final call = await request(
    'POST',
    '/api/telemed/consultations/$consultationId/calls',
    {'mode': video ? 'VIDEO' : 'AUDIO'},
  );
  final id = call['id'] as String;
  if (!context.mounted) {
    await request('POST', '/api/telemed/calls/$id/cancel');
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TelemedCallPage(
        request: request,
        download: download,
        english: english,
        callId: id,
        video: video,
      ),
    ),
  );
}

/// Accept a paid instant request before ringing the customer.
Future<void> acceptInstantAndCall(
  BuildContext context, {
  required TelemedRequest request,
  required TelemedDownload download,
  required bool english,
  required String consultationId,
  required bool video,
}) async {
  await request(
    'POST',
    '/api/telemed/instant/consultations/$consultationId/accept',
  );
  if (!context.mounted) return;
  await startTelemedCall(
    context,
    request: request,
    download: download,
    english: english,
    consultationId: consultationId,
    video: video,
  );
}

/// Open the existing consultation conversation after the server authorizes it.
Future<void> openConsultationChat(
  BuildContext context, {
  required TelemedRequest request,
  required TelemedDownload download,
  required bool english,
  required String consultationId,
  ValueChanged<String>? onBookDoctor,
  String? doctorProfileId,
}) async {
  final c = await request(
    'GET',
    '/api/telemed/chat/consultations/$consultationId/conversation',
  );
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TelemedChatPage(
        request: request,
        download: download,
        english: english,
        conversationId: c['id'] as String,
        consultationId: consultationId,
        onBookDoctor: onBookDoctor,
        doctorProfileId: doctorProfileId,
        peer:
            (c['peer'] as Map?)?['name']?.toString() ??
            _t(english, 'অংশগ্রহণকারী', 'Participant'),
      ),
    ),
  );
}

Future<void> acceptInstantAndChat(
  BuildContext context, {
  required TelemedRequest request,
  required TelemedDownload download,
  required bool english,
  required String consultationId,
}) async {
  await request(
    'POST',
    '/api/telemed/instant/consultations/$consultationId/accept',
  );
  if (!context.mounted) return;
  await openConsultationChat(
    context,
    request: request,
    download: download,
    english: english,
    consultationId: consultationId,
  );
}

class TelemedAppointmentsPage extends StatefulWidget {
  const TelemedAppointmentsPage({
    super.key,
    required this.request,
    required this.download,
    required this.english,
    this.isDoctor = false,
    this.onBookDoctor,
    this.animalArtwork,
    this.focusConsultationId,
  });
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english;
  final bool isDoctor;
  final ValueChanged<String>? onBookDoctor;

  /// Species artwork owned by the host app: the shared package ships no species pictures. The callback
  /// receives the registry species code and returns the image to draw; null falls back to a paw icon.
  final ImageProvider Function(String? speciesCode)? animalArtwork;

  /// Opens this consultation's details once the list has loaded (a tapped appointment notification).
  final String? focusConsultationId;
  @override
  State<TelemedAppointmentsPage> createState() =>
      _TelemedAppointmentsPageState();
}

/// The chip a row is counted under. Every row lands in exactly one, so the chip counts add up.
enum _ApptBucket { ongoing, upcoming, done, cancelled }

class _TelemedAppointmentsPageState extends State<TelemedAppointmentsPage> {
  static const _bangladesh = Duration(hours: 6);
  static const _months = [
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

  List<TelemedJson> appointments = [];
  Map<String, String> speciesLabels = {};
  final query = TextEditingController();
  Timer? timer;
  bool loading = true, working = false, focusedOpened = false;
  String? error;
  _ApptBucket? filter;
  String t(String bn, String en) => _t(widget.english, bn, en);

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!working &&
          !loading &&
          appointments.any((a) => a['status'] == 'AWAITING_DOCTOR')) {
        load(quiet: true);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    query.dispose();
    super.dispose();
  }

  Future<void> load({bool quiet = false}) async {
    if (mounted && !quiet) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final data = await Future.wait([
        widget.request('GET', '/api/telemed/appointments/mine'),
        widget.request(
          'GET',
          '/api/telemed/instant/mine${widget.isDoctor ? '?role=doctor' : ''}',
        ),
      ]);
      var labels = speciesLabels;
      try {
        final catalog = await widget.request(
          'GET',
          '/api/telemed/animal-catalog',
        );
        labels = {
          for (final s in _rows(catalog, 'species'))
            if (s['code'] != null && s['label'] != null)
              s['code'].toString().toUpperCase(): s['label'].toString(),
        };
      } catch (_) {
        // Species names only decorate a card; an empty catalogue leaves the rest intact.
      }
      if (!mounted) return;
      setState(() {
        appointments = [
          ..._rows(data[0], 'appointments'),
          // Instant consultations arrive in their own shape; `_instant`, `start` and `problem` line
          // them up with booked ones so one card builder and one details page serve both.
          for (final a in _rows(data[1], 'consultations'))
            {
              ...a,
              '_instant': true,
              'start': a['createdAt'],
              'problem': a['intakeProblem'],
            },
        ];
        speciesLabels = labels;
        loading = false;
        error = null;
      });
      openFocused();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = careOffline(e)
            ? t(
                'ইন্টারনেট সংযোগ নেই। সংযোগ ফিরে এলে আবার চেষ্টা করুন।',
                'No internet connection. Try again when you are back online.',
              )
            : t(
                'অ্যাপয়েন্টমেন্ট লোড করা যায়নি। আবার চেষ্টা করুন।',
                'Could not load appointments. Try again.',
              );
      });
    }
  }

  /// Opens the consultation a notification pointed at, once.
  void openFocused() {
    final id = widget.focusConsultationId;
    if (id == null || id.isEmpty || focusedOpened || !mounted) return;
    final match = appointments.where((a) => a['id'] == id);
    if (match.isEmpty) return;
    focusedOpened = true;
    final row = match.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openDetails(row);
    });
  }

  String idOf(TelemedJson row) => row['id']?.toString() ?? '';
  bool instantOf(TelemedJson row) => row['_instant'] == true;

  String nameOf(TelemedJson row) {
    final name = row['peerName']?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;
    return widget.isDoctor ? t('রোগী', 'Patient') : t('ডাক্তার', 'Doctor');
  }

  String problemOf(TelemedJson row) => row['problem']?.toString().trim() ?? '';

  String speciesOf(TelemedJson row) {
    final code = row['intakeSpeciesCode']?.toString().toUpperCase() ?? '';
    final fromServer = row['speciesName']?.toString().trim() ?? '';
    if (fromServer.isNotEmpty && fromServer != code) return fromServer;
    return speciesLabels[code] ?? fromServer;
  }

  String animalOf(TelemedJson row) {
    final name = row['animalName']?.toString().trim() ?? '';
    return name.isNotEmpty
        ? name
        : row['intakeAnimalType']?.toString().trim() ?? '';
  }

  int unreadOf(TelemedJson row) =>
      (row['unread'] as num?)?.toInt().clamp(0, 999) ?? 0;

  DateTime? atOf(TelemedJson row) =>
      DateTime.tryParse(row['start']?.toString() ?? '')?.toUtc();

  /// The chip a row belongs to.
  ///
  /// `SCHEDULED` stays upcoming even once its time has passed: the server owns joining and completion,
  /// so calling it finished here would be a guess. An instant consultation stays ongoing until it is
  /// completed or refunded — which is why instant requests nobody answered or closed still read চলমান.
  /// An instant request that was never paid is not upcoming, though: nobody can join it, so it files
  /// under cancelled rather than sitting at the top of the patient's list forever.
  _ApptBucket? bucketOf(TelemedJson row) => switch (row['status']?.toString()) {
    'PENDING_PAYMENT' when instantOf(row) => _ApptBucket.cancelled,
    'IN_PROGRESS' || 'AWAITING_DOCTOR' => _ApptBucket.ongoing,
    'SCHEDULED' || 'PENDING_PAYMENT' => _ApptBucket.upcoming,
    'COMPLETED' || 'SETTLEMENT_ELIGIBLE' || 'SETTLED' => _ApptBucket.done,
    'REFUNDED' ||
    'REFUND_PENDING' ||
    'EXPIRED' ||
    'CANCELLED' ||
    'DOCTOR_DECLINED' ||
    'PAYMENT_FAILED' => _ApptBucket.cancelled,
    _ => null,
  };

  /// Filtered and ordered for display. The doctor sees live work first, then everything newest first.
  List<TelemedJson> get visible {
    final text = query.text.trim().toLowerCase();
    final list = appointments.where((row) {
      if (filter != null && bucketOf(row) != filter) return false;
      if (text.isEmpty) return true;
      return [nameOf(row), animalOf(row), speciesOf(row), problemOf(row)].any(
        (field) => field.toLowerCase().contains(text),
      );
    }).toList();
    list.sort((a, b) {
      if (widget.isDoctor) {
        final live =
            (bucketOf(a) == _ApptBucket.ongoing ? 0 : 1) -
            (bucketOf(b) == _ApptBucket.ongoing ? 0 : 1);
        if (live != 0) return live;
      }
      final left = atOf(a), right = atOf(b);
      if (left == null) return right == null ? 0 : 1;
      if (right == null) return -1;
      return right.compareTo(left);
    });
    return list;
  }

  int countIn(_ApptBucket? bucket) => bucket == null
      ? appointments.length
      : appointments.where((a) => bucketOf(a) == bucket).length;

  String bn(String value) => widget.english
      ? value
      : value.replaceAllMapped(
          RegExp(r'[0-9]'),
          (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
        );

  DateTime? local(DateTime? value) => value?.add(_bangladesh);

  String clock(DateTime? value) {
    final d = local(value);
    if (d == null) return t('সময় জানা নেই', 'Time unavailable');
    final hour = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final suffix = d.hour < 12 ? t('পূর্বাহ্ন', 'AM') : t('অপরাহ্ন', 'PM');
    return bn(
      '${hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $suffix',
    );
  }

  String dateLine(String? value) {
    final d = local(DateTime.tryParse(value ?? ''));
    if (d == null) return t('সময় জানা নেই', 'Time unavailable');
    return bn(
      '${d.day}/${d.month}/${d.year} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
    );
  }

  /// The heading a card is grouped under: আজ, গতকাল, or the date itself.
  String dayLabel(DateTime? value) {
    final d = local(value);
    if (d == null) return t('সময় জানা নেই', 'Time unavailable');
    final now = local(DateTime.now().toUtc())!;
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return t('আজ', 'Today');
    if (day == today.subtract(const Duration(days: 1)))
      return t('গতকাল', 'Yesterday');
    return bn('${d.day} ${_months[d.month - 1]} ${d.year}');
  }

  String status(String? s) => switch (s) {
    'PENDING_PAYMENT' => t('পেমেন্ট অপেক্ষমাণ', 'Payment pending'),
    // The patient paid an instant request and nobody has answered: the doctor's queue, the patient's wait.
    'AWAITING_DOCTOR' => widget.isDoctor
        ? t('উত্তর দেওয়া বাকি', 'Waiting for you')
        : t('ডাক্তারের উত্তরের অপেক্ষায়', 'Awaiting doctor'),
    'SCHEDULED' => t('নির্ধারিত', 'Scheduled'),
    'IN_PROGRESS' => t('চলমান', 'In progress'),
    'PAYMENT_FAILED' => t('পেমেন্ট ব্যর্থ', 'Payment failed'),
    'COMPLETED' => t('সম্পন্ন', 'Completed'),
    'SETTLEMENT_ELIGIBLE' => t('নিষ্পত্তির যোগ্য', 'Settlement due'),
    'SETTLED' => t('নিষ্পত্তি হয়েছে', 'Settled'),
    'DOCTOR_DECLINED' => t('ডাক্তার গ্রহণ করেননি', 'Declined by doctor'),
    'EXPIRED' => t('মেয়াদ শেষ', 'Expired'),
    'REFUND_PENDING' => t('ফেরত প্রক্রিয়াধীন', 'Refund in progress'),
    'REFUNDED' => t('ফেরত দেওয়া হয়েছে', 'Refunded'),
    'CANCELLED' => t('বাতিল', 'Cancelled'),
    _ => t('অবস্থা জানা নেই', 'Status unavailable'),
  };

  (Color, Color) statusPaint(ColorScheme colors, String? value) => switch (value) {
    'IN_PROGRESS' => (colors.primaryContainer, colors.onPrimaryContainer),
    'AWAITING_DOCTOR' || 'PENDING_PAYMENT' => (
      colors.tertiaryContainer,
      colors.onTertiaryContainer,
    ),
    'SCHEDULED' => (colors.secondaryContainer, colors.onSecondaryContainer),
    _ => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
  };

  Future<void> openDetails(TelemedJson row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TelemedAppointmentDetail(
          row: row,
          request: widget.request,
          download: widget.download,
          english: widget.english,
          isDoctor: widget.isDoctor,
          status: status,
          date: dateLine,
          action: action,
          openChat: openChat,
          openPatientInfo: openPatientInfo,
          openPrescription: openPrescription,
          openQuestionnaireBuilder: openQuestionnaireBuilder,
          answerInstant: answerInstant,
          onBookDoctor: widget.onBookDoctor,
        ),
      ),
    );
    if (mounted) await load(quiet: true);
  }

  Future<void> action(
    TelemedJson row,
    bool verify, {
    bool video = true,
    bool complete = false,
  }) async {
    if (working) return;
    if (complete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('পরামর্শ শেষ করবেন?', 'Complete consultation?')),
          content: Text(
            t(
              'প্রেসক্রিপশন ছাড়াই শেষ করতে নিশ্চিত করুন।',
              'Confirm to finish without a prescription.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('বাতিল', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('শেষ করুন', 'Complete')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      working = true;
      error = null;
    });
    final id = idOf(row);
    String? notice;
    try {
      if (complete) {
        await widget.request('POST', '/api/telemed/service/$id/complete', {
          'withoutPrescription': true,
        });
      } else if (verify) {
        final result = await widget.request(
          'POST',
          instantOf(row)
              ? '/api/telemed/instant/consultations/$id/verify-payment'
              : '/api/telemed/appointments/$id/verify-payment',
        );
        if (result['status'] == 'PENDING_PAYMENT')
          notice = t('পেমেন্ট এখনও যাচাই হয়নি।', 'Payment is still pending.');
      } else {
        if (!instantOf(row))
          await widget.request('POST', '/api/telemed/appointments/$id/join');
        if (mounted)
          await startTelemedCall(
            context,
            request: widget.request,
            download: widget.download,
            english: widget.english,
            consultationId: id,
            video: video,
          );
      }
    } catch (e) {
      notice =
          friendlyTelemedError(e, widget.english) ??
          t(
            'এখন কাজটি করা যাচ্ছে না। সময় ও পেমেন্ট যাচাই করুন।',
            'Action unavailable. Check the appointment time and payment.',
          );
    } finally {
      if (mounted) {
        setState(() => working = false);
        await load();
        if (mounted && notice != null) setState(() => error = notice);
      }
    }
  }

  Future<void> openChat(TelemedJson row) async {
    if (working) return;
    setState(() => working = true);
    try {
      final id = idOf(row);
      final c = await widget.request(
        'GET',
        '/api/telemed/chat/consultations/$id/conversation',
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedChatPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            conversationId: c['id'] as String,
            consultationId: id,
            peer: (c['peer'] as Map?)?['name']?.toString() ?? nameOf(row),
          ),
        ),
      );
    } catch (_) {
      if (mounted)
        setState(
          () =>
              error = t('কথোপকথন খোলা যায়নি।', 'Could not open conversation.'),
        );
    } finally {
      if (mounted) setState(() => working = false);
      if (mounted) await load(quiet: true);
    }
  }

  Future<void> openPatientInfo(TelemedJson row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelemedPatientSummaryPage(
          request: widget.request,
          english: widget.english,
          consultationId: idOf(row),
          onPrescription: () => openPrescription(row),
        ),
      ),
    );
  }

  Future<void> openPrescription(TelemedJson row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelemedPrescriptionPage(
          request: widget.request,
          english: widget.english,
          consultationId: idOf(row),
        ),
      ),
    );
  }

  Future<void> openQuestionnaireBuilder(TelemedJson row) async {
    if (working) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelemedQuestionnaireBuilderPage(
          request: widget.request,
          english: widget.english,
          consultationId: idOf(row),
          speciesCode: row['intakeSpeciesCode'] as String?,
          speciesLabel: null,
        ),
      ),
    );
  }

  Future<void> answerInstant(
    TelemedJson row, {
    bool? video,
    bool chat = false,
  }) async {
    if (working) return;
    final id = idOf(row);
    if (video == null && !chat) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('অনুরোধ প্রত্যাখ্যান করবেন?', 'Decline this request?')),
          content: Text(
            t(
              'অর্থ ফেরতের প্রক্রিয়া শুরু হবে।',
              'This will initiate a refund.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('বাতিল', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('প্রত্যাখ্যান', 'Decline')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      working = true;
      error = null;
    });
    String? failure;
    try {
      if (chat) {
        await acceptInstantAndChat(
          context,
          request: widget.request,
          download: widget.download,
          english: widget.english,
          consultationId: id,
        );
      } else if (video == null) {
        await widget.request(
          'POST',
          '/api/telemed/instant/consultations/$id/decline',
        );
      } else {
        await acceptInstantAndCall(
          context,
          request: widget.request,
          download: widget.download,
          english: widget.english,
          consultationId: id,
          video: video,
        );
      }
    } catch (e) {
      failure =
          friendlyTelemedError(e, widget.english) ??
          t(
            'অনুরোধের অবস্থা যাচাই করে আবার চেষ্টা করুন।',
            'Check the request status and try again.',
          );
    } finally {
      if (mounted) {
        setState(() => working = false);
        await load();
        if (mounted && failure != null) setState(() => error = failure);
      }
    }
  }

  /// A booked appointment can be joined from five minutes before it starts until it ends; the server
  /// enforces the same window, so the button and the request agree.
  bool canJoin(TelemedJson row) {
    final status = row['status']?.toString();
    if (instantOf(row) || (status != 'SCHEDULED' && status != 'IN_PROGRESS'))
      return false;
    final start = atOf(row);
    if (start == null) return false;
    final end = DateTime.tryParse(row['end']?.toString() ?? '')?.toUtc();
    final now = DateTime.now().toUtc();
    return now.isAfter(start.subtract(const Duration(minutes: 5))) &&
        (end == null || now.isBefore(end));
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final colors = TelemedTheme.of(context).colorScheme;
    final theme = TelemedTheme.of(context);
    final list = visible;
    final rows = <Widget>[];
    String? lastDay;
    for (final row in list) {
      final day = dayLabel(atOf(row));
      if (day != lastDay) {
        rows.add(_dayHeader(context, day, first: lastDay == null));
        lastDay = day;
      }
      rows.add(_card(context, row));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isDoctor
              ? t('পরামর্শের অ্যাপয়েন্টমেন্ট', 'Consultation appointments')
              : t('আমার অ্যাপয়েন্টমেন্ট', 'My appointments'),
        ),
      ),
      backgroundColor: colors.surface,
      body: RefreshIndicator(
        onRefresh: () => load(quiet: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceMD,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceXXL,
          ),
          children: [
            TextField(
              controller: query,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: t(
                  'নাম, প্রাণী বা সমস্যা খুঁজুন',
                  'Search name, animal or problem',
                ),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: t('মুছুন', 'Clear'),
                        onPressed: () => setState(query.clear),
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip(context, null, t('সব', 'All')),
                  _chip(context, _ApptBucket.ongoing, t('চলমান', 'Ongoing')),
                  _chip(context, _ApptBucket.upcoming, t('আসন্ন', 'Upcoming')),
                  _chip(context, _ApptBucket.done, t('সম্পন্ন', 'Completed')),
                  _chip(
                    context,
                    _ApptBucket.cancelled,
                    t('বাতিল/ফেরত', 'Cancelled/refunded'),
                  ),
                ],
              ),
            ),
            if (widget.isDoctor) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              _summary(context),
            ],
            const SizedBox(height: TelemedTokens.spaceSM),
            if (working) const LinearProgressIndicator(minHeight: 2),
            if (error != null) _errorPanel(context, error!),
            if (loading && appointments.isEmpty) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              for (var i = 0; i < 3; i++) const _ApptSkeletonCard(),
            ],
            if (!loading && appointments.isEmpty && error == null)
              _emptyPanel(
                context,
                t('এখনও কোনো অ্যাপয়েন্টমেন্ট নেই।', 'No appointments yet.'),
                t(
                  'ডাক্তার খুঁজে অ্যাপয়েন্টমেন্ট নিলে সেটি এখানে দেখা যাবে।',
                  'An appointment you book with a doctor shows up here.',
                ),
              ),
            if (!loading && appointments.isNotEmpty && list.isEmpty)
              _emptyPanel(
                context,
                t('কিছু পাওয়া যায়নি।', 'Nothing matches.'),
                t(
                  'খোঁজা বা ফিল্টার বদলে আবার দেখুন।',
                  'Change the search or filter to see more.',
                ),
              ),
            ...rows,
            if (appointments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: TelemedTokens.spaceMD),
                child: Text(
                  t(
                    'সময় বাংলাদেশ সময় অনুযায়ী',
                    'Times are in Bangladesh time',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, _ApptBucket? value, String label) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    final selected = filter == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: TelemedTokens.spaceSM),
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) => setState(() => filter = value),
        showCheckmark: false,
        selectedColor: colors.primaryContainer,
        backgroundColor: colors.surface,
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(TelemedTokens.radiusPill),
              ),
              child: Text(
                bn('${countIn(value)}'),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.onPrimary : colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The doctor's day at a glance: what is booked today, what is live, who is waiting for an answer.
  Widget _summary(BuildContext context) {
    final today = local(DateTime.now().toUtc())!;
    final bookedToday = appointments.where((row) {
      final at = local(atOf(row));
      return at != null &&
          at.year == today.year &&
          at.month == today.month &&
          at.day == today.day;
    }).length;
    return Row(
      children: [
        _stat(
          context,
          t('আজ', 'Today'),
          bn('$bookedToday'),
          Icons.event_available_outlined,
        ),
        const SizedBox(width: TelemedTokens.spaceMD),
        _stat(
          context,
          t('চলমান', 'Ongoing'),
          bn('${countIn(_ApptBucket.ongoing)}'),
          Icons.pending_actions_outlined,
        ),
        const SizedBox(width: TelemedTokens.spaceMD),
        _stat(
          context,
          t('অপেক্ষমাণ', 'Waiting'),
          bn('${appointments.where((r) => r['status'] == 'AWAITING_DOCTOR').length}'),
          Icons.hourglass_empty,
        ),
      ],
    );
  }

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(TelemedTokens.spaceMD),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayHeader(BuildContext context, String label, {bool first = false}) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        top: first ? TelemedTokens.spaceMD : TelemedTokens.spaceLG,
        bottom: TelemedTokens.spaceSM,
      ),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceMD),
          Expanded(child: Divider(color: colors.outlineVariant, height: 1)),
        ],
      ),
    );
  }

  Widget _errorPanel(BuildContext context, String message) {
    final colors = TelemedTheme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: TelemedTokens.spaceSM),
      padding: const EdgeInsets.all(TelemedTokens.spaceMD),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),
          const SizedBox(width: TelemedTokens.spaceMD),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
          TextButton(
            onPressed: () => load(),
            child: Text(t('আবার চেষ্টা করুন', 'Retry')),
          ),
        ],
      ),
    );
  }

  Widget _emptyPanel(BuildContext context, String title, String body) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: TelemedTokens.spaceLG),
      padding: const EdgeInsets.all(TelemedTokens.spaceXL),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(
            Icons.calendar_month_outlined,
            size: 40,
            color: colors.primary,
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceXS),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, TelemedJson row) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    final (badgeBg, badgeFg) = statusPaint(colors, row['status']?.toString());
    final live = bucketOf(row) == _ApptBucket.ongoing;
    final state = row['status']?.toString();
    final species = speciesOf(row);
    final animal = animalOf(row);
    final fee = row['feeBdt']?.toString() ?? '';
    final unread = unreadOf(row);
    final answerable =
        widget.isDoctor && instantOf(row) && state == 'AWAITING_DOCTOR';
    final waitingPayment = state == 'PENDING_PAYMENT';
    return Padding(
      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceMD),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          onTap: () => openDetails(row),
          child: Container(
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
              border: Border.all(
                color: live ? colors.primary : colors.outlineVariant,
                width: live ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _avatar(context, row),
                    const SizedBox(width: TelemedTokens.spaceMD),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  nameOf(row),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: TelemedTokens.spaceSM),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(
                                    TelemedTokens.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  status(state),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              instantOf(row)
                                  ? t('জরুরি পরামর্শ', 'Instant consultation')
                                  : t('অ্যাপয়েন্টমেন্ট', 'Appointment'),
                              '${dayLabel(atOf(row))} · ${clock(atOf(row))}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          if (widget.isDoctor && problemOf(row).isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              problemOf(row),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                Row(
                  children: [
                    _speciesThumb(context, row),
                    const SizedBox(width: TelemedTokens.spaceSM),
                    Expanded(
                      child: Text(
                        [animal, species].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (fee.isNotEmpty)
                      Text(
                        '৳ ${bn(fee)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                Row(
                  children: [
                    if (answerable) ...[
                      FilledButton.icon(
                        onPressed: working
                            ? null
                            : () => answerInstant(row, video: true),
                        icon: const Icon(Icons.videocam_outlined, size: 18),
                        label: Text(t('ভিডিও কল', 'Video call')),
                      ),
                      const SizedBox(width: TelemedTokens.spaceXS),
                      IconButton(
                        tooltip: t('প্রত্যাখ্যান', 'Decline'),
                        onPressed: working ? null : () => answerInstant(row),
                        icon: const Icon(Icons.close),
                      ),
                    ] else if (waitingPayment && widget.isDoctor)
                      FilledButton.icon(
                        onPressed: working ? null : () => action(row, true),
                        icon: const Icon(Icons.verified_outlined, size: 18),
                        label: Text(t('পেমেন্ট যাচাই', 'Verify payment')),
                      )
                    else if (canJoin(row))
                      FilledButton.icon(
                        onPressed: working ? null : () => action(row, false),
                        icon: const Icon(Icons.videocam_outlined, size: 18),
                        label: Text(t('কলে যোগ দিন', 'Join call')),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: working ? null : () => openChat(row),
                        icon: const Icon(Icons.forum_outlined, size: 18),
                        label: Text(t('বার্তা', 'Message')),
                      ),
                    if (unread > 0) ...[
                      const SizedBox(width: TelemedTokens.spaceSM),
                      _unreadBadge(context, unread),
                    ],
                    const Spacer(),
                    if (!widget.isDoctor)
                      Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
                  ],
                ),
                if (widget.isDoctor) ...[
                  const SizedBox(height: TelemedTokens.spaceXS),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(
                      spacing: TelemedTokens.spaceXS,
                      children: [
                        _quick(
                          context,
                          Icons.forum_outlined,
                          t('বার্তা', 'Messages'),
                          () => openChat(row),
                        ),
                        _quick(
                          context,
                          Icons.folder_shared_outlined,
                          t('রোগীর তথ্য', 'Patient info'),
                          () => openPatientInfo(row),
                        ),
                        _quick(
                          context,
                          Icons.assignment_outlined,
                          t('প্রেসক্রিপশন', 'Prescription'),
                          () => openPrescription(row),
                        ),
                        _quick(
                          context,
                          Icons.quiz_outlined,
                          t('প্রশ্নপত্র', 'Question form'),
                          () => openQuestionnaireBuilder(row),
                        ),
                        if (state == 'IN_PROGRESS')
                          _quick(
                            context,
                            Icons.task_alt,
                            t('শেষ করুন', 'Complete'),
                            () => action(row, false, complete: true),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quick(
    BuildContext context,
    IconData icon,
    String tooltip,
    VoidCallback onPressed,
  ) => IconButton(
    tooltip: tooltip,
    onPressed: working ? null : onPressed,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 20),
  );

  Widget _unreadBadge(BuildContext context, int count) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusPill),
      ),
      child: Text(
        bn(count > 99 ? '99+' : '$count'),
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.onPrimary,
        ),
      ),
    );
  }

  /// The peer's photo, with their initial drawn instead until (or if) the picture loads.
  Widget _avatar(BuildContext context, TelemedJson row) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    final name = nameOf(row).trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final fallback = ColoredBox(
      color: colors.primaryContainer,
      child: Center(
        child: Text(
          initial,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.onPrimaryContainer,
          ),
        ),
      ),
    );
    final url = row['peerAvatarUrl']?.toString().trim() ?? '';
    return ClipOval(
      child: SizedBox(
        width: 44,
        height: 44,
        child: url.isEmpty
            ? fallback
            : Image(
                image: publicMediaImage(url),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }

  Widget _speciesThumb(BuildContext context, TelemedJson row) {
    final theme = TelemedTheme.of(context);
    final colors = theme.colorScheme;
    final provider = widget.animalArtwork?.call(
      row['intakeSpeciesCode']?.toString(),
    );
    final placeholder = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.pets_outlined,
          size: 16,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return SizedBox(
      width: 28,
      height: 28,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
        child: provider == null
            ? placeholder
            : Image(
                image: provider,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// Three placeholder cards while the first load is in flight, so the page has shape before data.
class _ApptSkeletonCard extends StatelessWidget {
  const _ApptSkeletonCard();
  @override
  Widget build(BuildContext context) {
    final colors = TelemedTheme.of(context).colorScheme;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: TelemedTokens.spaceMD),
      padding: const EdgeInsets.all(TelemedTokens.spaceLG),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(120, 12),
                const SizedBox(height: 8),
                bar(180, 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemedAppointmentDetail extends StatelessWidget {
  const _TelemedAppointmentDetail({
    required this.row,
    required this.request,
    required this.download,
    required this.english,
    required this.isDoctor,
    required this.status,
    required this.date,
    required this.action,
    required this.openChat,
    required this.openPatientInfo,
    required this.openPrescription,
    required this.openQuestionnaireBuilder,
    required this.answerInstant,
    this.onBookDoctor,
  });
  final TelemedJson row;
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english, isDoctor;
  final String Function(String?) status;
  final String Function(String?) date;
  final Future<void> Function(TelemedJson, bool, {bool video, bool complete})
  action;
  final Future<void> Function(TelemedJson) openChat;
  final Future<void> Function(TelemedJson) openPatientInfo;
  final Future<void> Function(TelemedJson) openPrescription;
  final Future<void> Function(TelemedJson) openQuestionnaireBuilder;
  final Future<void> Function(TelemedJson, {bool? video, bool chat})
  answerInstant;
  final ValueChanged<String>? onBookDoctor;
  String t(String bn, String en) => _t(english, bn, en);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final currentStatus = row['status'] as String?;
    final name = row['peerName']?.toString() ?? t('ডাক্তার', 'Doctor');
    final profileId = row['peerDoctorProfileId']?.toString();
    final subject = [row['animalName'], row['speciesName']]
        .map((v) => v?.toString().trim() ?? '')
        .where((v) => v.isNotEmpty)
        .join(' · ');
    final tappable =
        !isDoctor &&
        onBookDoctor != null &&
        profileId != null &&
        profileId.isNotEmpty;
    final header = Column(
      children: [
        CircleAvatar(
          radius: 32,
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          child: Text(name.trim().characters.firstOrNull?.toUpperCase() ?? '?'),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: Theme.of(context).textTheme.headlineSmall),
            if (tappable) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 22, color: colors.primary),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Chip(label: Text(status(currentStatus))),
      ],
    );
    final headerContent = Semantics(
      button: tappable,
      label: tappable
          ? t('$name-এর প্রোফাইল দেখুন', 'View $name profile')
          : null,
      child: tappable
          ? InkWell(
              onTap: () => onBookDoctor!(profileId),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(TelemedTokens.spaceSM),
                child: header,
              ),
            )
          : header,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(t('অ্যাপয়েন্টমেন্টের বিস্তারিত', 'Appointment details')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        children: [
          Card(
            color: colors.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusSheet),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [headerContent]),
            ),
          ),
          const SizedBox(height: 16),
          _detailRow(
            context,
            Icons.medical_services_outlined,
            t('পরামর্শের ধরন', 'Consultation type'),
            row['_instant'] == true
                ? t('জরুরি পরামর্শ', 'Instant consultation')
                : t('অ্যাপয়েন্টমেন্ট', 'Appointment'),
          ),
          _detailRow(
            context,
            Icons.schedule_outlined,
            t('সময়', 'Time'),
            date(row['start'] as String?),
          ),
          _detailRow(
            context,
            Icons.payments_outlined,
            t('ফি ও পেমেন্ট', 'Fee and payment'),
            '৳ ${row['feeBdt']?.toString() ?? t('তথ্য পাওয়া যায়নি', 'Not available')}',
          ),
          if (subject.isNotEmpty)
            _detailRow(context, Icons.pets_outlined, t('প্রাণী', 'Animal'), subject),
          if (row['problem'] is String && (row['problem'] as String).isNotEmpty)
            _detailRow(
              context,
              Icons.notes_outlined,
              t('সমস্যা', 'Problem'),
              row['problem'] as String,
            ),
          const SizedBox(height: 16),
          if (currentStatus == 'PENDING_PAYMENT')
            FilledButton(
              onPressed: () => action(row, true),
              child: Text(t('পেমেন্ট যাচাই', 'Verify payment')),
            ),
          if (isDoctor &&
              row['_instant'] == true &&
              currentStatus == 'AWAITING_DOCTOR') ...[
            FilledButton.icon(
              onPressed: () => _answer(context, video: true),
              icon: const Icon(Icons.videocam_outlined),
              label: Text(t('ভিডিও কলে উত্তর দিন', 'Answer with video')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _answer(context, video: false),
              icon: const Icon(Icons.call_outlined),
              label: Text(t('অডিও কলে উত্তর দিন', 'Answer with audio')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _answer(context, video: null, chat: true),
              icon: const Icon(Icons.forum_outlined),
              label: Text(t('শুধু বার্তায় উত্তর দিন', 'Answer in chat')),
            ),
          ],
          if (currentStatus == 'SCHEDULED' ||
              currentStatus == 'IN_PROGRESS') ...[
            FilledButton.icon(
              onPressed: () => action(row, false),
              icon: const Icon(Icons.videocam_outlined),
              label: Text(t('ভিডিও কলে যোগ দিন', 'Join video call')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => action(row, false, video: false),
              icon: const Icon(Icons.call_outlined),
              label: Text(t('অডিও কলে যোগ দিন', 'Join audio call')),
            ),
            if (currentStatus == 'IN_PROGRESS') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => openChat(row),
                icon: const Icon(Icons.forum_outlined),
                label: Text(t('বার্তা দেখুন', 'View messages')),
              ),
            ],
            if (isDoctor) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => openQuestionnaireBuilder(row),
                icon: const Icon(Icons.assignment_outlined),
                label: Text(t('প্রশ্নপত্র পাঠান', 'Send question form')),
              ),
            ],
          ],
          if ([
            'COMPLETED',
            'SETTLEMENT_ELIGIBLE',
            'SETTLED',
          ].contains(currentStatus))
            OutlinedButton.icon(
              onPressed: () => openChat(row),
              icon: const Icon(Icons.chat_outlined),
              label: Text(t('চ্যাট ইতিহাস', 'Chat history')),
            ),
          if (isDoctor) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openPatientInfo(row),
              icon: const Icon(Icons.folder_shared_outlined),
              label: Text(t('রোগীর তথ্য', 'Patient details')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openPrescription(row),
              icon: const Icon(Icons.assignment_outlined),
              label: Text(t('প্রেসক্রিপশন লিখুন', 'Write prescription')),
            ),
            if (currentStatus == 'IN_PROGRESS') ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => action(row, false, complete: true),
                icon: const Icon(Icons.task_alt),
                label: Text(t('পরামর্শ শেষ করুন', 'Complete consultation')),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// Answers from the details page: the list underneath reloads when this page closes, so the buttons
  /// hand the work back to it rather than leaving a stale detail open over a running call.
  Future<void> _answer(
    BuildContext context, {
    required bool? video,
    bool chat = false,
  }) async {
    Navigator.of(context).pop();
    await answerInstant(row, video: video, chat: chat);
  }

  Widget _detailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(value, style: Theme.of(context).textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Polls the authenticated call inbox while the app is in the foreground.
class TelemedCallMonitor extends StatefulWidget {
  const TelemedCallMonitor({
    super.key,
    required this.request,
    required this.download,
    required this.english,
    required this.child,
    this.enabled = true,
    this.userId,
    this.isDoctor = false,
    this.onBookDoctor,
    this.mediaBaseUrl,
  });
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english, enabled, isDoctor;
  final ValueChanged<String>? onBookDoctor;
  final String? userId;
  final String? mediaBaseUrl;
  final Widget child;
  @override
  State<TelemedCallMonitor> createState() => _TelemedCallMonitorState();
}

class _TelemedCallMonitorState extends State<TelemedCallMonitor>
    with WidgetsBindingObserver {
  static const ring = MethodChannel('pranidoctor/ringtone');
  Timer? timer;
  Timer? callCoverTimer;
  DateTime? lastPushAttempt;
  bool checking = false, foreground = true, showing = false;
  bool pendingPush = false;
  final Set<String> handled = {};
  bool alertShowing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TelemedPush.deepLink.addListener(handleLink);
    TelemedPush.incomingEvent.addListener(onPush);
    if (widget.enabled) unawaited(TelemedPush.start(widget.request));
    timer = Timer.periodic(const Duration(seconds: 5), (_) => check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      check();
      handleLink();
    });
  }

  void handleLink() {
    final link = TelemedPush.deepLink.value;
    if (!mounted || link == null) return;
    TelemedPush.deepLink.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(route(link));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Opens the page a tapped notification points at.
  ///
  /// Routing is deliberately independent of [TelemedCallMonitor.enabled]: that flag gates call
  /// polling for partners without a doctor profile, and a shared prescription or an appointment is
  /// still theirs to open.
  Future<void> route(TelemedLink link) async {
    switch (link.target) {
      case TelemedLinkTarget.home:
        Navigator.of(context).popUntil((r) => r.isFirst);
      case TelemedLinkTarget.inbox:
        openInbox();
      case TelemedLinkTarget.appointments:
        openAppointments(link.consultationId);
      case TelemedLinkTarget.chat:
        await openConversation(link);
      case TelemedLinkTarget.chatItem:
        await openConversation(link);
    }
  }

  Future<void> openConversation(TelemedLink link) async {
    final consultationId = link.consultationId;
    if (consultationId == null || consultationId.isEmpty) return openInbox();
    try {
      final c = await widget.request(
        'GET',
        '/api/telemed/chat/consultations/${Uri.encodeComponent(consultationId)}/conversation',
      );
      if (!mounted) return;
      final conversationId = c['id']?.toString();
      if (conversationId == null || conversationId.isEmpty) return openInbox();
      final peer = (c['peer'] as Map?)?['name']?.toString();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedChatPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            conversationId: conversationId,
            consultationId: consultationId,
            peer: peer?.isNotEmpty == true
                ? peer!
                : _t(widget.english, 'অংশগ্রহণকারী', 'Participant'),
            initialMessageId: link.messageId,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            _t(
              widget.english,
              'কথোপকথন খোলা যায়নি। ইনবক্স থেকে আবার চেষ্টা করুন।',
              'Could not open the conversation. Try again from the inbox.',
            ),
          ),
        ),
      );
      openInbox();
    }
  }

  void onPush() {
    if (!mounted || !widget.enabled) return;
    if (checking || showing) {
      pendingPush = true;
      return;
    }
    unawaited(check());
  }

  void openInbox() {
    if (!mounted || !widget.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedInbox(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            userId: widget.userId,
            isDoctor: widget.isDoctor,
            onBookDoctor: widget.onBookDoctor,
            mediaBaseUrl: widget.mediaBaseUrl,
          ),
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void openAppointments([String? focusConsultationId]) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedAppointmentsPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            isDoctor: widget.isDoctor,
            focusConsultationId: focusConsultationId,
          ),
        ),
      );
    });
  }

  Future<void> checkAlerts() async {
    if (!mounted || !foreground || alertShowing) return;
    try {
      final alerts = _rows(
        await widget.request('GET', '/api/telemed/appointments/alerts'),
        'alerts',
      );
      if (!mounted || !foreground || alerts.isEmpty) return;
      final alert = alerts.first;
      final id = alert['id'];
      if (id is! String) return;
      unawaited(TelemedPush.dismiss(id));
      alertShowing = true;
      final metadata = alert['metadata'] as Map?;
      final consultationId = metadata?['consultationId'];
      if (!TelemedCallPresence.active && metadata?['alertType'] != 'instant') {
        try {
          await ring.invokeMethod('chime');
        } catch (_) {}
      }
      if (!mounted) return;
      await widget.request('POST', '/api/telemed/appointments/alerts/$id/read');
      if (!mounted) return;
      if (!TelemedCallPresence.active &&
          widget.isDoctor &&
          metadata?['alertType'] == 'instant' &&
          consultationId is String) {
        final incoming = _rows(
          await widget.request('GET', '/api/telemed/instant/incoming'),
          'consultations',
        );
        if (!mounted) return;
        final matches = incoming.where((c) => c['id'] == consultationId);
        if (matches.isEmpty) return;
        final request = matches.first;
        String? choice;
        try {
          await sound(true);
          if (!mounted) return;
          choice = await showDialog<String>(
            context: context,
            builder: (context) =>
                InstantCallDialog(english: widget.english, request: request),
          );
        } finally {
          await sound(false);
        }
        if (!mounted || choice == null) return;
        try {
          if (choice == 'decline') {
            await widget.request(
              'POST',
              '/api/telemed/instant/consultations/$consultationId/decline',
            );
            return;
          }
          if (choice == 'chat') {
            await acceptInstantAndChat(
              context,
              request: widget.request,
              download: widget.download,
              english: widget.english,
              consultationId: consultationId,
            );
          } else {
            await acceptInstantAndCall(
              context,
              request: widget.request,
              download: widget.download,
              english: widget.english,
              consultationId: consultationId,
              video: choice == 'video',
            );
          }
        } catch (e) {
          if (mounted)
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(
                  friendlyTelemedError(e, widget.english) ??
                      _t(
                        widget.english,
                        'কল শুরু করা যায়নি। টেলিমেডিসিনে অনুরোধ যাচাই করুন।',
                        'Could not start the call. Check the request in telemedicine.',
                      ),
                ),
              ),
            );
        }
        return;
      }
      if (TelemedCallPresence.active) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              (alert['metadata'] as Map?)?['alertType'] == 'instant'
                  ? _t(
                      widget.english,
                      'জরুরি পরামর্শের অনুরোধ',
                      'Urgent consultation request',
                    )
                  : _t(
                      widget.english,
                      'পরামর্শের সময় হয়েছে',
                      'Appointment time has arrived',
                    ),
            ),
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              (alert['metadata'] as Map?)?['alertType'] == 'instant'
                  ? _t(
                      widget.english,
                      'জরুরি পরামর্শের অনুরোধ',
                      'Urgent consultation request',
                    )
                  : _t(
                      widget.english,
                      'পরামর্শের সময় হয়েছে',
                      'Appointment time has arrived',
                    ),
            ),
            content: Text(
              _t(
                widget.english,
                'টেলিমেডিসিন বা অ্যাপয়েন্টমেন্ট থেকে বিস্তারিত দেখুন।',
                'Open telemedicine or appointments for details.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(_t(widget.english, 'ঠিক আছে', 'OK')),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      // Unread alerts are retried on the next poll.
    } finally {
      alertShowing = false;
    }
  }

  @override
  void didUpdateWidget(covariant TelemedCallMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        unawaited(TelemedPush.start(widget.request));
        // A link tapped while signed out waited for this: the dashboard is only built once the user
        // is authenticated.
        WidgetsBinding.instance.addPostFrameCallback((_) => handleLink());
      } else {
        unawaited(TelemedPush.stop());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) unawaited(sound(false));
    if (foreground) check();
  }

  Future<void> sound(bool play) async {
    try {
      await ring.invokeMethod(play ? 'play' : 'stop');
    } on MissingPluginException {
    } on PlatformException {}
  }

  Future<void> clearLock() async {
    try {
      await ring.invokeMethod('clearLock');
    } catch (_) {}
  }

  Future<void> check() async {
    if (!mounted ||
        !widget.enabled ||
        (!foreground && !TelemedPush.callWakeActive) ||
        checking ||
        showing)
      return;
    checking = true;
    try {
      unawaited(checkAlerts());
      if (lastPushAttempt == null ||
          DateTime.now().difference(lastPushAttempt!) >
              const Duration(seconds: 30)) {
        lastPushAttempt = DateTime.now();
        unawaited(TelemedPush.start(widget.request));
      }
      final calls = _rows(
        await widget.request('GET', '/api/telemed/calls/incoming'),
        'calls',
      );
      if (!mounted || (!foreground && !TelemedPush.callWakeActive)) return;
      final fresh = calls
          .where((c) => c['id'] is String && !handled.contains(c['id']))
          .toList();
      if (fresh.isEmpty) {
        if (TelemedPush.callWakeActive) {
          TelemedPush.finishCallWake();
          unawaited(clearLock());
        }
        return;
      }
      final call = fresh.first;
      final id = call['id'] as String;
      unawaited(TelemedPush.dismiss(id));
      handled.add(id);
      showing = true;
      TelemedPush.finishCallWake();
      unawaited(sound(true));
      var dialogOpen = true;
      final answerFuture = showDialog<bool>(
        context: context,
        barrierDismissible: false,
        barrierColor: Theme.of(context).colorScheme.surface,
        builder: (context) => IncomingCallScreen(
          call: call,
          request: widget.request,
          english: widget.english,
        ),
      );
      // Keep the native privacy cover in place until the opaque dialog is painted.
      callCoverTimer?.cancel();
      callCoverTimer = Timer(const Duration(milliseconds: 350), () async {
        if (!mounted || !dialogOpen) return;
        try {
          await ring.invokeMethod('callUiReady');
        } catch (_) {}
      });
      final answer = await answerFuture;
      dialogOpen = false;
      callCoverTimer?.cancel();
      TelemedPush.finishCallWake();
      unawaited(clearLock());
      await sound(false);
      if (!mounted) return;
      if (answer != null) {
        await widget.request('POST', '/api/telemed/calls/$id/respond', {
          'accept': answer,
        });
        if (answer && mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TelemedCallPage(
                request: widget.request,
                download: widget.download,
                english: widget.english,
                callId: id,
                video: call['mode'] == 'VIDEO',
                accepted: true,
              ),
            ),
          );
        }
      }
    } catch (_) {
      // A later poll retries network errors. Expired calls are reconciled by the server.
    } finally {
      checking = false;
      showing = false;
      if (!alertShowing) unawaited(sound(false));
      if (pendingPush && mounted) {
        pendingPush = false;
        unawaited(check());
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    callCoverTimer?.cancel();
    TelemedPush.deepLink.removeListener(handleLink);
    TelemedPush.incomingEvent.removeListener(onPush);
    unawaited(TelemedPush.stop());
    WidgetsBinding.instance.removeObserver(this);
    unawaited(sound(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Offers a call mode for an already paid instant consultation.
class InstantCallDialog extends StatefulWidget {
  const InstantCallDialog({super.key, required this.english, this.request});
  final bool english;
  final TelemedJson? request;
  @override
  State<InstantCallDialog> createState() => _InstantCallDialogState();
}

class _InstantCallDialogState extends State<InstantCallDialog> {
  Timer? timer;
  bool get english => widget.english;
  TelemedJson? get request => widget.request;

  @override
  void initState() {
    super.initState();
    final deadline = DateTime.tryParse(request?['respondBy']?.toString() ?? '');
    if (deadline != null) {
      final remaining = deadline.difference(DateTime.now());
      timer = Timer(remaining.isNegative ? Duration.zero : remaining, () {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    String t(String bn, String en) => _t(english, bn, en);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TelemedTokens.spaceXL),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: const Icon(Icons.notifications_active_outlined),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t(
                        'জরুরি পরামর্শের অনুরোধ',
                        'Urgent consultation request',
                      ),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              if (request?['respondBy'] is String) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.tertiaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: TelemedResponseCountdown(
                        deadline: DateTime.tryParse(
                          request!['respondBy'] as String,
                        ),
                        english: english,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                t(
                  'পেমেন্ট যাচাই হয়েছে। গ্রহণ করলে চ্যাট শুরু হবে।',
                  'Payment verified. Accept to start chatting.',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: colors.primaryContainer,
                            foregroundColor: colors.onPrimaryContainer,
                            child: Text(
                              ((request?['peerName']?.toString() ??
                                              t('গ্রাহক', 'Customer'))
                                          .trim()
                                          .characters
                                          .firstOrNull ??
                                      '?')
                                  .toUpperCase(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              request?['peerName']?.toString() ??
                                  t('গ্রাহক', 'Customer'),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      if ((request?['intakeAnimalType']?.toString() ?? '')
                              .isNotEmpty ||
                          (request?['intakeProblem']?.toString() ?? '')
                              .isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if ((request?['intakeAnimalType']?.toString() ?? '')
                                .isNotEmpty)
                              Chip(
                                avatar: const Icon(
                                  Icons.pets_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  request!['intakeAnimalType'].toString(),
                                ),
                              ),
                            if ((request?['intakeProblem']?.toString() ?? '')
                                .isNotEmpty)
                              Chip(
                                avatar: const Icon(
                                  Icons.notes_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  request!['intakeProblem'].toString(),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, 'chat'),
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(t('গ্রহণ ও চ্যাট শুরু', 'Accept and open chat')),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(t('পরে', 'Later')),
                  ),
                  if (request != null)
                    TextButton(
                      onPressed: () => Navigator.pop(context, 'decline'),
                      child: Text(t('প্রত্যাখ্যান', 'Decline')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TelemedResponseCountdown extends StatefulWidget {
  const TelemedResponseCountdown({
    super.key,
    required this.deadline,
    required this.english,
  });
  final DateTime? deadline;
  final bool english;
  @override
  State<TelemedResponseCountdown> createState() =>
      _TelemedResponseCountdownState();
}

class _TelemedResponseCountdownState extends State<TelemedResponseCountdown> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = (widget.deadline?.difference(DateTime.now()).inSeconds ?? 0)
        .clamp(0, 86400);
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Text(
      _t(widget.english, 'অবশিষ্ট সময় $time', 'Time remaining $time'),
      style: Theme.of(context).textTheme.labelLarge,
    );
  }
}

class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({
    required this.call,
    required this.request,
    required this.english,
  });
  final TelemedJson call;
  final TelemedRequest request;
  final bool english;
  @override
  State<IncomingCallScreen> createState() => IncomingCallScreenState();
}

class IncomingCallScreenState extends State<IncomingCallScreen> {
  Timer? timer;
  bool checking = false;
  bool unlocking = false;
  String? unlockError;

  Future<void> accept() async {
    if (unlocking) return;
    setState(() {
      unlocking = true;
      unlockError = null;
    });
    bool unlocked = true;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        unlocked =
            await const MethodChannel('pranidoctor/ringtone')
                .invokeMethod<bool>('unlockForCall') ??
            false;
      } catch (_) {
        unlocked = false;
      }
    }
    if (!mounted) return;
    if (unlocked) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        unlocking = false;
        unlockError = _t(
          widget.english,
          'কল গ্রহণ করতে ফোন আনলক করুন।',
          'Unlock your phone to accept the call.',
        );
      });
    }
  }

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => check());
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    try {
      final call = await widget.request(
        'GET',
        "/api/telemed/calls/${widget.call['id']}",
      );
      if (mounted &&
          call['status'] != 'RINGING' &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      // Retry while the call remains visible.
    } finally {
      checking = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TelemedTheme(child: Builder(builder: _buildTelemedContent));

  Widget _buildTelemedContent(BuildContext context) {
    final s = TelemedTheme.of(context).colorScheme;
    final name =
        (widget.call['peer'] as Map?)?['name']?.toString() ??
        _t(widget.english, 'অংশগ্রহণকারী', 'Participant');
    final video = widget.call['mode'] == 'VIDEO';
    final initial =
        name
            .replaceFirst(RegExp(r'^(ডা\.|Dr\.)\s*', caseSensitive: false), '')
            .characters
            .firstOrNull ??
        '?';
    Widget action(
      String label,
      IconData icon,
      Color color,
      VoidCallback? tap,
    ) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filled(
          tooltip: label,
          onPressed: tap,
          style: IconButton.styleFrom(
            backgroundColor: color,
            foregroundColor: s.onPrimary,
            minimumSize: const Size.square(72),
          ),
          icon: Icon(icon, size: 28),
        ),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(color: s.onPrimary)),
      ],
    );
    return Dialog.fullscreen(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [s.primary, s.onPrimaryContainer],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    max(24, c.maxHeight * .16),
                    24,
                    40,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        children: [
                          Text(
                            video
                                ? _t(
                                    widget.english,
                                    'ইনকামিং ভিডিও কল',
                                    'Incoming video call',
                                  )
                                : _t(
                                    widget.english,
                                    'ইনকামিং অডিও কল',
                                    'Incoming audio call',
                                  ),
                            style: TextStyle(color: s.onPrimary),
                          ),
                          const SizedBox(height: 18),
                          CircleAvatar(
                            radius: 60,
                            backgroundColor: s.primary,
                            foregroundColor: s.onPrimary,
                            child: Text(
                              initial,
                              style: const TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: TelemedTheme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: s.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          if (widget.call['animalName'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                widget.call['animalName'].toString(),
                                style: TextStyle(color: s.onPrimary),
                              ),
                            ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(
                              TelemedTokens.spaceMD,
                            ),
                            decoration: BoxDecoration(
                              color: s.onPrimary.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(
                                TelemedTokens.radiusControl,
                              ),
                            ),
                            child: Text(
                              video
                                  ? _t(
                                      widget.english,
                                      'ক্যামেরা ও মাইক চালু হবে। কল অ্যাপের ভেতরেই হচ্ছে, আপনার নম্বর দেখা যাবে না।',
                                      'Your camera and microphone will turn on. Your number is not shown.',
                                    )
                                  : _t(
                                      widget.english,
                                      'কল অ্যাপের ভেতরেই হচ্ছে, আপনার নম্বর দেখা যাবে না।',
                                      'The call stays in the app. Your number is not shown.',
                                    ),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: s.onPrimary),
                            ),
                          ),
                          if (unlockError != null)
                            Text(
                              unlockError!,
                              style: TextStyle(color: s.onPrimary),
                            ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          action(
                            _t(widget.english, 'প্রত্যাখ্যান', 'Decline'),
                            Icons.close,
                            s.error,
                            unlocking
                                ? null
                                : () => Navigator.pop(context, false),
                          ),
                          action(
                            _t(widget.english, 'ধরুন', 'Accept'),
                            video ? Icons.videocam_outlined : Icons.call,
                            s.primary,
                            unlocking ? null : accept,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TelemedInbox extends StatefulWidget {
  const TelemedInbox({
    super.key,
    required this.request,
    required this.download,
    required this.english,
    this.userId,
    this.isDoctor = false,
    this.onBookDoctor,
    this.mediaBaseUrl,
    this.onNavigate,
  });
  final String? userId;
  final String? mediaBaseUrl;
  final ValueChanged<int>? onNavigate;
  final bool isDoctor;
  final ValueChanged<String>? onBookDoctor;
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english;
  @override
  State<TelemedInbox> createState() => _TelemedInboxState();
}

class _TelemedInboxState extends State<TelemedInbox> {
  List<TelemedJson> rows = [], threads = [];
  bool directFailed = false;
  bool loading = true, failed = false;
  bool loadingMore = false, moreFailed = false;
  String? nextCursor;
  String query = '', filter = 'all';
  bool searching = false;
  String t(String bn, String en) => _t(widget.english, bn, en);
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await widget.request('GET', '/api/telemed/chat/sessions');
      List<TelemedJson> legacy = [];
      try {
        final inbox = await widget.request('GET', '/api/telemed/chat/inbox');
        legacy = _rows(inbox, 'conversations')
            .where(
              (r) =>
                  r['consultationStatus'] == null &&
                  !r['consultationId'].toString().startsWith('dm_'),
            )
            .toList();
      } catch (_) {}
      List<TelemedJson> direct = [];
      bool directError = false;
      try {
        direct = _rows(
          await widget.request('GET', '/api/telemed/direct/threads'),
          'threads',
        );
      } catch (_) {
        directError = true;
      }
      if (mounted)
        setState(() {
          final sessions = _rows(data, 'sessions');
          final ids = sessions.map((s) => s['consultationId']).toSet();
          rows = [
            ...sessions,
            ...legacy.where((r) => !ids.contains(r['consultationId'])),
          ];
          rows.sort((a, b) => _inboxDate(b).compareTo(_inboxDate(a)));
          nextCursor = data['nextCursor'] as String?;
          moreFailed = false;
          threads = direct;
          directFailed = directError;
          failed = false;
          loading = false;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          failed = true;
          loading = false;
        });
    }
  }

  Future<void> loadMore() async {
    final cursor = nextCursor;
    if (cursor == null || loadingMore) return;
    setState(() {
      loadingMore = true;
      moreFailed = false;
    });
    try {
      final data = await widget.request(
        'GET',
        '/api/telemed/chat/sessions?cursor=${Uri.encodeQueryComponent(cursor)}',
      );
      if (!mounted) return;
      setState(() {
        final ids = rows.map((r) => r['consultationId']).toSet();
        rows.addAll(
          _rows(data, 'sessions').where((r) => ids.add(r['consultationId'])),
        );
        rows.sort((a, b) => _inboxDate(b).compareTo(_inboxDate(a)));
        nextCursor = data['nextCursor'] as String?;
      });
    } catch (_) {
      if (mounted) setState(() => moreFailed = true);
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  Future<void> newRequest() async {
    final controller = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('নতুন কথোপকথন', 'New conversation')),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: t('অন্যজনের অ্যাকাউন্ট আইডি', 'Recipient account ID'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(t('অনুরোধ পাঠান', 'Send request')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (id == null || id.isEmpty || !mounted) return;
    try {
      await widget.request('POST', '/api/telemed/direct/requests', {
        'userId': id,
      });
      await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('অনুরোধ পাঠানো যায়নি।', 'Could not send request.')),
          ),
        );
    }
  }

  Future<void> respond(TelemedJson thread, bool accept) async {
    try {
      await widget.request(
        'POST',
        "/api/telemed/direct/threads/${thread['id']}/respond",
        {'accept': accept},
      );
      await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('অনুরোধ বদলানো যায়নি।', 'Could not update request.'),
            ),
          ),
        );
    }
  }

  Future<void> openThread(TelemedJson thread) async {
    try {
      final c = await widget.request(
        'GET',
        "/api/telemed/chat/consultations/${thread['id']}/conversation",
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedChatPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            conversationId: c['id'] as String,
            consultationId: thread['id'] as String,
            peer:
                thread['peerName']?.toString() ??
                t('অংশগ্রহণকারী', 'Participant'),
          ),
        ),
      );
      if (mounted) await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('কথোপকথন খোলা যায়নি।', 'Could not open conversation.'),
            ),
          ),
        );
    }
  }

  DateTime _inboxDate(TelemedJson row) =>
      DateTime.tryParse(
        (row['lastMessage'] as Map?)?['createdAt']?.toString() ??
            row['sessionDate']?.toString() ??
            '',
      ) ??
      DateTime.fromMillisecondsSinceEpoch(0);

  String dateLabel(TelemedJson row) {
    final date = _inboxDate(row).toLocal();
    if (date.year < 2000) return '';
    return '${date.day}/${date.month}/${date.year}';
  }

  String statusLabel(Object? status) => switch (status) {
    'IN_PROGRESS' => t('চলমান', 'Active'),
    'SCHEDULED' => t('নির্ধারিত', 'Scheduled'),
    'COMPLETED' ||
    'SETTLEMENT_ELIGIBLE' ||
    'SETTLED' => t('সম্পন্ন', 'Completed'),
    _ => t('কথোপকথন', 'Conversation'),
  };

  Future<void> openSession(TelemedJson row) async {
    try {
      await openConsultationChat(
        context,
        request: widget.request,
        download: widget.download,
        english: widget.english,
        consultationId: row['consultationId'] as String,
        onBookDoctor: widget.onBookDoctor,
        doctorProfileId: row['peerDoctorProfileId']?.toString(),
      );
      if (mounted) await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'সেশন খোলা যায়নি। আবার চেষ্টা করুন।',
                'Could not open the session. Please retry.',
              ),
            ),
          ),
        );
    }
  }

  String relativeDate(TelemedJson row) {
    final d = _inboxDate(row).toLocal();
    if (d.year < 2000) return '';
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days <= 0) return t('এইমাত্র', 'Today');
    if (days == 1) return t('গতকাল', 'Yesterday');
    return t('$days দিন আগে', '$days days ago');
  }

  Widget sessionCard(TelemedJson row) {
    final s = TelemedTheme.of(context).colorScheme;
    final name =
        row['peerName']?.toString() ?? t('অংশগ্রহণকারী', 'Participant');
    final unread = (row['unread'] as num? ?? 0).toInt();
    final last = row['lastMessage'] as Map?;
    final status = row['consultationStatus'];
    final type = last?['type'];
    String preview =
        last?['text']?.toString() ?? t('এখনও বার্তা নেই', 'No messages yet');
    if (type == 'CALL') preview = _callLabel(preview, widget.english);
    if (type == 'IMAGE') preview = t('ছবি পাঠানো হয়েছে', 'Image sent');
    if (type == 'VIDEO') preview = t('ভিডিও পাঠানো হয়েছে', 'Video sent');
    if (type == 'FILE') preview = t('ফাইল পাঠানো হয়েছে', 'File sent');
    if (type == 'RX') {
      Object? version;
      try {
        version = (jsonDecode(preview) as Map)['version'];
      } catch (_) {}
      preview = t('প্রেসক্রিপশন পাঠানো হয়েছে', 'Prescription sent');
      if (version != null)
        preview = t(
          'প্রেসক্রিপশন (সংস্করণ $version) পাঠানো হয়েছে',
          'Prescription (version $version) sent',
        );
    }
    if (type == 'FORM')
      preview = t('প্রশ্নপত্র: উত্তর দিন', 'Question form: answer questions');
    final completed = [
      'COMPLETED',
      'SETTLEMENT_ELIGIBLE',
      'SETTLED',
    ].contains(status);
    return InkWell(
      onTap: () => openSession(row),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: s.primaryContainer,
              foregroundColor: s.onPrimaryContainer,
              child: Text(
                name
                        .replaceFirst(
                          RegExp(r'^(ডা\.|Dr\.)\s*', caseSensitive: false),
                          '',
                        )
                        .characters
                        .firstOrNull ??
                    '?',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TelemedTheme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TelemedTheme.of(context).textTheme.bodySmall
                        ?.copyWith(color: s.onSurfaceVariant),
                  ),
                  if (completed || type == 'FORM' || type == 'CALL')
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        completed
                            ? t('সম্পন্ন', 'Completed')
                            : type == 'FORM'
                            ? t('উত্তর বাকি', 'Answer pending')
                            : t('কল', 'Call'),
                        style: TelemedTheme.of(context).textTheme.labelSmall
                            ?.copyWith(color: s.primary),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  relativeDate(row),
                  style: TelemedTheme.of(context).textTheme.labelSmall
                      ?.copyWith(color: s.onSurfaceVariant),
                ),
                if (unread > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Badge(
                      backgroundColor: s.primaryContainer,
                      textColor: s.onPrimaryContainer,
                      label: Text('$unread'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      TelemedTheme(child: Builder(builder: _buildTelemedContent));

  Widget _buildTelemedContent(BuildContext context) {
    final s = TelemedTheme.of(context).colorScheme;
    final visible = rows.where((r) {
      final status = r['consultationStatus'];
      final matches = (r['peerName']?.toString() ?? '').toLowerCase().contains(
        query.toLowerCase(),
      );
      return matches &&
          (filter == 'all' ||
              (filter == 'active' &&
                  ['IN_PROGRESS', 'SCHEDULED'].contains(status)) ||
              (filter == 'completed' &&
                  [
                    'COMPLETED',
                    'SETTLEMENT_ELIGIBLE',
                    'SETTLED',
                  ].contains(status)));
    }).toList();
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(t('বার্তা', 'Messages')),
        actions: [
          IconButton(
            tooltip: t('খুঁজুন', 'Search'),
            onPressed: () => setState(() {
              searching = !searching;
              if (!searching) query = '';
            }),
            icon: Icon(searching ? Icons.close : Icons.search),
          ),
          if (widget.isDoctor)
            IconButton(
              tooltip: t('নতুন সরাসরি অনুরোধ', 'New direct request'),
              onPressed: newRequest,
              icon: const Icon(Icons.person_add_outlined),
            ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : failed
          ? Center(
              child: TextButton(
                onPressed: load,
                child: Text(t('আবার চেষ্টা করুন', 'Retry')),
              ),
            )
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (searching)
                    Padding(
                      padding: const EdgeInsets.all(TelemedTokens.spaceMD),
                      child: TextField(
                        autofocus: true,
                        onChanged: (v) => setState(() => query = v.trim()),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: t('নাম দিয়ে খুঁজুন', 'Search by name'),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final e in {
                          'all': t('সব', 'All'),
                          'active': t('চলমান', 'Active'),
                          'completed': t('সম্পন্ন', 'Completed'),
                        }.entries)
                          ChoiceChip(
                            showCheckmark: false,
                            label: Text(e.value),
                            selected: filter == e.key,
                            onSelected: (_) => setState(() => filter = e.key),
                          ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: s.outlineVariant),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(TelemedTokens.spaceXL),
                      child: Text(
                        t('কোনো সেশন পাওয়া যায়নি।', 'No matching sessions.'),
                      ),
                    ),
                  for (final row in visible) ...[
                    sessionCard(row),
                    Divider(height: 1, color: s.outlineVariant),
                  ],
                  if (nextCursor != null)
                    TextButton(
                      onPressed: loadingMore ? null : loadMore,
                      child: Text(
                        moreFailed
                            ? t('আবার চেষ্টা করুন', 'Retry')
                            : t('আরও দেখুন', 'Load older sessions'),
                      ),
                    ),
                  if (filter == 'all' && query.isEmpty) ...[
                    if (directFailed)
                      TextButton(
                        onPressed: load,
                        child: Text(
                          t(
                            'সরাসরি বার্তা আবার আনুন',
                            'Retry direct conversations',
                          ),
                        ),
                      ),
                    for (final thread in threads)
                      ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(
                          thread['peerName']?.toString() ??
                              thread['peerUserId'].toString(),
                        ),
                        subtitle: thread['status'] == 'PENDING'
                            ? Text(t('অনুরোধ অপেক্ষায়', 'Request pending'))
                            : null,
                        onTap: thread['status'] == 'ACCEPTED'
                            ? () => openThread(thread)
                            : null,
                        trailing:
                            thread['status'] == 'PENDING' &&
                                thread['incoming'] == true
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: () => respond(thread, false),
                                    icon: const Icon(Icons.close),
                                  ),
                                  IconButton(
                                    onPressed: () => respond(thread, true),
                                    icon: const Icon(Icons.check),
                                  ),
                                ],
                              )
                            : null,
                      ),
                  ],
                  if (widget.userId != null && widget.isDoctor)
                    TextButton.icon(
                      onPressed: () => Clipboard.setData(
                        ClipboardData(text: widget.userId!),
                      ),
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(t('অ্যাকাউন্ট আইডি কপি', 'Copy account ID')),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: widget.onNavigate == null
          ? null
          : NavigationBar(
              indicatorColor: s.surface,
              selectedIndex: 2,
              onDestinationSelected: widget.onNavigate,
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  label: t('হোম', 'Home'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.videocam_outlined),
                  label: t('টেলিমেডিসিন', 'Telemedicine'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.forum_outlined),
                  label: t('বার্তা', 'Messages'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.person_outline),
                  label: t('প্রোফাইল', 'Profile'),
                ),
              ],
            ),
    );
  }
}

class _ChatSystemBanner extends StatelessWidget {
  const _ChatSystemBanner({
    required this.english,
    required this.message,
    required this.onDismiss,
  });
  final bool english;
  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: colors.tertiary.withValues(alpha: .35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.phone_disabled_outlined,
            color: colors.onTertiaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  english ? 'Line busy' : 'লাইন ব্যস্ত',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.onTertiaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onTertiaryContainer,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: english ? 'Dismiss' : 'বন্ধ করুন',
            onPressed: onDismiss,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class TelemedChatPage extends StatefulWidget {
  const TelemedChatPage({
    super.key,
    required this.request,
    required this.download,
    required this.english,
    required this.conversationId,
    required this.consultationId,
    required this.peer,
    this.animalName,
    this.onBookDoctor,
    this.doctorProfileId,
    this.callActive,
    this.callVideo,
    this.onReturnToCall,
    this.enablePolling = true,
    this.initialMessageId,
  });
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english;
  final String conversationId, consultationId, peer;
  final String? animalName;

  /// Set when the page was opened from a notification about one message: a question form or a
  /// prescription is opened on top as soon as the conversation has loaded.
  final String? initialMessageId;
  final String? doctorProfileId;
  final ValueChanged<String>? onBookDoctor;
  final ValueListenable<bool>? callActive;
  final ValueListenable<lk.VideoTrack?>? callVideo;
  final VoidCallback? onReturnToCall;
  final bool enablePolling;
  @override
  State<TelemedChatPage> createState() => _TelemedChatPageState();
}

class _TelemedChatPageState extends State<TelemedChatPage> {
  final input = TextEditingController();
  TelemedJson? replyTo;
  String? pendingMessageId, pendingFingerprint;
  List<TelemedJson> messages = [];
  Timer? timer;
  bool loading = true, failed = false, busy = false, fetching = false;
  bool? canMessage;
  bool callsConfigured = false;
  bool isDoctor = false, loadingOlder = false;
  String? status;
  String? chatFeedback;
  String? reviewStatus;
  String? latestRxId;
  int? latestRxVersion;
  DateTime? closesAt;
  bool reviewChecked = false;
  bool focusedInitialMessage = false;
  int peerRead = 0;
  DateTime? lastAccess;
  Map<String, List<TelemedJson>> reactions = {};
  Map<String, int> draftCounts = {};
  final Map<String, TelemedJson> formStates = {};
  final Map<String, Future<Uint8List>> imageBytes = {};
  int last = 0;
  String t(String bn, String en) => _t(widget.english, bn, en);
  String get path => '/api/telemed/chat/conversations/${widget.conversationId}';
  @override
  void initState() {
    super.initState();
    load();
    loadAccess();
    if (widget.enablePolling) {
      timer = Timer.periodic(const Duration(seconds: 4), (_) => load());
    }
  }

  Future<void> loadAccess() async {
    lastAccess = DateTime.now();
    try {
      final c = await widget.request(
        'GET',
        '/api/telemed/chat/consultations/${widget.consultationId}/conversation',
      );
      final peerId = (c['peer'] as Map?)?['userId'];
      final reads = c['readUpTo'] as Map?;
      if (mounted)
        setState(() {
          canMessage = c['canMessage'] == true;
          peerUserId = peerId?.toString();
          callsConfigured = c['callsConfigured'] != false;
          isDoctor =
              c['isDoctor'] == true && !widget.consultationId.startsWith('dm_');
          status = c['status']?.toString();
          peerRead = (reads?[peerId] as num? ?? 0).toInt();
        });
      if (isDoctor && messages.isNotEmpty) unawaited(refreshDraftCounts());
      if (mounted &&
          !isDoctor &&
          !reviewChecked &&
          ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status) &&
          !widget.consultationId.startsWith('dm_')) {
        try {
          final result = await widget.request(
            'GET',
            '/api/telemed/chat/consultations/${widget.consultationId}/review',
          );
          if (mounted)
            setState(() {
              reviewStatus = (result['review'] as Map?)?['status']?.toString();
              reviewChecked = true;
            });
        } catch (_) {}
      }
      if (mounted &&
          ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status) &&
          !widget.consultationId.startsWith('dm_')) {
        try {
          final state = await widget.request(
            'GET',
            '/api/telemed/service/${widget.consultationId}/state',
          );
          final rx = state['latestPrescription'] as Map?;
          if (mounted)
            setState(() {
              closesAt = DateTime.tryParse(state['closesAt']?.toString() ?? '');
              latestRxId = rx?['id']?.toString();
              latestRxVersion = (rx?['version'] as num?)?.toInt();
            });
        } catch (_) {}
      }
    } catch (_) {
      // Keep the composer unavailable until access is confirmed.
      if (mounted) setState(() => canMessage = null);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> refreshDraftCounts() async {
    if (isDoctor) {
      for (final message in messages.where((m) => m['type'] == 'FORM')) {
        try {
          final payload = jsonDecode(message['text'].toString()) as Map;
          final id = payload['questionnaireId']?.toString();
          if (id == null || formStates[id]?['status'] == 'ANSWERED') continue;
          final state = await widget.request(
            'GET',
            '/api/telemed/questionnaires/$id',
          );
          if (mounted) setState(() => formStates[id] = state);
        } catch (_) {}
      }
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final counts = <String, int>{};
      for (final message in messages.where((m) => m['type'] == 'FORM')) {
        final payload = jsonDecode(message['text']?.toString() ?? '{}');
        final id = payload is Map
            ? payload['questionnaireId']?.toString()
            : null;
        if (id == null) continue;
        final raw = prefs.getString('telemed_qdraft_$id');
        final draft = raw == null ? null : jsonDecode(raw);
        if (draft is Map) counts[id] = draft.length;
      }
      if (mounted) setState(() => draftCounts = counts);
    } catch (_) {
      // Draft progress is optional; opening the form remains available.
    }
  }

  void openRx(String id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelemedPrescriptionView(
          request: widget.request,
          english: widget.english,
          id: id,
          onContactDoctor: isDoctor || canMessage != true
              ? null
              : () {
                  Navigator.of(context).pop();
                  if (mounted)
                    setState(
                      () => input.text = t(
                        'প্রেসক্রিপশন সম্পর্কে জানতে চাই। ',
                        'I have a question about the prescription. ',
                      ),
                    );
                },
        ),
      ),
    );
  }

  void openRxMessage(TelemedJson message) {
    try {
      final payload = jsonDecode(message['text']?.toString() ?? '{}');
      final id = payload is Map ? payload['prescriptionId']?.toString() : null;
      if (id != null) openRx(id);
    } catch (_) {}
  }

  Future<void> openForm(TelemedJson message) async {
    String? id;
    try {
      final payload = jsonDecode(message['text']?.toString() ?? '{}');
      if (payload is Map) id = payload['questionnaireId']?.toString();
    } catch (_) {}
    if (id == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelemedQuestionnaireAnswerPage(
          request: widget.request,
          english: widget.english,
          questionnaireId: id!,
          consultationId: widget.consultationId,
          grouped: true,
          senderName: widget.peer,
        ),
      ),
    );
    if (mounted) await refreshDraftCounts();
  }

  /// Opens the form or prescription the notification was about, once, after the conversation has
  /// loaded. A plain message has nothing to open on top of the conversation it already shows.
  void focusInitialMessage() {
    final id = widget.initialMessageId;
    if (id == null || id.isEmpty || focusedInitialMessage || !mounted) return;
    final match = messages.where((m) => m['id']?.toString() == id);
    if (match.isEmpty) return;
    final message = match.first;
    final type = message['type']?.toString();
    focusedInitialMessage = true;
    if (type != 'FORM' && type != 'RX') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (type == 'FORM') {
        unawaited(openForm(message));
      } else {
        openRxMessage(message);
      }
    });
  }

  Future<void> load() async {
    if (fetching) return;
    fetching = true;
    if (lastAccess != null &&
        DateTime.now().difference(lastAccess!) > const Duration(seconds: 15)) {
      unawaited(loadAccess());
    }
    try {
      final data = await widget.request(
        'GET',
        '$path/messages?${last == 0 ? 'before=0' : 'after=$last'}',
      );
      final incoming = _rows(data, 'messages');
      if (!mounted) return;
      setState(() {
        if (incoming.isNotEmpty) {
          messages.addAll(
            incoming.where((m) => (m['seq'] as num).toInt() > last),
          );
          last = (messages.last['seq'] as num).toInt();
        }
        failed = false;
        loading = false;
      });
      unawaited(refreshDraftCounts());
      if (incoming.isNotEmpty) {
        await widget.request('POST', '$path/read', {'upToSeq': last});
      }
      focusInitialMessage();
      try {
        final r = await widget.request('GET', '$path/reactions');
        if (mounted)
          setState(
            () => reactions = {
              for (final item in _rows(r, 'reactions'))
                item['messageId'].toString(): _rows(item, 'items'),
            },
          );
      } catch (_) {}
    } catch (_) {
      if (mounted)
        setState(() {
          failed = true;
          loading = false;
        });
    } finally {
      fetching = false;
    }
  }

  Future<void> loadOlder() async {
    if (loadingOlder || messages.isEmpty) return;
    final before = (messages.first['seq'] as num).toInt();
    if (before <= 1) return;
    setState(() => loadingOlder = true);
    try {
      final data = await widget.request('GET', '$path/messages?before=$before');
      final older = _rows(data, 'messages');
      if (mounted)
        setState(
          () => messages.insertAll(
            0,
            older.where((m) => (m['seq'] as num) < before),
          ),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('পুরোনো বার্তা আনা যায়নি।', 'Could not load older messages.'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => loadingOlder = false);
    }
  }

  Future<void> messageActions(TelemedJson message, [Offset? position]) async {
    final size = MediaQuery.sizeOf(context);
    final point = position ?? Offset(size.width * .55, size.height * .42);
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        point.dx,
        point.dy,
        size.width - point.dx,
        size.height - point.dy,
      ),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
      ),
      color: TelemedTheme.of(context).colorScheme.surface,
      items: [
        if (!['CALL', 'RX', 'FORM'].contains(message['type'])) ...[
          PopupMenuItem<String>(
            enabled: false,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (emoji, icon) in [
                  ('👍', Icons.thumb_up_outlined),
                  ('❤️', Icons.favorite_outline),
                  ('😮', Icons.sentiment_very_satisfied_outlined),
                  ('😢', Icons.sentiment_dissatisfied_outlined),
                  ('🙏', Icons.volunteer_activism_outlined),
                ])
                  InkWell(
                    onTap: () => Navigator.pop(context, emoji),
                    child: Icon(icon, size: 20),
                  ),
              ],
            ),
          ),
          if (canMessage == true)
            PopupMenuItem(
              value: 'reply',
              child: Row(
                children: [
                  const Icon(Icons.reply),
                  const SizedBox(width: 12),
                  Text(t('উত্তর দিন', 'Reply')),
                ],
              ),
            ),
          PopupMenuItem(
            value: '👍',
            child: Row(
              children: [
                const Icon(Icons.thumb_up_outlined),
                const SizedBox(width: 12),
                Text(t('লাইক', 'Like')),
              ],
            ),
          ),
        ],
        if (message['type'] == 'TEXT')
          PopupMenuItem(
            value: 'copy',
            child: Row(
              children: [
                const Icon(Icons.copy_outlined),
                const SizedBox(width: 12),
                Text(t('কপি করুন', 'Copy')),
              ],
            ),
          ),
        if (message['type'] == 'FORM')
          PopupMenuItem(
            value: 'open_form',
            child: Text(t('প্রশ্নপত্র খুলুন', 'Open question form')),
          ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'reply') {
      setState(() => replyTo = message);
      return;
    }
    if (action == 'copy') {
      await Clipboard.setData(
        ClipboardData(text: message['text']?.toString() ?? ''),
      );
      return;
    }
    if (action == 'open_form') {
      await openForm(message);
      return;
    }
    try {
      await widget.request(
        'PUT',
        '/api/telemed/chat/messages/${message['id']}/reaction',
        {'emoji': action},
      );
      await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('প্রতিক্রিয়া দেওয়া যায়নি।', 'Could not add reaction.'),
            ),
          ),
        );
    }
  }

  Future<void> followUp(String kind) async {
    final review = kind == 'review';
    var draft = review
        ? t(
            'আপনার অভিজ্ঞতা সম্পর্কে একটি রিভিউ দিলে উপকার হবে।',
            'Please share a review of your experience.',
          )
        : t(
            'আপনার প্রাণীর বর্তমান অবস্থা জানালে উপকার হবে।',
            'Please let me know how your animal is doing.',
          );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          review
              ? t('রিভিউ চাইুন', 'Request a review')
              : t('ফলো-আপ বার্তা', 'Send a follow-up'),
        ),
        content: TextFormField(
          initialValue: draft,
          maxLines: 4,
          maxLength: 2000,
          onChanged: (v) => draft = v,
          decoration: InputDecoration(labelText: t('বার্তা', 'Message')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (draft.trim().isNotEmpty) Navigator.pop(context, draft.trim());
            },
            child: Text(t('পাঠান', 'Send')),
          ),
        ],
      ),
    );
    if (mounted && result != null) await send({'type': 'TEXT', 'text': result});
  }

  Future<void> giveFeedback() async {
    final result = await Navigator.of(context).push<(int, String)>(
      MaterialPageRoute(
        builder: (route) => TelemedReviewScreen(
          english: widget.english,
          doctor: widget.peer,
          animal: widget.animalName ?? '',
          version: latestRxVersion,
          onPrescription: latestRxId == null ? null : () => openRx(latestRxId!),
          onSubmit: (value) => Navigator.pop(route, value),
        ),
      ),
    );
    if (!mounted || result == null) return;
    try {
      setState(() => busy = true);
      final response = await widget.request(
        'POST',
        '/api/telemed/chat/consultations/${widget.consultationId}/review',
        {'rating': result.$1, 'comment': result.$2},
      );
      if (!mounted) return;
      setState(
        () => reviewStatus =
            (response['review'] as Map?)?['status']?.toString() ?? 'PENDING',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'রিভিউ জমা হয়েছে। যাচাইয়ের অপেক্ষায় আছে।',
              'Review submitted for moderation.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'রিভিউ জমা দেওয়া যায়নি। আবার চেষ্টা করুন।',
                'Could not submit review. Please retry.',
              ),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget messageBubble(TelemedJson m, ColorScheme scheme) {
    final mine = m['mine'] == true;
    final type = m['type'];
    final time = DateTime.tryParse(m['createdAt']?.toString() ?? '')?.toLocal();
    final items = reactions[m['id']];
    final label = switch (type) {
      'CALL' => _callLabel(m['text'], widget.english),
      'RX' => t('প্রেসক্রিপশন', 'Prescription'),
      'FORM' => t('প্রশ্নপত্র', 'Question form'),
      _ => t('সংযুক্তি খুলুন', 'Open attachment'),
    };
    Map<String, dynamic>? formPayload;
    if (type == 'FORM') {
      try {
        final decoded = jsonDecode(m['text']?.toString() ?? '');
        if (decoded is Map) formPayload = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.sizeOf(context).width * (type == 'FORM' ? .92 : .78),
        ),
        child: GestureDetector(
          onTapUp: (d) => type == 'RX'
              ? openRxMessage(m)
              : type == 'CALL'
              ? null
              : messageActions(m, d.globalPosition),
          onLongPressStart: (d) {
            if (type != 'RX' && type != 'CALL')
              messageActions(m, d.globalPosition);
          },
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine && type == 'TEXT' ? scheme.primary : scheme.surface,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(mine ? 18 : 4),
                bottomRight: Radius.circular(mine ? 4 : 18),
              ),
              border: mine ? null : Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m['replyTo'] is Map)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      (m['replyTo'] as Map)['text']?.toString() ??
                          t('সংযুক্তি', 'Attachment'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TelemedTheme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (type == 'TEXT')
                  Text(
                    m['text']?.toString() ?? '',
                    style: TextStyle(
                      color: mine ? scheme.onPrimary : scheme.onSurface,
                      height: 1.5,
                    ),
                  )
                else if (type == 'RX')
                  Builder(
                    builder: (_) {
                      Map? payload;
                      try {
                        payload =
                            jsonDecode(m['text']?.toString() ?? '{}') as Map;
                      } catch (_) {}
                      final version = payload?['version'];
                      final days = payload?['followUpDays'];
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.assignment_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t(
                                    'প্রেসক্রিপশন · সংস্করণ ${version ?? 1}',
                                    'Prescription · Version ${version ?? 1}',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (days != null)
                                  Text(
                                    t(
                                      'ফলো-আপ $days দিন পর',
                                      'Follow up in $days days',
                                    ),
                                    style: TelemedTheme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right),
                        ],
                      );
                    },
                  )
                else if (type == 'FORM')
                  _questionnaireCard(
                    m,
                    scheme,
                    title: formPayload?['title']?.toString() ?? label,
                    count: (formPayload?['count'] as num?)?.toInt(),
                    note: formPayload?['note']?.toString(),
                  )
                else if (m['attachmentId'] != null)
                  if (type == 'IMAGE')
                    FutureBuilder<Uint8List>(
                      future: imageBytes.putIfAbsent(
                        m['attachmentId'].toString(),
                        () => widget.download(
                          '/api/telemed/chat/attachments/${m['attachmentId']}',
                        ),
                      ),
                      builder: (context, snapshot) => snapshot.hasData
                          ? Image.memory(
                              snapshot.data!,
                              width: 170,
                              height: 100,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            )
                          : Container(
                              width: 170,
                              height: 100,
                              color: scheme.secondaryContainer,
                              child: Icon(
                                Icons.image_outlined,
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                    )
                  else
                    TextButton.icon(
                      onPressed: () => openAttachment(m),
                      icon: Icon(
                        type == 'IMAGE'
                            ? Icons.image_outlined
                            : type == 'VIDEO'
                            ? Icons.videocam_outlined
                            : Icons.attach_file,
                      ),
                      label: Text(label),
                    )
                else
                  Text(
                    label,
                    style: TelemedTheme.of(context).textTheme.labelLarge,
                  ),
                if (items != null && items.isNotEmpty)
                  Wrap(
                    children: [
                      for (final item in items)
                        TextButton(
                          onPressed: () => messageActions(m),
                          child: Text('${item['emoji']} ${item['count']}'),
                        ),
                    ],
                  ),
                if (time != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                        style: TelemedTheme.of(context).textTheme.labelSmall
                            ?.copyWith(
                              color: mine && type == 'TEXT'
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                      ),
                      if (mine && (m['seq'] as num? ?? 0) <= peerRead)
                        Icon(Icons.done_all, size: 16, color: scheme.primary),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _questionnaireCard(
    TelemedJson message,
    ColorScheme scheme, {
    required String title,
    int? count,
    String? note,
  }) {
    String? id;
    try {
      final payload = jsonDecode(message['text']?.toString() ?? '{}');
      if (payload is Map) id = payload['questionnaireId']?.toString();
    } catch (_) {}
    final formState = formStates[id];
    final answered = isDoctor
        ? ((formState?['answers'] as Map?)?.length ?? 0)
        : (draftCounts[id] ?? 0).clamp(0, count ?? 0);
    if (isDoctor && formState?['status'] == 'ANSWERED') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check, color: scheme.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  t(
                    'উত্তর দিয়েছেন · $answered/${count ?? answered}',
                    'Answered · $answered/${count ?? answered}',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: () => openForm(message),
            child: Text(t('উত্তর দেখুন', 'View answers')),
          ),
        ],
      );
    }
    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: scheme.tertiary, width: 4)),
      ),
      padding: const EdgeInsets.only(left: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.checklist_outlined, color: scheme.tertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t('প্রশ্নপত্র · $title', 'Question form · $title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (count != null) ...[
            const SizedBox(height: 4),
            Text(
              t(
                '$countটি প্রশ্ন · প্রায় ২ মিনিট',
                '$count questions · about 2 minutes',
              ),
              style: TelemedTheme.of(context).textTheme.bodySmall,
            ),
          ],
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(note, style: TelemedTheme.of(context).textTheme.bodyMedium),
          ],
          if (count != null && count > 0 && answered > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: answered / count),
            const SizedBox(height: 4),
            Text(
              t(
                '$answeredটি উত্তর সংরক্ষিত · বাকি ${count - answered}টি',
                '$answered saved · ${count - answered} remaining',
              ),
              style: TelemedTheme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => openForm(message),
              child: Text(
                answered > 0
                    ? t('উত্তর চালিয়ে যান', 'Continue answering')
                    : t('প্রশ্নপত্র খুলুন', 'Open question form'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> send(TelemedJson body) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final fingerprint = jsonEncode([body, replyTo?['id']]);
      if (pendingFingerprint != fingerprint) {
        pendingFingerprint = fingerprint;
        pendingMessageId = _id();
      }
      await widget.request('POST', '$path/messages', {
        ...body,
        'clientMsgId': pendingMessageId,
        if (replyTo != null) 'replyToId': replyTo!['id'],
      });
      pendingMessageId = pendingFingerprint = null;
      if (body['type'] == 'TEXT' && body['text'] == input.text.trim())
        input.clear();
      if (mounted) setState(() => replyTo = null);
      await load();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'পাঠানো যায়নি। আবার চেষ্টা করুন।',
                'Could not send. Please retry.',
              ),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> attach() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'mp4', 'pdf'],
        withData: true,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final mime = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'mp4': 'video/mp4',
        'pdf': 'application/pdf',
      }[file.extension?.toLowerCase()];
      final bytes = file.bytes;
      if (mime == null ||
          bytes == null ||
          bytes.isEmpty ||
          bytes.length > 7 * 1024 * 1024)
        throw const FormatException();
      setState(() => busy = true);
      final uploaded = await widget.request('POST', '$path/attachments', {
        'fileName': file.name,
        'mimeType': mime,
        'dataBase64': base64Encode(bytes),
      });
      if (!mounted) return;
      setState(() => busy = false);
      await send({'type': uploaded['type'], 'attachmentId': uploaded['id']});
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'ফাইল পাঠানো যায়নি। সর্বোচ্চ ৭ মেগাবাইট।',
                'Could not send file. Maximum 7 MB.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> openAttachment(TelemedJson message) async {
    try {
      final bytes = await widget.download(
        '/api/telemed/chat/attachments/${message['attachmentId']}',
      );
      if (!mounted) return;
      if (message['type'] == 'IMAGE') {
        await showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Image.memory(bytes, fit: BoxFit.contain)),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('বন্ধ', 'Close')),
                ),
              ],
            ),
          ),
        );
      } else {
        await FilePicker.platform.saveFile(
          fileName: message['type'] == 'VIDEO' ? 'video.mp4' : 'document.pdf',
          bytes: bytes,
        );
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('ফাইল খোলা যায়নি।', 'Could not open file.')),
          ),
        );
    }
  }

  Future<void> call(bool video) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final c = await widget.request(
        'POST',
        '/api/telemed/consultations/${widget.consultationId}/calls',
        {'mode': video ? 'VIDEO' : 'AUDIO'},
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedCallPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            callId: c['id'] as String,
            video: video,
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        setState(() {
          chatFeedback =
              friendlyTelemedError(e, widget.english) ??
              t('কল শুরু করা যায়নি।', 'Could not start call.');
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> doctorTool(int index) async {
    if (index == 0) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedQuestionnaireBuilderPage(
            request: widget.request,
            english: widget.english,
            consultationId: widget.consultationId,
            patientName: widget.peer,
          ),
        ),
      );
    } else if (index == 1) {
      final action = await Navigator.of(context).push<int>(
        MaterialPageRoute(
          builder: (route) => TelemedPatientSummaryPage(
            request: widget.request,
            english: widget.english,
            consultationId: widget.consultationId,
            onMoreQuestions: () => Navigator.pop(route, 0),
            onPrescription: () => Navigator.pop(route, 2),
          ),
        ),
      );
      if (mounted && action != null) await doctorTool(action);
    } else if (index == 2) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelemedPrescriptionPage(
            request: widget.request,
            english: widget.english,
            consultationId: widget.consultationId,
          ),
        ),
      );
    } else if (index == 3) {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => TelemedCompleteSheet(
          request: widget.request,
          english: widget.english,
          consultationId: widget.consultationId,
        ),
      );
    }
    if (mounted) {
      load();
      loadAccess();
    }
  }

  String? peerUserId;

  Future<void> showSessionOptions(ColorScheme scheme, bool feedback) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.consultationId.startsWith('dm_'))
                ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text(
                    t(
                      'সব প্রেসক্রিপশন ও সংস্করণ',
                      'All prescriptions and versions',
                    ),
                  ),
                  onTap: () => Navigator.pop(sheet, 'rx'),
                ),
              ListTile(
                leading: const Icon(Icons.perm_media_outlined),
                title: Text(t('ছবি, ভিডিও ও ফাইল', 'Photos, videos and files')),
                subtitle: Text(
                  t(
                    'এই চ্যাটের ${messages.where((m) => m['attachmentId'] != null).length}টি ফাইল',
                    '${messages.where((m) => m['attachmentId'] != null).length} files in this chat',
                  ),
                ),
                onTap: () => Navigator.pop(sheet, 'files'),
              ),
              if (peerUserId != null) ...[
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.notifications_off_outlined),
                  title: Text(t('নোটিফিকেশন বন্ধ রাখুন', 'Mute notifications')),
                  subtitle: Text(
                    t(
                      'শব্দ ও পুশ বন্ধ থাকবে, বার্তা আসবে',
                      'Messages arrive without sound or push alerts',
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in [
                      (1440, t('২৪ ঘণ্টা', '24 hours')),
                      (10080, t('৭ দিন', '7 days')),
                      (0, t('সবসময়', 'Always')),
                    ])
                      ActionChip(
                        label: Text(entry.$2),
                        onPressed: () =>
                            Navigator.pop(sheet, 'mute:${entry.$1}'),
                      ),
                  ],
                ),
                const Divider(),
                ListTile(
                  leading: Icon(Icons.block, color: scheme.error),
                  title: Text(
                    t('ব্লক করুন', 'Block'),
                    style: TextStyle(color: scheme.error),
                  ),
                  subtitle: Text(
                    t(
                      'নতুন বার্তা ও কলের সতর্কতা বন্ধ হবে',
                      'Stop new message and call alerts',
                    ),
                  ),
                  onTap: () => Navigator.pop(sheet, 'block'),
                ),
              ],
              if (feedback)
                ListTile(
                  leading: const Icon(Icons.rate_review_outlined),
                  title: Text(t('সেশনের মতামত', 'Session feedback')),
                  onTap: () => Navigator.pop(sheet, 'feedback'),
                ),
              if (isDoctor && canMessage == true) ...[
                ListTile(
                  title: Text(t('ফলো-আপ নক', 'Send a follow-up')),
                  onTap: () => Navigator.pop(sheet, 'followup'),
                ),
                ListTile(
                  title: Text(t('রিভিউ চান', 'Request a review')),
                  onTap: () => Navigator.pop(sheet, 'review'),
                ),
              ],
              ListTile(
                leading: const Icon(Icons.refresh),
                title: Text(t('চ্যাট রিফ্রেশ করুন', 'Refresh chat')),
                onTap: () => Navigator.pop(sheet, 'refresh'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'feedback') {
      giveFeedback();
      return;
    }
    if (action == 'refresh') {
      load();
      loadAccess();
      return;
    }
    if (action == 'followup' || action == 'review') {
      followUp(action);
      return;
    }
    if (action == 'rx') {
      try {
        final data = await widget.request(
          'GET',
          '/api/telemed/service/${widget.consultationId}/prescriptions',
        );
        if (!mounted) return;
        final rows = _rows(data, 'items');
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (sheet) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final rx in rows)
                  ListTile(
                    title: Text(
                      t('সংস্করণ ${rx['version']}', 'Version ${rx['version']}'),
                    ),
                    onTap: () {
                      Navigator.pop(sheet);
                      if (rx['id'] != null) openRx(rx['id'].toString());
                    },
                  ),
                if (rows.isEmpty)
                  ListTile(
                    title: Text(
                      t('কোনো প্রেসক্রিপশন নেই', 'No prescriptions yet'),
                    ),
                  ),
              ],
            ),
          ),
        );
      } catch (_) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(t('আনা যায়নি', 'Could not load prescriptions')),
            ),
          );
      }
      return;
    }
    if (action == 'files') {
      final files = messages.where((m) => m['attachmentId'] != null).toList();
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final file in files)
                ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(
                    file['fileName']?.toString() ?? t('সংযুক্তি', 'Attachment'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    openAttachment(file);
                  },
                ),
              if (files.isEmpty)
                ListTile(title: Text(t('কোনো ফাইল নেই', 'No files yet'))),
            ],
          ),
        ),
      );
      return;
    }
    if (peerUserId == null) return;
    if (action == 'block') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(t('ব্লক করবেন?', 'Block this person?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('বাতিল', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('ব্লক করুন', 'Block')),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    try {
      await widget.request(
        'POST',
        '/api/telemed/chat/peers/$peerUserId/${action == 'block' ? 'block' : 'mute'}',
        action.startsWith('mute:')
            ? {'durationMinutes': int.parse(action.substring(5))}
            : {},
      );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('সেটিং সংরক্ষিত হয়েছে', 'Setting saved'))),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('সংরক্ষণ করা যায়নি', 'Could not save setting')),
          ),
        );
    }
  }

  String _chatStatusLabel(ColorScheme scheme) {
    if (canMessage == false &&
        ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status))
      return t('চ্যাট বন্ধ', 'Chat closed');
    if (status == 'IN_PROGRESS') return t('সেবা চলছে', 'Service in progress');
    if (['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status)) {
      return t('সেবা সম্পন্ন', 'Service completed');
    }
    return t('পরামর্শ চ্যাট', 'Consultation chat');
  }

  Widget _chatHeader(
    ColorScheme scheme,
    bool compact,
    bool inCall,
    bool feedback,
  ) {
    final remaining = closesAt?.difference(DateTime.now());
    final remainingText = remaining == null || remaining.isNegative
        ? null
        : t(
            'চ্যাট ${remaining.inHours} ঘণ্টা ${remaining.inMinutes % 60} মিনিট পরে বন্ধ হবে',
            'Chat closes in ${remaining.inHours}h ${remaining.inMinutes % 60}m',
          );
    return Material(
      color: scheme.surface,
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              children: [
                IconButton(
                  tooltip: t('পিছনে', 'Back'),
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back),
                ),
                CircleAvatar(
                  radius: 19,
                  backgroundColor: scheme.secondaryContainer,
                  foregroundColor: scheme.onSecondaryContainer,
                  child: Text(widget.peer.characters.firstOrNull ?? '?'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.peer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TelemedTheme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        isDoctor && (widget.animalName?.isNotEmpty ?? false)
                            ? widget.animalName!
                            : _chatStatusLabel(scheme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TelemedTheme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                if (!compact && callsConfigured && status == 'IN_PROGRESS') ...[
                  IconButton(
                    tooltip: t('ভিডিও কল', 'Video call'),
                    onPressed: busy || inCall ? null : () => call(true),
                    icon: const Icon(Icons.videocam_outlined),
                  ),
                  IconButton(
                    tooltip: t('অডিও কল', 'Audio call'),
                    onPressed: busy || inCall ? null : () => call(false),
                    icon: const Icon(Icons.call_outlined),
                  ),
                ],
                IconButton(
                  tooltip: t('সেশনের বিকল্প', 'Session options'),
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => showSessionOptions(scheme, feedback),
                ),
              ],
            ),
          ),
          if (isDoctor && status == 'IN_PROGRESS')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  for (final (i, item) in [
                    (
                      Icons.checklist_outlined,
                      t('প্রশ্নপত্র', 'Questionnaire'),
                    ),
                    (Icons.pets_outlined, t('রোগীর তথ্য', 'Patient info')),
                    (
                      Icons.assignment_outlined,
                      t('প্রেসক্রিপশন', 'Prescription'),
                    ),
                    (Icons.check, t('সেবা সম্পন্ন', 'Complete service')),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    ActionChip(
                      avatar: Icon(item.$1, size: 16),
                      label: Text(item.$2),
                      onPressed: () => doctorTool(i),
                    ),
                  ],
                ],
              ),
            )
          else if (canMessage == false &&
              ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status))
            Container(
              width: double.infinity,
              color: scheme.tertiaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 18,
                    color: scheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t(
                        'এই চ্যাট এখন শুধু পড়া যাবে',
                        'This chat is now read only',
                      ),
                      style: TextStyle(color: scheme.onTertiaryContainer),
                    ),
                  ),
                ],
              ),
            )
          else if ([
            'COMPLETED',
            'SETTLEMENT_ELIGIBLE',
            'SETTLED',
          ].contains(status)) ...[
            Container(
              width: double.infinity,
              color: scheme.secondaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 16,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      remainingText == null
                          ? t('সেবা সম্পন্ন', 'Service completed')
                          : t(
                              'সেবা সম্পন্ন · $remainingText',
                              'Service completed · $remainingText',
                            ),
                      style: TextStyle(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (latestRxId != null)
              InkWell(
                onTap: () => openRx(latestRxId!),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t(
                            'সর্বশেষ প্রেসক্রিপশন · সংস্করণ $latestRxVersion',
                            'Latest prescription · Version $latestRxVersion',
                          ),
                          style: TelemedTheme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
          ],
          if (status == 'IN_PROGRESS' && !isDoctor)
            Container(
              width: double.infinity,
              color: scheme.secondaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 16,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t('সেবা চলছে', 'Service in progress'),
                    style: TextStyle(
                      color: scheme.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget messageWithDate(int index, ColorScheme scheme) {
    final message = messages[index];
    DateTime? dateOf(TelemedJson m) =>
        DateTime.tryParse(m['createdAt']?.toString() ?? '')?.toLocal();
    bool sameDay(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    final date = dateOf(message);
    final previous = index > 0 ? dateOf(messages[index - 1]) : null;
    final showDate =
        date != null && (previous == null || !sameDay(date, previous));
    return Column(
      children: [
        if (showDate)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Chip(
              label: Text(
                sameDay(date, DateTime.now())
                    ? t('আজ', 'Today')
                    : sameDay(
                        date,
                        DateTime.now().subtract(const Duration(days: 1)),
                      )
                    ? t('গতকাল', 'Yesterday')
                    : '${date.day}/${date.month}/${date.year}',
              ),
              visualDensity: VisualDensity.compact,
            ),
          ),
        if (message['type'] == 'CALL')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Chip(
              avatar: const Icon(Icons.videocam_outlined, size: 16),
              label: Text(_callLabel(message['text'], widget.english)),
            ),
          )
        else
          messageBubble(message, scheme),
        if (index == messages.length - 1 &&
            canMessage == false &&
            ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status))
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              Chip(
                avatar: const Icon(Icons.check, size: 16),
                label: Text(
                  t(
                    'ডাক্তার সেবা সম্পন্ন করেছেন',
                    'Doctor completed the service',
                  ),
                ),
              ),
              Chip(
                avatar: const Icon(Icons.lock_outline, size: 16),
                label: Text(t('চ্যাট বন্ধ হয়েছে', 'Chat closed')),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      TelemedTheme(child: Builder(builder: _buildTelemedContent));

  Widget _buildTelemedContent(BuildContext context) {
    final scheme = TelemedTheme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    final feedback =
        !isDoctor &&
        !widget.consultationId.startsWith('dm_') &&
        reviewChecked &&
        reviewStatus == null &&
        ['COMPLETED', 'SETTLEMENT_ELIGIBLE', 'SETTLED'].contains(status);
    return ValueListenableBuilder<bool>(
      valueListenable: widget.callActive ?? const _NoCall(),
      builder: (context, inCall, _) => Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _chatHeader(scheme, compact, inCall, feedback),
                  if (chatFeedback != null)
                    _ChatSystemBanner(
                      english: widget.english,
                      message: chatFeedback!,
                      onDismiss: () => setState(() => chatFeedback = null),
                    ),
                  if (inCall)
                    Material(
                      color: scheme.primaryContainer,
                      child: InkWell(
                        onTap: widget.onReturnToCall,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: max(
                              16.0,
                              (MediaQuery.sizeOf(context).width - 640) / 2,
                            ),
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.call,
                                color: scheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  t(
                                    'কল চলছে · কলে ফিরুন',
                                    'Call in progress · Return to call',
                                  ),
                                  style: TextStyle(
                                    color: scheme.onPrimaryContainer,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: scheme.onPrimaryContainer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : failed && messages.isEmpty
                        ? Center(
                            child: TextButton(
                              onPressed: load,
                              child: Text(t('আবার চেষ্টা করুন', 'Retry')),
                            ),
                          )
                        : messages.isEmpty
                        ? Center(
                            child: Text(
                              t('একটি বার্তা পাঠান', 'Send a message'),
                            ),
                          )
                        : Align(
                            alignment: Alignment.topCenter,
                            child: ListView.builder(
                              shrinkWrap: true,
                              reverse: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              itemCount:
                                  messages.length +
                                  ((messages.first['seq'] as num) > 1 ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == messages.length)
                                  return Center(
                                    child: TextButton.icon(
                                      onPressed: loadingOlder
                                          ? null
                                          : loadOlder,
                                      icon: const Icon(Icons.history),
                                      label: Text(
                                        t(
                                          'আগের বার্তা দেখুন',
                                          'Load older messages',
                                        ),
                                      ),
                                    ),
                                  );
                                return messageWithDate(
                                  messages.length - 1 - index,
                                  scheme,
                                );
                              },
                            ),
                          ),
                  ),
                  if (replyTo != null)
                    ListTile(
                      title: Text(t('উত্তর দিচ্ছেন', 'Replying to')),
                      subtitle: Text(
                        replyTo!['text']?.toString() ??
                            t('সংযুক্তি', 'Attachment'),
                        maxLines: 2,
                      ),
                      trailing: IconButton(
                        tooltip: t('বাতিল', 'Cancel'),
                        onPressed: () => setState(() => replyTo = null),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  if (canMessage != true)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.lock_outline, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    canMessage == null
                                        ? t(
                                            'চ্যাটের অনুমতি যাচাই হচ্ছে।',
                                            'Checking chat access.',
                                          )
                                        : t(
                                            'নতুন প্রশ্ন বা সমস্যা বাড়লে নতুন ফলো-আপ নিন।',
                                            'Book a follow-up for new questions or worsening symptoms.',
                                          ),
                                  ),
                                ),
                                if (canMessage == null)
                                  IconButton(
                                    onPressed: loadAccess,
                                    icon: const Icon(Icons.refresh),
                                  ),
                              ],
                            ),
                            if (canMessage == false &&
                                widget.onBookDoctor != null &&
                                widget.doctorProfileId != null &&
                                !isDoctor) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: () => widget.onBookDoctor!(
                                    widget.doctorProfileId!,
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: Text(
                                    t(
                                      'ফলো-আপ পরামর্শ নিন',
                                      'Book a follow-up consultation',
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.all(TelemedTokens.spaceSM),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: t('ফাইল সংযুক্ত করুন', 'Attach file'),
                            onPressed: busy ? null : attach,
                            icon: const Icon(Icons.attach_file),
                          ),
                          Expanded(
                            child: TextField(
                              controller: input,
                              maxLength: 2000,
                              minLines: 1,
                              maxLines: 4,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: t('বার্তা লিখুন', 'Write a message'),
                              ),
                            ),
                          ),
                          IconButton.filled(
                            tooltip: t('পাঠান', 'Send'),
                            onPressed: busy
                                ? null
                                : () {
                                    final text = input.text.trim();
                                    if (text.isNotEmpty)
                                      send({'type': 'TEXT', 'text': text});
                                  },
                            icon: const Icon(Icons.send),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (inCall && widget.callVideo != null)
                Positioned.fill(
                  child: ValueListenableBuilder<lk.VideoTrack?>(
                    valueListenable: widget.callVideo!,
                    builder: (context, track, _) => track == null
                        ? const SizedBox.shrink()
                        : _FloatingCallPreview(
                            track: track,
                            onTap: widget.onReturnToCall,
                            label: t('কলে ফিরুন', 'Return to call'),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingCallPreview extends StatefulWidget {
  const _FloatingCallPreview({
    required this.track,
    required this.onTap,
    required this.label,
  });
  final lk.VideoTrack track;
  final VoidCallback? onTap;
  final String label;

  @override
  State<_FloatingCallPreview> createState() => _FloatingCallPreviewState();
}

class _FloatingCallPreviewState extends State<_FloatingCallPreview> {
  Offset position = const Offset(1, 1);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const width = 96.0, height = 136.0, margin = 12.0;
      final dx = (constraints.maxWidth - width - margin * 2).clamp(
        0.0,
        double.infinity,
      );
      final dy = (constraints.maxHeight - height - 88 - margin * 2).clamp(
        0.0,
        double.infinity,
      );
      if (constraints.maxHeight < height + 100) return const SizedBox.shrink();
      return Stack(
        children: [
          Positioned(
            left: margin + position.dx * dx,
            top: margin + position.dy * dy,
            width: width,
            height: height,
            child: Semantics(
              button: true,
              label: widget.label,
              child: GestureDetector(
                onTap: widget.onTap,
                onPanUpdate: (details) => setState(() {
                  position = Offset(
                    (position.dx + details.delta.dx / (dx == 0 ? 1 : dx)).clamp(
                      0.0,
                      1.0,
                    ),
                    (position.dy + details.delta.dy / (dy == 0 ? 1 : dy)).clamp(
                      0.0,
                      1.0,
                    ),
                  );
                }),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                  child: IgnorePointer(
                    child: lk.VideoTrackRenderer(
                      widget.track,
                      fit: lk.VideoViewFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _NoCall implements ValueListenable<bool> {
  const _NoCall();
  @override
  bool get value => false;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class TelemedCallPage extends StatefulWidget {
  const TelemedCallPage({
    super.key,
    required this.request,
    required this.download,
    required this.english,
    required this.callId,
    required this.video,
    this.accepted = false,
  });
  final TelemedRequest request;
  final TelemedDownload download;
  final bool english, video, accepted;
  final String callId;
  @override
  State<TelemedCallPage> createState() => _TelemedCallPageState();
}

class _TelemedCallPageState extends State<TelemedCallPage> {
  late final room = lk.Room();
  bool roomCreated = false;
  Timer? timer;
  bool connected = false,
      connecting = false,
      checking = false,
      mic = true,
      camera = false,
      front = true,
      speaker = false,
      changing = false,
      finishing = false;
  String? error;
  String? peerName, peerAvatar, consultationId;
  DateTime? startedAt;
  int? remainingSeconds;
  ValueNotifier<bool>? chatCallActive;
  ValueNotifier<lk.VideoTrack?>? chatVideo;
  Future<void>? disconnecting;
  bool minimized = false, openingChat = false;
  String t(String bn, String en) => _t(widget.english, bn, en);

  lk.VideoTrack? videoTrack(lk.Participant<lk.TrackPublication>? participant) {
    if (participant == null) return null;
    final tracks = participant.videoTrackPublications.where(
      (p) => !p.muted && p.track is lk.VideoTrack,
    );
    final track = tracks.isEmpty ? null : tracks.first.track;
    return track is lk.VideoTrack ? track : null;
  }

  lk.VideoTrack? get remoteTrack {
    if (!connected || !roomCreated) return null;
    return room.remoteParticipants.isEmpty
        ? null
        : videoTrack(room.remoteParticipants.values.first);
  }

  Future<void> stopMedia() {
    if (!roomCreated) return Future<void>.value();
    return disconnecting ??= room.disconnect().catchError((Object _) {});
  }

  Future<void> disconnectSafely() async {
    try {
      await room.disconnect();
    } catch (_) {
      // The room may already be closed while a connection is being cancelled.
    }
  }

  String get path => '/api/telemed/calls/${widget.callId}';
  Future<Map<dynamic, dynamic>> mediaPermissions({required bool video}) async {
    try {
      return await const MethodChannel('pranidoctor/call_permissions')
              .invokeMapMethod<dynamic, dynamic>('request', {'video': video}) ??
          {};
    } on MissingPluginException {
      // Platforms without this channel use the media SDK's permission flow.
      return {'microphone': true, 'camera': true};
    }
  }

  @override
  void initState() {
    super.initState();
    TelemedCallPresence.enter();
    if (widget.accepted) {
      unawaited(connect());
      unawaited(poll());
    } else {
      poll();
    }
    timer = Timer.periodic(const Duration(seconds: 15), (_) => poll());
  }

  void changed() {
    if (!mounted) return;
    if (chatVideo != null) chatVideo!.value = remoteTrack;
    setState(() {
      if (connected &&
          !finishing &&
          room.connectionState == lk.ConnectionState.disconnected) {
        connected = false;
        error = t(
          'কলের সংযোগ বিচ্ছিন্ন হয়েছে। আবার চেষ্টা করুন।',
          'Call disconnected. Try reconnecting.',
        );
      }
    });
  }

  Future<void> poll() async {
    if (checking || finishing) return;
    checking = true;
    try {
      final c = await widget.request('GET', path);
      if (!mounted || finishing) return;
      final name = (c['peer'] as Map?)?['name']?.toString().trim();
      final avatar = (c['peer'] as Map?)?['avatarUrl']?.toString();
      final id = c['consultationId']?.toString();
      final at = DateTime.tryParse(c['activeAt']?.toString() ?? '');
      if ((name != null && name.isNotEmpty && name != peerName) ||
          avatar != peerAvatar ||
          (id != null && id != consultationId) ||
          (at != null && at != startedAt)) {
        setState(() {
          if (name != null && name.isNotEmpty) peerName = name;
          peerAvatar = avatar;
          consultationId = id ?? consultationId;
          startedAt = at ?? startedAt;
          remainingSeconds = at == null
              ? remainingSeconds
              : (900 - DateTime.now().difference(at).inSeconds).clamp(0, 900);
        });
      }
      final status = c['status'];
      if (status == 'MAX_DURATION' || remainingSeconds == 0) {
        await closeFromRemote();
        return;
      }
      if (status == 'ACCEPTED' || status == 'ACTIVE') {
        if (!connected && !connecting && error == null) await connect();
      } else if (status != 'RINGING') {
        await closeFromRemote();
      }
    } catch (_) {
      if (mounted && !connected)
        setState(
          () => error = t(
            'সংযোগ যাচাই করা যাচ্ছে না।',
            'Unable to check call status.',
          ),
        );
    } finally {
      checking = false;
    }
  }

  Future<void> connect() async {
    if (connecting || connected || finishing) return;
    setState(() {
      connecting = true;
      error = null;
    });
    try {
      final permissions = await mediaPermissions(video: widget.video);
      if (!mounted || finishing) return;
      if (permissions['microphone'] != true) {
        setState(
          () => error = t(
            'কলের জন্য মাইকের অনুমতি দিন।',
            'Allow microphone access to join the call.',
          ),
        );
        return;
      }
      final token = await widget.request('POST', '$path/token');
      if (!mounted || finishing) return;
      if (!roomCreated) {
        roomCreated = true;
        room.addListener(changed);
      }
      await room.connect(token['url'] as String, token['token'] as String);
      if (!mounted || finishing) {
        await disconnectSafely();
        return;
      }
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (!mounted || finishing) {
        await disconnectSafely();
        return;
      }
      bool cameraEnabled = false;
      if (widget.video && permissions['camera'] == true) {
        try {
          await room.localParticipant?.setCameraEnabled(
            true,
            cameraCaptureOptions: const lk.CameraCaptureOptions(
              cameraPosition: lk.CameraPosition.front,
            ),
          );
          cameraEnabled = true;
        } catch (_) {
          // Keep the audio connection usable if the camera is unavailable.
        }
      }
      if (!mounted || finishing) {
        await disconnectSafely();
        return;
      }
      await widget.request('POST', '$path/joined');
      if (mounted && !finishing)
        setState(() {
          connected = true;
          camera = cameraEnabled;
        });
      if (mounted && widget.video && !cameraEnabled) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t(
                'ক্যামেরা চালু হয়নি। অনুমতি দিয়ে আবার চালু করুন।',
                'Camera unavailable. Check permission and try turning it on.',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (roomCreated) await disconnectSafely();
      if (mounted && !finishing)
        setState(
          () => error = t(
            'কল সংযোগ বা ডিভাইসের অনুমতি পাওয়া যায়নি।',
            'Could not connect or access your devices.',
          ),
        );
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Future<void> control(Future<void> Function() action) async {
    if (changing || !connected) return;
    setState(() => changing = true);
    try {
      await action();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('ডিভাইস বদলানো যায়নি।', 'Could not change device.'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  Future<void> closeFromRemote() async {
    if (!mounted || finishing) return;
    finishing = true;
    timer?.cancel();
    chatCallActive?.value = false;
    if (roomCreated) unawaited(stopMedia());
    if (chatCallActive == null) {
      final route = ModalRoute.of(context);
      if (route != null) {
        final navigator = Navigator.of(context);
        navigator.popUntil((r) => r == route || r.isFirst);
        if (route.isCurrent) navigator.pop();
      }
    }
  }

  Future<void> minimize() async {
    if (!connected || finishing || openingChat || chatCallActive != null)
      return;
    openingChat = true;
    try {
      var id = consultationId;
      if (id == null) {
        final call = await widget.request('GET', path);
        id = call['consultationId'] as String?;
      }
      if (id == null) throw StateError('Missing consultation');
      final conversation = await widget.request(
        'GET',
        '/api/telemed/chat/consultations/$id/conversation',
      );
      if (!mounted || finishing) return;
      final active = ValueNotifier(true);
      final video = ValueNotifier<lk.VideoTrack?>(remoteTrack);
      chatCallActive = active;
      chatVideo = video;
      setState(() => minimized = true);
      try {
        final route = MaterialPageRoute<void>(
          builder: (chatContext) => TelemedChatPage(
            request: widget.request,
            download: widget.download,
            english: widget.english,
            conversationId: conversation['id'] as String,
            consultationId: id!,
            peer:
                (conversation['peer'] as Map?)?['name']?.toString() ??
                peerName ??
                t('অংশগ্রহণকারী', 'Participant'),
            callActive: active,
            callVideo: video,
            onReturnToCall: () => Navigator.of(chatContext).pop(),
          ),
        );
        await Navigator.of(context).push(route);
        await route.completed;
      } finally {
        chatCallActive = null;
        chatVideo = null;
        active.dispose();
        video.dispose();
        if (mounted) setState(() => minimized = false);
      }
      if (mounted && finishing && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted && !finishing) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('চ্যাট খোলা যায়নি।', 'Could not open chat.')),
          ),
        );
      }
    } finally {
      openingChat = false;
    }
  }

  Future<void> finish() async {
    if (finishing) return;
    setState(() => finishing = true);
    timer?.cancel();
    if (roomCreated) unawaited(stopMedia());
    try {
      await widget
          .request('POST', '$path/end')
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Server timeout handles an interrupted connection.
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    TelemedCallPresence.leave();
    timer?.cancel();
    if (roomCreated) {
      room.removeListener(changed);
      unawaited(stopMedia().then((_) => room.dispose()));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remotes = connected
        ? room.remoteParticipants.values.toList()
        : <lk.RemoteParticipant>[];
    final local = connected ? room.localParticipant : null;

    Widget? render(lk.VideoTrack? track) => track == null
        ? null
        : lk.VideoTrackRenderer(track, fit: lk.VideoViewFit.cover);

    final remoteVideo = minimized ? null : render(remoteTrack);
    final localVideo = camera && !minimized ? render(videoTrack(local)) : null;
    final status = error != null
        ? null
        : connected
        ? room.connectionState != lk.ConnectionState.connected
              ? t('পুনঃসংযোগ হচ্ছে', 'Reconnecting')
              : remotes.isEmpty
              ? t('অন্যজনের অপেক্ষায়', 'Waiting for the other person')
              : startedAt == null
              ? t('সংযোগ হচ্ছে', 'Connecting')
              : null
        : connecting || widget.accepted
        ? t('সংযোগ হচ্ছে', 'Connecting')
        : t('কল যাচ্ছে', 'Ringing');

    void back() {
      if (connected) {
        unawaited(minimize());
      } else {
        unawaited(finish());
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: PraniCallScreen(
        english: widget.english,
        peer: peerName ?? t('অংশগ্রহণকারী', 'Participant'),
        peerAvatar: peerAvatar,
        video: widget.video || camera || remoteVideo != null,
        connected: connected,
        mic: mic,
        camera: camera,
        speaker: speaker,
        busy: changing || finishing,
        status: status,
        error: error,
        startedAt: startedAt,
        remainingSeconds: remainingSeconds,
        remoteVideo: remoteVideo,
        localVideo: localVideo,
        onBack: back,
        onEnd: () => unawaited(finish()),
        onRetry: error == null
            ? null
            : () {
                setState(() => error = null);
                if (widget.accepted) {
                  unawaited(connect());
                } else {
                  unawaited(poll());
                }
              },
        onMic: () => control(() async {
          await local?.setMicrophoneEnabled(!mic);
          mic = !mic;
        }),
        onCamera: () => control(() async {
          if (!camera &&
              (await mediaPermissions(video: true))['camera'] != true) {
            throw StateError('Camera permission denied');
          }
          await local?.setCameraEnabled(
            !camera,
            cameraCaptureOptions: lk.CameraCaptureOptions(
              cameraPosition: front
                  ? lk.CameraPosition.front
                  : lk.CameraPosition.back,
            ),
          );
          camera = !camera;
        }),
        onSwitchCamera: !camera
            ? null
            : () => control(() async {
                final tracks = local?.videoTrackPublications.where(
                  (p) => p.track is lk.LocalVideoTrack,
                );
                if (tracks == null || tracks.isEmpty) return;
                final track = tracks.first.track as lk.LocalVideoTrack;
                await lk.LocalVideoTrackExt(track).setCameraPosition(
                  front ? lk.CameraPosition.back : lk.CameraPosition.front,
                );
                front = !front;
              }),
        onSpeaker: () => control(() async {
          await lk.AudioManager.instance.setSpeakerOutputPreferred(!speaker);
          speaker = !speaker;
        }),
      ),
    );
  }
}
