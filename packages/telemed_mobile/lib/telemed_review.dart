import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';

class TelemedReviewScreen extends StatefulWidget {
  const TelemedReviewScreen({super.key, required this.english, required this.doctor,
    required this.animal, required this.onSubmit, this.onPrescription, this.version});
  final bool english;
  final String doctor, animal;
  final int? version;
  final VoidCallback? onPrescription;
  final ValueChanged<(int, String)> onSubmit;
  @override
  State<TelemedReviewScreen> createState() => _TelemedReviewScreenState();
}

class _TelemedReviewScreenState extends State<TelemedReviewScreen> {
  int rating = 0;
  final selected = <int>{};
  final comment = TextEditingController();
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void dispose() { comment.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final labels = [t('ভালো ব্যাখ্যা', 'Clear explanation'), t('দ্রুত সাড়া', 'Quick response'),
      t('সময় দিয়েছেন', 'Took time'), t('সহজ ভাষা', 'Simple language')];
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: Text(t('সেবা সম্পন্ন', 'Service complete')),
        actions: [IconButton(tooltip: t('বন্ধ করুন', 'Close'), onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close))]),
      body: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
        Center(child: Column(children: [
          const SizedBox(height: 8),
          CircleAvatar(radius: 36, backgroundColor: c.primaryContainer,
            foregroundColor: c.onPrimaryContainer, child: const Icon(Icons.check, size: 40)),
          const SizedBox(height: 16),
          Text(t('সেবা সম্পন্ন হয়েছে', 'Service completed'), style: TelemedTheme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          Text([widget.doctor, if (widget.animal.isNotEmpty) widget.animal].join(' · '), style: TextStyle(color: c.onSurfaceVariant)),
        ])),
        const SizedBox(height: 16),
        if (widget.onPrescription != null) ...[
          Card(color: c.surface, child: ListTile(leading: Icon(Icons.assignment_outlined, color: c.primary),
            title: Text(t('প্রেসক্রিপশন (সংস্করণ ${widget.version ?? 1})', 'Prescription (version ${widget.version ?? 1})')),
            subtitle: Text(t('চ্যাটে ও এখানে সংরক্ষিত', 'Saved here and in chat')),
            trailing: const Icon(Icons.chevron_right), onTap: widget.onPrescription)),
          const SizedBox(height: 8),
        ],
        Card(color: c.surface, child: Padding(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('আজকের পরামর্শ কেমন লাগল?', 'How was your consultation?'),
              style: TelemedTheme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Center(child: Wrap(children: [
              for (var i = 1; i <= 5; i++) IconButton(
                tooltip: '$i / 5', onPressed: () => setState(() => rating = i),
                icon: Icon(i <= rating ? Icons.star : Icons.star_outline, color: i <= rating ? c.tertiary : c.outlineVariant, size: 32)),
            ])),
            Center(child: Wrap(spacing: 8, children: [
              for (var i = 0; i < labels.length; i++) FilterChip(label: Text(labels[i]),
                selected: selected.contains(i), onSelected: (v) => setState(() { if (v) { selected.add(i); } else { selected.remove(i); } })),
            ])),
            const SizedBox(height: 12),
            TextField(controller: comment, maxLength: 800, maxLines: 2,
              decoration: InputDecoration(counterText: '', hintText: t('মন্তব্য লিখুন (ঐচ্ছিক)', 'Write a comment (optional)'))),
          ]))),
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.schedule, size: 20, color: c.onSecondaryContainer), const SizedBox(width: 8),
            Expanded(child: Text(t('চ্যাট খোলা থাকা অবস্থায় প্রশ্ন থাকলে ডাক্তারকে লিখতে পারবেন।',
              'You can message your doctor while the chat remains open.'), style: TextStyle(color: c.onSecondaryContainer))),
          ])),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: double.infinity, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.onPrimary), onPressed: rating == 0 ? null : () {
          final parts = [for (final i in selected) labels[i], if (comment.text.trim().isNotEmpty) comment.text.trim()];
          widget.onSubmit((rating, parts.join(' · ')));
        }, child: Text(t('রিভিউ জমা দিন', 'Submit review')))),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => Navigator.maybePop(context), child: Text(t('চ্যাটে ফিরুন', 'Return to chat')))),
      ]))),
    );
  }
}
