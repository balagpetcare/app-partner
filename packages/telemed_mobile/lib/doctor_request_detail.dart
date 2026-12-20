import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';

class TelemedDoctorRequestDetail extends StatelessWidget {
  const TelemedDoctorRequestDetail({super.key, required this.english, required this.request,
    required this.onVideo, required this.onChat, required this.onDecline, this.onPhoto});
  final bool english;
  final Map<String, dynamic> request;
  final VoidCallback onVideo, onChat, onDecline;
  final ValueChanged<String>? onPhoto;
  String t(String bn, String en) => english ? en : bn;
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final title = TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    Widget panel(Widget child) => Card(color: c.surface, shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), side: BorderSide(color: c.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(14), child: child));
    final fields = [
      (t('প্রজাতি', 'Species'), request['intakeAnimalType']),
      (t('জাত', 'Breed'), request['intakeBreed']),
      (t('বয়স', 'Age'), request['intakeAge']),
      (t('লিঙ্গ', 'Sex'), request['intakeSex']),
    ];
    final photos = (request['photos'] as List? ?? []).whereType<String>().toList();
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('অনুরোধ', 'Request')), Text(t('তাৎক্ষণিক পরামর্শ', 'Instant consultation'), style: TelemedTheme.of(context).textTheme.labelSmall),
      ])),
      body: ListView(children: [
        if (request['respondBy'] != null) _RequestTime(date: DateTime.tryParse(request['respondBy'].toString()), english: english),
        Padding(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: c.primaryContainer,
              child: Text(request['peerName']?.toString().characters.firstOrNull ?? '?')),
              title: Text(request['peerName']?.toString() ?? t('গ্রাহক', 'Customer'), style: title),
              subtitle: Text(t('পেমেন্ট সম্পন্ন · ফোন নম্বর গোপন', 'Payment complete · Phone number hidden'))),
            for (var i = 0; i < fields.length; i += 2)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var j = i; j < i + 2; j++) ...[
                  if (j > i) const SizedBox(width: 8),
                  Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(fields[j].$1, style: TelemedTheme.of(context).textTheme.labelSmall),
                    const SizedBox(height: 4),
                    Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(
                      border: Border.all(color: c.outlineVariant), borderRadius: BorderRadius.circular(10)),
                      child: Text(fields[j].$2?.toString() ?? '—')),
                  ]))),
                ],
              ]),
          ])),
          const SizedBox(height: 12), Text(t('সমস্যার বিবরণ', 'Problem description'), style: title),
          panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(request['intakeProblem']?.toString() ?? t('বিবরণ দেওয়া হয়নি', 'No description provided')),
            if (photos.isNotEmpty && onPhoto != null) Wrap(spacing: 8, children: [
              for (final (i, photo) in photos.indexed) ActionChip(
                avatar: const Icon(Icons.image_outlined), label: Text(t('ছবি ${i + 1}', 'Photo ${i + 1}')),
                onPressed: () => onPhoto!(photo)),
            ]),
          ])),
          const SizedBox(height: 12), Text(t('আপনার প্রাপ্য', 'Your earnings'), style: title),
          panel(Column(children: [
            _FeeRow(t('রোগীর ফি', 'Patient fee'), request['feeBdt'] == null ? '—' : '৳ ${request['feeBdt']}'),
            _FeeRow(t('প্রসেসিং ও প্ল্যাটফর্ম ফি', 'Processing and platform fee'), t('ফি নীতি অনুযায়ী', 'Per fee policy')),
            const Divider(), _FeeRow(t('আপনার প্রাপ্য', 'Your earnings'), t('সেবা সম্পন্নের পর যোগ হবে', 'Added after completion')),
          ])),
        ])),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: onVideo, icon: const Icon(Icons.videocam_outlined), label: Text(t('গ্রহণ করে ভিডিও কল', 'Accept and video call')))),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.tonalIcon(onPressed: onChat, icon: const Icon(Icons.chat_outlined), label: Text(t('গ্রহণ · চ্যাট', 'Accept · Chat')))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: onDecline, style: OutlinedButton.styleFrom(foregroundColor: c.error), child: Text(t('প্রত্যাখ্যান', 'Decline')))),
        ]),
      ]))),
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(children: [Expanded(child: Text(label)), Flexible(child: Text(value, textAlign: TextAlign.end))]));
}

class _RequestTime extends StatefulWidget {
  const _RequestTime({required this.date, required this.english});
  final DateTime? date;
  final bool english;
  @override
  State<_RequestTime> createState() => _RequestTimeState();
}
class _RequestTimeState extends State<_RequestTime> {
  Timer? timer;
  @override
  void initState() { super.initState(); timer = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); }); }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final seconds = (widget.date?.difference(DateTime.now()).inSeconds ?? 0).clamp(0, 86400);
    var time = '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    if (!widget.english) time = time.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
    return Container(color: c.tertiaryContainer, padding: const EdgeInsets.all(TelemedTokens.spaceMD), child: Row(children: [
      Icon(Icons.schedule, size: 18, color: c.onTertiaryContainer), const SizedBox(width: 8),
      Expanded(child: Text(widget.english ? 'Respond within $time' : 'সাড়া দেওয়ার সময় $time মিনিট বাকি', style: TextStyle(color: c.onTertiaryContainer))),
    ]));
  }
}
