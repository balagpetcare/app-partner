/// Asks the partner for the code sent to their phone. Used at sign-in on a new phone, at sign-out and for payout changes.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

/// Bengali digits typed on a Bengali keyboard become ordinary digits.
String otpDigits(String s) =>
    s.replaceAllMapped(RegExp('[০-৯]'), (m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m[0]!)}').replaceAll(RegExp(r'\s'), '');

String otpError(Object e, {required bool english}) {
  if (e is ApiFailure && e.status >= 400 && e.status < 500 && e.message != 'Request failed') return e.message;
  if (e is ApiFailure && e.status == 503) {
    return english ? 'The code could not be sent right now. Try again in a little while.' : 'এই মুহূর্তে কোড পাঠানো যাচ্ছে না। কিছুক্ষণ পরে আবার চেষ্টা করুন।';
  }
  return english ? 'Check your internet and try again.' : 'ইন্টারনেট দেখে আবার চেষ্টা করুন।';
}

/// Shows the code box. [send] sends the code and answers `{phoneHint, resendAfterSeconds}`; [verify] checks the
/// typed code and answers what the caller needs (a grant, a session). A wrong code keeps the box open with the
/// server's message. Answers null when the partner cancels.
Future<T?> askOtp<T>(
  BuildContext context, {
  required String title,
  required bool english,
  required Future<Json> Function() send,
  required Future<T> Function(String code) verify,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OtpDialog<T>(title: title, english: english, send: send, verify: verify),
  );
}

class _OtpDialog<T> extends StatefulWidget {
  const _OtpDialog({required this.title, required this.english, required this.send, required this.verify});
  final String title;
  final bool english;
  final Future<Json> Function() send;
  final Future<T> Function(String code) verify;

  @override
  State<_OtpDialog<T>> createState() => _OtpDialogState<T>();
}

class _OtpDialogState<T> extends State<_OtpDialog<T>> {
  final _code = TextEditingController();
  Timer? _timer;
  String? _hint;
  String? _error;
  bool _sending = true;
  bool _checking = false;
  int _wait = 0;

  bool get en => widget.english;
  String t(String bn, String english) => en ? english : bn;

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() { _sending = true; _error = null; });
    try {
      final r = await widget.send();
      if (!mounted) return;
      setState(() {
        _hint = r['phoneHint'] as String? ?? _hint;
        _wait = (r['resendAfterSeconds'] as num?)?.toInt() ?? 60;
        _sending = false;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() { if (_wait > 0) _wait--; });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = otpError(e, english: en); _sending = false; });
    }
  }

  Future<void> _verify() async {
    final code = otpDigits(_code.text);
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = t('৬ সংখ্যার কোডটি লিখুন।', 'Enter the 6-digit code.'));
      return;
    }
    setState(() { _checking = true; _error = null; });
    try {
      final result = await widget.verify(code);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = otpError(e, english: en); _checking = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_sending)
            Row(children: [const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 12), Expanded(child: Text(t('কোড পাঠানো হচ্ছে…', 'Sending the code…')))])
          else if (_hint != null)
            Text(t('আপনার মোবাইলে (${otpDigits(_hint!)}) একটি ৬ সংখ্যার কোড পাঠানো হয়েছে।', 'A 6-digit code was sent to your phone ($_hint).')),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            enabled: !_sending && !_checking && _hint != null,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9০-৯]'))],
            autofillHints: const [AutofillHints.oneTimeCode],
            style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 6),
            decoration: InputDecoration(labelText: t('কোড', 'Code'), counterText: ''),
            onSubmitted: (_) => _verify(),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error))),
          const SizedBox(height: 4),
          TextButton(
            onPressed: (_sending || _checking || _wait > 0) ? null : _send,
            child: Text(_wait > 0 ? t('আবার পাঠান (${otpDigits('$_wait')} সেকেন্ড)', 'Resend in $_wait s') : t('কোড আবার পাঠান', 'Send the code again')),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _checking ? null : () => Navigator.of(context).pop(), child: Text(t('বাতিল', 'Cancel'))),
        FilledButton(onPressed: (_sending || _checking || _hint == null) ? null : _verify, child: _checking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('যাচাই করুন', 'Verify'))),
      ],
    );
  }
}
