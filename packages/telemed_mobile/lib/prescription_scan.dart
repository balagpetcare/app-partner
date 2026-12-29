import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'prescription_care.dart' show TelemedPrescriptionView;
import 'prescription_verify.dart';
import 'questionnaire_care.dart' show CareJson, CareRequest;
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';

/// Both host apps throw their own exception type (`ApiException` in app-user, `ApiFailure` in
/// app-partner) and both carry the server's Bengali `message`. Read it structurally so one screen
/// serves both; anything else falls back to the generic line rather than printing an exception.
String _errorText(Object error, String fallback) {
  try {
    final message = (error as dynamic).message;
    if (message is String && message.trim().isNotEmpty) return message;
  } catch (_) {
    return fallback;
  }
  return fallback;
}

/// The in-app half of R10: scan the QR printed on a prescription sheet, or type its serial when the
/// camera is unavailable, and get back what the server is willing to say.
///
/// Everything shown here comes from `POST /api/telemed/prescriptions/verify`. The screen decides
/// nothing on its own — not whether the sheet is genuine, not whether a newer version exists, and not
/// whether this account may open the full record. When the server withholds the record it says so, and
/// the screen offers the summary only.
class TelemedPrescriptionScan extends StatefulWidget {
  const TelemedPrescriptionScan({
    super.key,
    required this.request,
    required this.english,
    this.cameraEnabled = true,
  });

  final CareRequest request;
  final bool english;

  /// Lets a test (or a build target without a camera) render the manual path alone.
  final bool cameraEnabled;

  @override
  State<TelemedPrescriptionScan> createState() => _TelemedPrescriptionScanState();
}

class _TelemedPrescriptionScanState extends State<TelemedPrescriptionScan> {
  /// Created on the first start so a build without a camera never touches the plugin at all.
  MobileScannerController? _scanner;
  final TextEditingController _serial = TextEditingController();
  final FocusNode _serialFocus = FocusNode();

  bool _cameraOn = false;
  bool _cameraFailed = false;
  bool _busy = false;
  String? _error;
  CareJson? _result;
  String? _scannedNote;

  @override
  void initState() {
    super.initState();
    if (widget.cameraEnabled) _startCamera();
  }

  @override
  void dispose() {
    _serial.dispose();
    _serialFocus.dispose();
    _scanner?.dispose();
    super.dispose();
  }

  String t(String bn, String en) => widget.english ? en : bn;

  String digits(Object? value) => widget.english
      ? '${value ?? ''}'
      : '${value ?? ''}'.replaceAllMapped(
          RegExp(r'[0-9]'),
          (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
        );

  Future<void> _startCamera() async {
    final scanner = _scanner ??= MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
      autoStart: false,
    );
    try {
      await scanner.start();
      if (mounted) setState(() { _cameraOn = true; _cameraFailed = false; });
    } catch (_) {
      // No camera, no permission, or no plugin on this platform: the manual serial path still works,
      // so the screen degrades instead of failing.
      if (mounted) setState(() { _cameraOn = false; _cameraFailed = true; });
    }
  }

  Future<void> _stopCamera() async {
    if (!_cameraOn) return;
    setState(() => _cameraOn = false);
    try {
      await _scanner?.stop();
    } catch (_) {
      // Stopping a camera that was never started is not a failure worth surfacing.
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy || _result != null) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final token = parsePrescriptionQr(raw);
      if (token == null) {
        setState(() => _scannedNote = t('এই কোডটি প্রাণী ডাক্তারের নয়।', 'That is not a Prani Doctor code.'));
        return;
      }
      setState(() => _scannedNote = t('কোড পাওয়া গেছে, যাচাই হচ্ছে…', 'Code read, verifying…'));
      _verify(token: token);
      return;
    }
  }

  Future<void> _verify({String? token, String? serial}) async {
    if (_busy) return;
    final code = (serial ?? '').trim();
    if (token == null && code.isEmpty) {
      setState(() => _error = t('কিউআর কোড স্ক্যান করুন বা নম্বর লিখুন।', 'Scan the code or enter the number.'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final result = await widget.request('POST', '/api/telemed/prescriptions/verify', <String, dynamic>{
        if (token != null) 'token': token,
        if (token == null) 'serial': code.toUpperCase(),
      });
      if (!mounted) return;
      setState(() { _result = result; _busy = false; _scannedNote = null; });
      if (token != null) await _stopCamera();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(error, t('যাচাই করা যায়নি। আবার চেষ্টা করুন।', 'Could not verify. Try again.'));
      });
    }
  }

  void _openFull(String id) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TelemedPrescriptionView(request: widget.request, english: widget.english, id: id),
    ));
  }

  void _reset() {
    setState(() { _result = null; _error = null; _scannedNote = null; });
    _serial.clear();
    if (widget.cameraEnabled && !_cameraOn && !_cameraFailed) _startCamera();
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: (context) {
      final s = TelemedTheme.of(context).colorScheme;
      final theme = TelemedTheme.of(context);
      return Scaffold(
        appBar: AppBar(
          centerTitle: false,
          leading: BackButton(onPressed: () => Navigator.maybePop(context)),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(t('প্রেস্ক্রিপশন যাচাই', 'Verify prescription')),
            Text(t('কিউআর কোড বা সিরিয়াল দিয়ে', 'By QR code or serial'),
              style: theme.textTheme.labelSmall),
          ]),
        ),
        body: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
          if (_result == null) ...[
            _camera(widget.cameraEnabled),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              color: s.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                side: BorderSide(color: s.outlineVariant),
              ),
              child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('প্রেস্ক্রিপশন নম্বর', 'Prescription number'),
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('scan-serial'),
                  controller: _serial,
                  focusNode: _serialFocus,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(hintText: 'RX-261222-68614C', counterText: ''),
                  maxLength: 24,
                  onSubmitted: (value) => _verify(serial: value),
                ),
                const SizedBox(height: 6),
                FilledButton.icon(
                  key: const ValueKey('scan-verify'),
                  onPressed: _busy ? null : () => _verify(serial: _serial.text),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.search),
                  label: Text(t('যাচাই করুন', 'Verify')),
                ),
              ])),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: _message(_error!, s.error)),
          ] else
            _resultCard(_result!),
        ]),
      );
    }),
  );

  Widget _camera(bool enabled) {
    final theme = TelemedTheme.of(context);
    final s = theme.colorScheme;
    if (!enabled) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AspectRatio(
        aspectRatio: 4 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          child: Container(
            color: const Color(0xFF0B1513),
            child: _cameraOn
                ? Stack(fit: StackFit.expand, children: [
                    MobileScanner(
                      controller: _scanner!,
                      onDetect: _onDetect,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error) {
                        // Surfaced by the frame below rather than swallowed: the manual field is only
                        // a fallback if the reader knows the camera did not come up.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && !_cameraFailed) setState(() => _cameraFailed = true);
                        });
                        return const SizedBox.shrink();
                      },
                    ),
                    Center(child: Container(
                      width: 210, height: 210,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                    )),
                  ])
                : Center(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_cameraFailed ? Icons.no_photography_outlined : Icons.qr_code_scanner,
                      size: 44, color: Colors.white70),
                    const SizedBox(height: 10),
                    Text(
                      _cameraFailed
                          ? t('ক্যামেরা চালু করা যায়নি। নিচে নম্বর লিখে যাচাই করুন।', 'The camera did not start. Enter the number below.')
                          : t('স্ক্যান করতে ক্যামেরা চালু করুন।', 'Turn the camera on to scan.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ]))),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(
          _cameraOn
              ? t('কিউআর কোড ফ্রেমের ভিতরে রাখুন।', 'Hold the QR code inside the frame.')
              : t('ক্যামেরা ছাড়াও সিরিয়াল দিয়ে যাচাই করা যায়।', 'You can verify by serial without the camera.'),
          style: theme.textTheme.bodySmall,
        )),
        TextButton(
          onPressed: _cameraFailed && !_cameraOn ? null : () => _cameraOn ? _stopCamera() : _startCamera(),
          child: Text(_cameraOn ? t('বন্ধ করুন', 'Turn off') : t('ক্যামেরা', 'Camera')),
        ),
      ]),
      if (_scannedNote != null) Padding(padding: const EdgeInsets.only(top: 4),
        child: Text(_scannedNote!, style: TextStyle(color: s.onSurfaceVariant))),
    ]);
  }

  Widget _resultCard(CareJson result) {
    final theme = TelemedTheme.of(context);
    final s = theme.colorScheme;
    final valid = result['valid'] == true;
    final serial = '${result['serial'] ?? '—'}';
    final version = result['version'];
    final doctorName = '${result['doctorName'] ?? ''}'.trim();
    final doctorId = '${result['doctorPublicId'] ?? ''}'.trim();
    final issued = '${result['submittedAt'] ?? ''}'.trim();
    final newer = result['newerVersionExists'] == true;
    final superseded = result['superseded'] == true;
    final openId = result['prescriptionId']?.toString();
    Widget row(String label, String value) => Padding(padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 116, child: Text(label, style: theme.textTheme.labelSmall)),
        Expanded(child: Text(value.isEmpty ? '—' : value, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: valid ? const Color(0xFFE7F6EF) : const Color(0xFFFDECEA),
          borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          border: Border.all(color: valid ? const Color(0xFF9BD7BB) : const Color(0xFFF0B4AE)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(valid ? Icons.verified_outlined : Icons.gpp_bad_outlined,
            color: valid ? const Color(0xFF14754F) : s.error),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(valid ? t('এই প্রেস্ক্রিপশনটি বৈধ', 'This prescription is valid') : t('যাচাই করা যায়নি', 'Could not verify'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                color: valid ? const Color(0xFF0C5132) : s.error)),
            if (!valid) Padding(padding: const EdgeInsets.only(top: 2),
              child: Text(t('এই কোড বা নম্বরে কোনো প্রেস্ক্রিপশন পাওয়া যায়নি।', 'No prescription matches this code or number.'))),
          ])),
        ]),
      ),
      const SizedBox(height: 12),
      Card(margin: EdgeInsets.zero, color: s.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          side: BorderSide(color: s.outlineVariant)),
        child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (valid) ...[
            row(t('সিরিয়াল', 'Serial'), serial),
            row(t('তারিখ', 'Date'), issued.length >= 10 ? issued.substring(0, 10) : issued),
            row(t('ডাক্তার', 'Doctor'), doctorName),
            row(t('ডাক্তার আইডি', 'Doctor ID'), doctorId),
            row(t('সংস্করণ', 'Version'), version == null ? '' : digits(version)),
            if (newer) Padding(padding: const EdgeInsets.only(top: 10), child: _message(
              t('এই প্রেস্ক্রিপশনের একটি নতুন সংস্করণ আছে। নতুন সংস্করণটি দেখুন।',
                'A newer version of this prescription exists. Use the newer one.'), s.error)),
            if (!newer && superseded) Padding(padding: const EdgeInsets.only(top: 10), child: _message(
              t('এটি পুরোনো সংস্করণ হিসেবে চিহ্নিত।', 'This sheet is marked as an older version.'), s.error)),
            if (openId != null && openId.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12),
              child: FilledButton.icon(
                key: const ValueKey('scan-open'),
                onPressed: () => _openFull(openId),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.description_outlined),
                label: Text(t('সম্পূর্ণ প্রেস্ক্রিপশন দেখুন', 'Open the full prescription')),
              )),
            if (openId == null || openId.isEmpty) Padding(padding: const EdgeInsets.only(top: 10),
              child: Text(t('সম্পূর্ণ প্রেস্ক্রিপশন শুধু রোগী, ডাক্তার বা অনুমোদিত কর্মী দেখতে পারেন।',
                'The full prescription is visible only to the patient, the doctor or authorised staff.'))),
          ] else
            Text(t('আবার স্ক্যান করুন বা নম্বরটি ভালো করে দেখে লিখুন।', 'Scan again, or check the number and type it again.')),
        ])),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _reset,
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: Text(t('নতুন করে যাচাই', 'Verify another')),
      ),
    ]);
  }

  Widget _message(String text, Color color) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(TelemedTokens.spaceMD),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
  );
}
