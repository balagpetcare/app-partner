/// Paying one bill: inside the app through the payment gateway, or by sending money and giving its transaction number.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../technician/data/technician_errors.dart';
import '../technician/data/technician_format.dart';
import '../technician/theme/technician_theme.dart';
import '../technician/widgets/technician_buttons.dart';
import '../technician/widgets/technician_indicators.dart';
import 'package_data.dart';

class PackagePaymentSheet extends StatefulWidget {
  const PackagePaymentSheet({
    super.key,
    required this.packages,
    required this.invoice,
    required this.payment,
    required this.english,
  });

  final PackageApi packages;
  final Json invoice;

  /// `{online, manualAccounts}` as the server answered it.
  final Json payment;
  final bool english;

  /// Answers what to tell the partner once the sheet closes, or null when nothing was paid.
  static Future<String?> show(
    BuildContext context, {
    required PackageApi packages,
    required Json invoice,
    required Json payment,
    required bool english,
  }) => showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    // The sheet opens above the page's own theme, so it is wrapped again.
    builder: (_) => TechnicianTheme(
      english: english,
      child: PackagePaymentSheet(packages: packages, invoice: invoice, payment: payment, english: english),
    ),
  );

  @override
  State<PackagePaymentSheet> createState() => _PackagePaymentSheetState();
}

class _PackagePaymentSheetState extends State<PackagePaymentSheet> {
  static const _checkout = MethodChannel('pranidoctor/payment');

  late final _format = TechnicianFormat(english: widget.english);
  late final _errors = TechnicianErrors(english: widget.english);
  late final _accounts = jsonList(widget.payment['manualAccounts']);
  late final _online = widget.payment['online'] == true && defaultTargetPlatform == TargetPlatform.android;
  late String? _method = _accounts.isEmpty ? null : '${_accounts.first['method']}';
  final _trx = TextEditingController();
  final _payer = TextEditingController();
  bool _paying = false;
  bool _sending = false;

  /// Set once the checkout page was open, so the partner can ask again instead of paying a second time.
  bool _opened = false;
  String? _error;
  String? _trxError;

  String get _id => '${widget.invoice['id']}';
  bool get _busy => _paying || _sending;
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _trx.dispose();
    _payer.dispose();
    super.dispose();
  }

  Future<void> _payOnline() async {
    setState(() {
      _paying = true;
      _error = null;
    });
    try {
      final started = await widget.packages.pay(_id);
      final url = Uri.tryParse('${started['redirectUrl']}');
      final back = Uri.tryParse('${started['returnUrl']}');
      if (url == null || url.scheme != 'https' || back == null || back.scheme != 'https') {
        throw const FormatException('Invalid checkout address');
      }
      _opened = true;
      await _checkout.invokeMethod<String>('checkout', {
        'url': url.toString(),
        'apiOrigin': back.origin,
        'title': t('পেমেন্ট', 'Payment'),
        'allowedHosts': const String.fromEnvironment('EPS_CHECKOUT_ALLOWED_HOSTS')
            .split(',')
            .map((h) => h.trim().toLowerCase())
            .where((h) => h.isNotEmpty)
            .toList(),
      });
      await _check();
    } on ApiFailure catch (error) {
      _fail(_errors.of(error).text(widget.english));
    } catch (_) {
      _fail(t('পেমেন্ট পাতা খোলা যায়নি। আবার চেষ্টা করুন।', 'The payment page could not open. Try again.'));
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _check() async {
    final status = await widget.packages.verify(_id);
    if (!mounted) return;
    if (status == 'PAID') {
      Navigator.of(context).pop(t('পেমেন্ট সম্পন্ন হয়েছে।', 'Payment complete.'));
    } else {
      _fail(
        t(
          'পেমেন্ট এখনো নিশ্চিত হয়নি। টাকা কেটে থাকলে আবার না দিয়ে একটু পরে খবর নিন।',
          'The payment is not confirmed yet. If money was taken, do not pay again. Check in a moment.',
        ),
      );
    }
  }

  Future<void> _checkAgain() async {
    setState(() {
      _paying = true;
      _error = null;
    });
    try {
      await _check();
    } catch (error) {
      _fail(_errors.of(error).text(widget.english));
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _sendManual() async {
    final trx = _trx.text.trim();
    if (trx.length < 4) {
      setState(() => _trxError = t('ট্রানজেকশন নম্বর লিখুন।', 'Enter the transaction number.'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _trxError = null;
    });
    try {
      final payer = TechnicianFormat.latinDigits(_payer.text).trim();
      await widget.packages.submitManual(
        _id,
        method: _method!,
        trxRef: TechnicianFormat.latinDigits(trx),
        payer: payer.isEmpty ? null : payer,
      );
      if (mounted) {
        Navigator.of(context).pop(t('পাঠানো হয়েছে। মিলিয়ে দেখে জানানো হবে।', 'Sent. We will check it and let you know.'));
      }
    } catch (error) {
      _fail(_errors.of(error).text(widget.english));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _copy(String number) async {
    await Clipboard.setData(ClipboardData(text: number));
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t('নম্বর কপি হয়েছে।', 'Number copied.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const gap = SizedBox(height: TelemedTokens.spaceLG);
    return PopScope(
      // A payment in flight must not lose its sheet: the answer decides whether the partner should pay again.
      canPop: !_busy,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          TelemedTokens.spaceLG,
          0,
          TelemedTokens.spaceLG,
          TelemedTokens.spaceXL + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('মোট দিতে হবে', 'Amount to pay'), style: TechnicianText.body.copyWith(color: theme.hintColor)),
            Text(_format.taka(widget.invoice['amountBdt'] as num? ?? 0), style: theme.textTheme.headlineMedium),
            Text('${widget.invoice['invoiceNo']}', style: TechnicianText.helper.copyWith(color: theme.hintColor)),
            gap,
            if (_error != null) ...[
              Semantics(liveRegion: true, child: TechnicianNotice(text: _error!, tone: NoticeTone.danger)),
              gap,
            ],
            if (_online) ...[
              TechnicianPrimaryButton(
                label: t('অ্যাপেই টাকা দিন', 'Pay in the app'),
                icon: Icons.lock_outline,
                busy: _paying,
                onPressed: _sending ? null : _payOnline,
              ),
              if (_opened) ...[
                const SizedBox(height: TelemedTokens.spaceSM),
                TechnicianSecondaryButton(
                  label: t('পেমেন্টের খবর নিন', 'Check the payment'),
                  onPressed: _busy ? null : _checkAgain,
                ),
              ],
              gap,
            ],
            if (_accounts.isNotEmpty) ..._manual(theme),
            if (!_online && _accounts.isEmpty)
              TechnicianNotice(
                text: t(
                  'এখন অ্যাপ থেকে টাকা নেওয়া যাচ্ছে না। একটু পরে আবার দেখুন।',
                  'Payments are not available in the app right now. Please check again later.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _manual(ThemeData theme) => [
    Text(
      _online
          ? t('অথবা নিজে টাকা পাঠিয়ে নম্বর দিন', 'Or send the money yourself')
          : t('টাকা পাঠিয়ে ট্রানজেকশন নম্বর দিন', 'Send the money and give the transaction number'),
      style: TechnicianText.section,
    ),
    const SizedBox(height: TelemedTokens.spaceSM),
    RadioGroup<String>(
      groupValue: _method,
      onChanged: (value) => setState(() => _method = value),
      child: Column(
        children: [
          for (final account in _accounts)
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: '${account['method']}',
              title: Text('${methodLabel('${account['method']}', english: widget.english)}: ${account['number']}'),
              subtitle: '${account['note'] ?? ''}'.isEmpty ? null : Text('${account['note']}'),
              secondary: IconButton(
                onPressed: () => _copy('${account['number']}'),
                icon: const Icon(Icons.copy_outlined),
                tooltip: t('নম্বর কপি করুন', 'Copy number'),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: TelemedTokens.spaceSM),
    TextField(
      controller: _trx,
      enabled: !_busy,
      maxLength: 60,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: t('ট্রানজেকশন নম্বর', 'Transaction number'),
        errorText: _trxError,
        counterText: '',
      ),
      onChanged: (_) {
        if (_trxError != null) setState(() => _trxError = null);
      },
    ),
    const SizedBox(height: TelemedTokens.spaceMD),
    TextField(
      controller: _payer,
      enabled: !_busy,
      maxLength: 20,
      keyboardType: TextInputType.phone,
      decoration: InputDecoration(
        labelText: t('আপনার নম্বর (ইচ্ছা হলে)', 'Your number (optional)'),
        counterText: '',
      ),
    ),
    const SizedBox(height: TelemedTokens.spaceLG),
    if (_online)
      TechnicianSecondaryButton(
        label: t('ট্রানজেকশন নম্বর পাঠান', 'Send the number'),
        busy: _sending,
        onPressed: _paying ? null : _sendManual,
      )
    else
      TechnicianPrimaryButton(
        label: t('ট্রানজেকশন নম্বর পাঠান', 'Send the number'),
        busy: _sending,
        onPressed: _sendManual,
      ),
  ];
}
