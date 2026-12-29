/// ফ্রি জোন (doctor side): open a timed Free Zone, take waiting farmers one at a time, finish or park
/// treatments, and answer pending ones before they expire. Chat, video call and prescription run on
/// the existing telemedicine pages: connecting a farmer opens a fee-free consultation on the server.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import '../../core/network/partner_api.dart';
import '../technician/theme/technician_theme.dart';

class PartnerFreeZonePage extends StatefulWidget {
  const PartnerFreeZonePage({super.key, required this.api, required this.english});

  final PartnerApi api;
  final bool english;

  static Future<void> open(BuildContext context, {required PartnerApi api, required bool english}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianTheme(english: english, child: PartnerFreeZonePage(api: api, english: english)),
        ),
      );

  @override
  State<PartnerFreeZonePage> createState() => _PartnerFreeZonePageState();
}

class _PartnerFreeZonePageState extends State<PartnerFreeZonePage> {
  static const _base = '/api/mobile/partner/free-zone-live';

  Json? _data;
  String? _error;
  bool _busy = false;
  int? _minutes;
  Timer? _timer;

  bool get en => widget.english;
  String t(String bn, String e) => en ? e : bn;
  String n(Object v) {
    if (en) return '$v';
    const digits = '০১২৩৪৫৬৭৮৯';
    return '$v'.replaceAllMapped(RegExp(r'[0-9]'), (m) => digits[int.parse(m[0]!)]);
  }

  String minutes(int m) {
    if (m < 60) return '${n(m)} ${t('মিনিট', 'min')}';
    final h = m ~/ 60;
    final r = m % 60;
    return r == 0 ? '${n(h)} ${t('ঘণ্টা', 'h')}' : '${n(h)} ${t('ঘণ্টা', 'h')} ${n(r)} ${t('মিনিট', 'min')}';
  }

  int left(Object? iso) {
    final at = DateTime.tryParse('${iso ?? ''}');
    if (at == null) return 0;
    final d = at.difference(DateTime.now()).inMinutes;
    return d < 0 ? 0 : d;
  }

  List<Json> list(Object? v) => v is List ? v.whereType<Map>().map((e) => Json.from(e)).toList() : <Json>[];
  Json map(Object? v) => v is Map ? Json.from(v) : <String, dynamic>{};
  String abs(String path) => path.startsWith('http') ? path : '${widget.api.baseUrl}$path';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final d = await widget.api.request('GET', '$_base/dashboard');
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        final options = (d['durationOptions'] as List? ?? []).whereType<num>().map((e) => e.toInt()).toList();
        if (_minutes == null || !options.contains(_minutes)) {
          _minutes = options.contains(120) ? 120 : (options.isEmpty ? null : options.first);
        }
      });
    } catch (e) {
      if (!mounted || quiet) return;
      setState(() => _error = e is ApiFailure ? e.message : t('তথ্য আনা যায়নি।', 'Could not load.'));
    }
  }

  Future<T?> _run<T>(Future<T> Function() action) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      final r = await action();
      await _load(quiet: true);
      return r;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiFailure ? e.message : t('কাজটি করা যায়নি, আবার চেষ্টা করুন।', 'That did not work. Try again.'))),
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final m = _minutes;
    if (m == null) return;
    await _run(() => widget.api.request('POST', '$_base/session', body: {'minutes': m}));
  }

  Future<void> _stop() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('ফ্রি জোন বন্ধ করবেন?', 'Close the Free Zone?')),
        content: Text(t('লাইনে থাকা খামারিরা ক্রেডিট ফেরত পাবেন। চলমান কল ও কানেক্ট করা চিকিৎসাগুলো খোলা থাকবে।',
            'Waiting farmers get their credit back. Your current call and connected treatments stay open.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('না', 'No'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('বন্ধ করুন', 'Close'))),
        ],
      ),
    );
    if (yes == true) await _run(() => widget.api.request('DELETE', '$_base/session'));
  }

  Future<void> _call(String consultationId, {bool video = true}) => startTelemedCall(
    context,
    request: widget.api.telemedRequest,
    download: widget.api.telemedDownload,
    english: en,
    consultationId: consultationId,
    video: video,
  );

  Future<void> _chat(String consultationId) => openConsultationChat(
    context,
    request: widget.api.telemedRequest,
    download: widget.api.telemedDownload,
    english: en,
    consultationId: consultationId,
  );

  Future<void> _connectNext(String? entryId) async {
    final r = await _run(() => widget.api.request('POST', '$_base/connect', body: {if (entryId != null) 'entryId': entryId}));
    final id = r?['consultationId']?.toString();
    if (id != null && id.isNotEmpty && mounted) {
      try {
        await _call(id);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('কল শুরু হয়নি। কার্ড থেকে আবার কল দিন বা চ্যাট করুন।', 'The call did not start. Call again or chat from the card.'))));
        }
      }
      await _load(quiet: true);
    }
  }

  Future<void> _complete(Json entry) async {
    final notes = TextEditingController();
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('চিকিৎসা সম্পন্ন করবেন?', 'Complete the treatment?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t('প্রেসক্রিপশন বা পরামর্শ চ্যাটে দিয়ে থাকলে সম্পন্ন করুন। খামারির ক্রেডিট খরচ হবে এবং তিনি রেটিং দিতে পারবেন।',
                'Complete after you have given advice or a prescription in the chat. The farmer\u2019s credit is used and they can rate you.')),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              maxLines: 3,
              maxLength: 2000,
              decoration: InputDecoration(labelText: t('নিজের নোট (ঐচ্ছিক)', 'Private note (optional)'), border: const OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('এখন না', 'Not now'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('সম্পন্ন', 'Complete'))),
        ],
      ),
    );
    final text = notes.text;
    notes.dispose();
    if (yes == true) {
      await _run(() => widget.api.request('POST', '$_base/entries/${entry['id']}/complete', body: {if (text.trim().isNotEmpty) 'notes': text.trim()}));
    }
  }

  Future<void> _park(Json entry) => _run(() => widget.api.request('POST', '$_base/entries/${entry['id']}/park'));

  Future<void> _noShow(Json entry) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('খামারি সাড়া দেননি?', 'Farmer did not answer?')),
        content: Text(t('নো-শো দিলে এই চিকিৎসা বন্ধ হবে এবং পরের জনকে নিতে পারবেন।', 'This closes the treatment so you can take the next farmer.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('না', 'No'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('নো-শো', 'No-show'))),
        ],
      ),
    );
    if (yes == true) await _run(() => widget.api.request('POST', '$_base/entries/${entry['id']}/no-show'));
  }

  void _showIntake(Json e) {
    final photos = (e['intakePhotoUrls'] as List? ?? []).map((x) => '$x').toList();
    final customer = map(e['customer']);
    final animal = map(e['animal']);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${customer['name'] ?? ''}', style: Theme.of(c).textTheme.titleLarge),
              if (customer['village'] != null) Text('${customer['village']}', style: Theme.of(c).textTheme.bodySmall),
              if (animal.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${t('প্রাণী', 'Animal')}: ${en ? animal['speciesEn'] : animal['speciesBn']} ${animal['name'] ?? animal['tagNumber'] ?? ''}'),
              ],
              const SizedBox(height: 12),
              Text(t('সমস্যার বিবরণ', 'Problem'), style: Theme.of(c).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text('${e['intakeText'] ?? t('লেখা নেই', 'No text')}'),
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final p in photos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(abs(p), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(height: 40)),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoStrip(Json e) {
    final photos = (e['intakePhotoUrls'] as List? ?? []).map((x) => '$x').toList();
    if (photos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          for (final p in photos.take(4))
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(abs(p), width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 44, height: 44)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
  );

  Widget _onCallCard(Json e) {
    final scheme = Theme.of(context).colorScheme;
    final customer = map(e['customer']);
    final consultationId = '${e['consultationId'] ?? ''}';
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary, child: const Icon(Icons.person)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${customer['name'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(t('এখন কলে • কানেক্ট হয়েছেন', 'On your call now'), style: TextStyle(color: scheme.onPrimaryContainer)),
                    ],
                  ),
                ),
                IconButton(onPressed: () => _showIntake(e), icon: const Icon(Icons.description_outlined), tooltip: t('বিবরণ', 'Details')),
              ],
            ),
            if ('${e['intakeText'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${e['intakeText']}', maxLines: 3, overflow: TextOverflow.ellipsis),
              ),
            _photoStrip(e),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy || consultationId.isEmpty ? null : () => _call(consultationId),
                    icon: const Icon(Icons.videocam_outlined),
                    label: Text(t('ভিডিও কল', 'Video call')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy || consultationId.isEmpty ? null : () => _chat(consultationId),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(t('চ্যাট / প্রেসক্রিপশন', 'Chat / Rx')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _complete(e),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(t('চিকিৎসা সম্পন্ন', 'Complete treatment')),
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _busy ? null : () => _park(e),
                    child: Text(t('পেন্ডিং-এ রাখুন (টেক্সটে চলবে)', 'Move to pending (text)'), textAlign: TextAlign.center),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: _busy ? null : () => _noShow(e),
                    child: Text(t('সাড়া দেননি (নো-শো)', 'Did not answer'), textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _waitingTile(Json e, bool canConnect, bool isHead) {
    final customer = map(e['customer']);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showIntake(e),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(radius: 14, child: Text(n(e['position'] ?? ''), style: const TextStyle(fontSize: 12))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${customer['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    if ('${e['intakeText'] ?? ''}'.isNotEmpty)
                      Text('${e['intakeText']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                    _photoStrip(e),
                  ],
                ),
              ),
              if (isHead)
                FilledButton(
                  onPressed: canConnect && !_busy ? () => _connectNext('${e['id']}') : null,
                  child: Text(t('কানেক্ট', 'Connect')),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pendingTile(Json e) {
    final customer = map(e['customer']);
    final consultationId = '${e['consultationId'] ?? ''}';
    final m = left(e['expiresAt']);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('${customer['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.schedule, size: 16),
                  label: Text(t('বাকি ${minutes(m)}', '${minutes(m)} left')),
                ),
              ],
            ),
            Text(
              t('কানেক্ট হয়েছিল, সম্পন্ন হয়নি। সময় শেষ হলে খামারির ক্রেডিট ফেরত যাবে।', 'Connected but not finished. The credit goes back when time runs out.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy || consultationId.isEmpty ? null : () => _chat(consultationId),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(t('উত্তর দিন', 'Reply')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _complete(e),
                    child: Text(t('সম্পন্ন', 'Complete')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _closedView(Json d) {
    final access = map(d['access']);
    final allowed = access['allowed'] == true;
    final options = (d['durationOptions'] as List? ?? []).whereType<num>().map((e) => e.toInt()).toList();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                CircleAvatar(radius: 34, backgroundColor: scheme.surfaceContainerHighest, child: Icon(Icons.volunteer_activism_outlined, size: 32, color: scheme.primary)),
                const SizedBox(height: 12),
                Text(t('আপনার ফ্রি জোন এখন বন্ধ', 'Your Free Zone is closed'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  allowed
                      ? t('চালু করলে খামারিরা আপনার লাইনে যোগ দিতে পারবেন।', 'Open it and farmers can join your queue.')
                      : '${access['reason'] ?? t('অনুমতি নেই।', 'Not allowed.')}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: allowed ? null : scheme.error),
                ),
              ],
            ),
          ),
        ),
        if (allowed) ...[
          _section(t('কতক্ষণের জন্য চালু করবেন?', 'For how long?')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in options)
                ChoiceChip(
                  label: Text(minutes(o)),
                  selected: _minutes == o,
                  onSelected: (_) => setState(() => _minutes = o),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                t('• একবারে একজনের সাথে ভিডিও কলে থাকবেন, বাকিরা লাইনে অপেক্ষা করবেন\n'
                    '• সময় শেষ হলে নতুন কেউ ঢুকতে পারবে না; চলমান কল চলবে\n'
                    '• কানেক্ট করা চিকিৎসা ${n(d['pendingMaxHours'] ?? 72)} ঘণ্টার মধ্যে সম্পন্ন করুন\n'
                    '• ফ্রি জোনের রেটিং আপনার সার্বিক রেটিংয়ে বাড়তি গুরুত্ব পায়',
                    '• One farmer on the video call at a time; the rest wait in line\n'
                    '• When time is up nobody new can join; your current call continues\n'
                    '• Finish connected treatments within ${d['pendingMaxHours'] ?? 72} hours\n'
                    '• Free Zone ratings carry extra weight in your overall rating'),
                style: const TextStyle(height: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || _minutes == null ? null : _start,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(_minutes == null ? t('ফ্রি জোন চালু করুন', 'Open Free Zone') : t('${minutes(_minutes!)}-এর জন্য ফ্রি জোন চালু করুন', 'Open Free Zone for ${minutes(_minutes!)}')),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final scheme = Theme.of(context).colorScheme;
    final session = d == null ? null : (d['session'] is Map ? map(d['session']) : null);
    final onCall = d == null || d['onCall'] is! Map ? null : map(d['onCall']);
    final waiting = list(d?['waiting']);
    final pending = list(d?['pending']);
    final stats = map(d?['stats']);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('ফ্রি জোন', 'Free Zone')),
        actions: [IconButton(onPressed: _busy ? null : () => _load(), icon: const Icon(Icons.refresh))],
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
      ),
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: _load, child: Text(t('আবার চেষ্টা করুন', 'Try again'))),
                        ],
                      ),
                    ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  if (d['enabled'] == false)
                    Card(
                      color: scheme.errorContainer,
                      child: Padding(padding: const EdgeInsets.all(14), child: Text(t('ফ্রি জোন এখন অ্যাডমিন থেকে বন্ধ আছে।', 'Free Zone is switched off by the admin.'))),
                    ),
                  if (session == null)
                    _closedView(d)
                  else ...[
                    Card(
                      color: scheme.primary,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t('ফ্রি জোন চালু আছে', 'Free Zone is open'), style: TextStyle(color: scheme.onPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                                  Text(t('বাকি সময়: ${minutes(left(session['endsAt']))}', 'Time left: ${minutes(left(session['endsAt']))}'), style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.85))),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(foregroundColor: scheme.onPrimary, side: BorderSide(color: scheme.onPrimary.withValues(alpha: 0.6))),
                              onPressed: _busy ? null : _stop,
                              child: Text(t('বন্ধ করুন', 'Close')),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _section(t('এখন কলে', 'On the call now')),
                    if (onCall != null)
                      _onCallCard(onCall)
                    else
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(waiting.isEmpty ? t('লাইনে এখন কেউ নেই। খামারিরা যোগ দিলে এখানে দেখাবে।', 'Nobody is waiting yet.') : t('পরের খামারিকে কানেক্ট করুন — কানেক্ট করলেই ভিডিও কল শুরু হবে।', 'Connect the next farmer — the video call starts right away.')),
                              if (waiting.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: _busy ? null : () => _connectNext('${waiting.first['id']}'),
                                  icon: const Icon(Icons.call_made_rounded),
                                  label: Text(t('পরের জনকে কানেক্ট করুন', 'Connect the next farmer')),
                                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    _section(t('অপেক্ষমাণ (${n(waiting.length)})', 'Waiting (${waiting.length})')),
                    if (waiting.isEmpty)
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(t('কেউ অপেক্ষায় নেই।', 'Nobody waiting.'), style: Theme.of(context).textTheme.bodySmall))
                    else
                      for (var i = 0; i < waiting.length; i++) _waitingTile(waiting[i], onCall == null, i == 0),
                  ],
                  if (pending.isNotEmpty) ...[
                    _section(t('অসম্পন্ন চিকিৎসা — উত্তর বাকি (${n(pending.length)})', 'Unfinished — reply needed (${pending.length})')),
                    for (final p in pending) _pendingTile(p),
                  ],
                  _section(t('আপনার অবদান', 'Your contribution')),
                  Row(
                    children: [
                      Expanded(
                        child: Card(
                          child: ListTile(
                            title: Text(n(stats['completedLast24h'] ?? 0), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                            subtitle: Text(t('গত ২৪ ঘণ্টায় সম্পন্ন', 'Completed in 24 h')),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Card(
                          child: ListTile(
                            title: Text(n(stats['points'] ?? 0), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                            subtitle: Text(t('মোট পয়েন্ট', 'Total points')),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
