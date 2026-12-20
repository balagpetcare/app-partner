import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'questionnaire_care.dart' show CareRequest, CareJson;

class TelemedCompleteSheet extends StatefulWidget {
  const TelemedCompleteSheet({super.key, required this.request, required this.english, required this.consultationId});
  final CareRequest request;
  final bool english;
  final String consultationId;
  @override
  State<TelemedCompleteSheet> createState() => _TelemedCompleteSheetState();
}
class _TelemedCompleteSheetState extends State<TelemedCompleteSheet> {
  late Future<CareJson> state = widget.request('GET', '/api/telemed/service/${widget.consultationId}/state');
  int hours = 24;
  bool busy = false, failed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  Future<void> finish(bool hasRx) async {
    if (busy) return;
    if (!hasRx) {
      final ok = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
        title: Text(t('প্রেসক্রিপশন ছাড়া শেষ করবেন?', 'Complete without a prescription?')),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t('বাতিল', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(t('শেষ করুন', 'Complete')))]));
      if (ok != true || !mounted) return;
    }
    setState(() { busy = true; failed = false; });
    try {
      await widget.request('POST', '/api/telemed/service/${widget.consultationId}/complete',
        {'chatWindowHours': hours, if (!hasRx) 'withoutPrescription': true});
      if (mounted) Navigator.pop(context, true);
    } catch (_) { if (mounted) setState(() => failed = true); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    return SafeArea(top: false, child: FutureBuilder<CareJson>(future: state, builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(TelemedTokens.spaceXXL), child: Center(child: CircularProgressIndicator()));
      if (snap.hasError || !snap.hasData) return Padding(padding: const EdgeInsets.all(TelemedTokens.spaceXL), child: TextButton(
        onPressed: () => setState(() => state = widget.request('GET', '/api/telemed/service/${widget.consultationId}/state')),
        child: Text(t('আবার চেষ্টা করুন', 'Retry'))));
      final rx = snap.data!['latestPrescription'] as Map?;
      return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(t('সেবা সম্পন্ন করুন', 'Complete service'), style: TelemedTheme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)),
            child: Row(children: [Icon(Icons.assignment_outlined, color: c.onPrimaryContainer), const SizedBox(width: 8),
              Expanded(child: Text(rx == null ? t('প্রেসক্রিপশন জমা হয়নি', 'No prescription submitted') :
                t('প্রেসক্রিপশন জমা হয়েছে (সংস্করণ ${rx['version']})', 'Prescription submitted (version ${rx['version']})'),
                style: TextStyle(color: c.onPrimaryContainer))),
              if (rx != null) Text(t('প্রস্তুত', 'Ready'), style: TextStyle(color: c.onPrimaryContainer)),
            ])),
          const SizedBox(height: 14),
          Text(t('সেবার পর চ্যাট কতক্ষণ খোলা থাকবে?', 'How long should chat stay open?'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final (h, bn, en) in [(12, 'সংক্ষিপ্ত ফলো-আপ', 'Short follow-up'), (24, 'প্রস্তাবিত', 'Recommended'), (36, 'দীর্ঘ পর্যবেক্ষণ', 'Extended observation')])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: InkWell(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl), onTap: () => setState(() => hours = h),
              child: Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(
                color: hours == h ? c.primaryContainer : c.surface, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
                border: Border.all(color: hours == h ? c.primary : c.outlineVariant, width: hours == h ? 2 : 1)),
                child: Row(children: [
                  Icon(hours == h ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: hours == h ? c.primary : c.onSurfaceVariant),
                  const SizedBox(width: 10), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('$h ঘণ্টা', '$h hours'), style: const TextStyle(fontWeight: FontWeight.w700)), Text(t(bn, en), style: TelemedTheme.of(context).textTheme.bodySmall),
                  ]),
                ])))),
          Text(t('সম্পন্ন করলে আপনার প্রাপ্য যোগ হবে। এরপর চ্যাট শুধু পড়া যাবে।',
            'Your earnings will be recorded on completion. Chat becomes read only after the window closes.'), style: TelemedTheme.of(context).textTheme.bodySmall),
          if (failed) Text(t('সেবা শেষ করা যায়নি। আবার চেষ্টা করুন।', 'Could not complete service. Retry.'), style: TextStyle(color: c.error)),
          const SizedBox(height: 12), SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: busy ? null : () => finish(rx != null), icon: const Icon(Icons.check), label: Text(t('সেবা সম্পন্ন করুন', 'Complete service')))),
        ]));
    }));
  }
}
