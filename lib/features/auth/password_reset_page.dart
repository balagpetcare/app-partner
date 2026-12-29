/// "Forgot password" for every partner role: ask for a code, then set a new password with it.
///
/// The server gives the same answer whether or not the account exists, so this page never says that a number is
/// unknown. It says where a code goes if there is an account.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class PasswordResetPage extends StatefulWidget {
  const PasswordResetPage({super.key, required this.api, required this.english});

  final PartnerApi api;
  final bool english;

  @override
  State<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends State<PasswordResetPage> {
  final _identifier = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _identifier.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  /// A Bengali keyboard types Bengali digits; a phone number and a code are read in ASCII by the server.
  String _latin(String value) => value.trim().replaceAllMapped(
    RegExp('[০-৯]'),
    (m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m[0]!)}',
  );

  bool get _byEmail => _identifier.text.contains('@');

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiFailure && error.status > 0
            ? error.message
            : t(
                'সার্ভারে পৌঁছানো যায়নি। নেটওয়ার্ক দেখে আবার চেষ্টা করুন।',
                'Could not reach the server. Check your network and try again.',
              );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final identifier = _latin(_identifier.text);
    if (identifier.length < 3) {
      setState(() => _error = t('ফোন নম্বর বা ইমেইল লিখুন', 'Enter your phone number or email'));
      return;
    }
    await _run(() async {
      await widget.api.passwordReset('forgot', {
        'identifier': identifier,
        'channel': _byEmail ? 'email' : 'sms',
      });
      if (mounted) setState(() => _sent = true);
    });
  }

  Future<void> _setPassword() async {
    final code = _latin(_code.text);
    final password = _password.text;
    if (code.length < 4) {
      setState(() => _error = t('কোডটি লিখুন', 'Enter the code'));
      return;
    }
    if (password.length < 8 ||
        !RegExp('[A-Za-zঀ-৿]').hasMatch(password) ||
        !RegExp('[0-9]').hasMatch(password)) {
      setState(
        () => _error = t(
          'কমপক্ষে ৮ অক্ষর, বর্ণ ও সংখ্যা দিন',
          'Use at least 8 characters with letters and numbers',
        ),
      );
      return;
    }
    await _run(() async {
      await widget.api.passwordReset('reset', {
        'identifier': _latin(_identifier.text),
        'code': code,
        'newPassword': password,
      });
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  Widget _field(String label, Widget field) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        field,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t('নতুন পাসওয়ার্ড', 'New password'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              !_sent
                  ? t(
                      'অ্যাকাউন্টের ফোন নম্বর বা ইমেইল দিন। সেখানে একটি কোড যাবে।',
                      'Enter the phone number or email of your account. A code goes there.',
                    )
                  : t(
                      'এই ফোন নম্বর বা ইমেইলে অ্যাকাউন্ট থাকলে কোড পাঠানো হয়েছে। কোডটি ১০ মিনিট চলবে।',
                      'If an account uses this phone number or email, a code has been sent. It works for 10 minutes.',
                    ),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
              const SizedBox(height: 16),
            ],
            _field(
              t('ফোন নম্বর বা ইমেইল', 'Phone number or email'),
              TextField(
                controller: _identifier,
                enabled: !_sent && !_busy,
                autocorrect: false,
                decoration: const InputDecoration(hintText: '01XXXXXXXXX'),
              ),
            ),
            if (_sent) ...[
              _field(
                t('কোড', 'Code'),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(hintText: t('৬ সংখ্যার কোড', '6-digit code')),
                ),
              ),
              _field(
                t('নতুন পাসওয়ার্ড', 'New password'),
                TextField(
                  controller: _password,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    hintText: t('কমপক্ষে ৮ অক্ষর', 'At least 8 characters'),
                    suffixIcon: IconButton(
                      tooltip: t('পাসওয়ার্ড দেখান বা লুকান', 'Toggle password visibility'),
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
              ),
            ],
            FilledButton(
              onPressed: _busy ? null : (_sent ? _setPassword : _sendCode),
              child: Text(
                _sent ? t('পাসওয়ার্ড বদলান', 'Change password') : t('কোড পাঠান', 'Send the code'),
              ),
            ),
            if (_sent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _sent = false;
                        _error = null;
                        _code.clear();
                      }),
                child: Text(t('নম্বর বদলান বা আবার কোড নিন', 'Change the number or get a new code')),
              ),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
