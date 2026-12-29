/// Species-aware question forms: the doctor confirms/changes the animal's species, builds a
/// question form from the bank (already filtered to that species group and to what is already
/// known), sends it, and the patient answers one question at a time with a local draft that
/// survives leaving the app. Networking is injected by the host app, the same way as the rest
/// of this package (see [CareRequest]).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'prescription_care.dart';

/// Structurally the same shape as `TelemedJson`/`TelemedRequest` in telemed_mobile.dart — Dart
/// function-type aliases are non-nominal, so the host app's existing `widget.request` can be
/// passed here without any adapter.
typedef CareJson = Map<String, dynamic>;
typedef CareRequest = Future<CareJson> Function(
  String method,
  String path, [
  CareJson? body,
]);

const int _maxQuestions = 25;

String _t(bool english, String bn, String en) => english ? en : bn;

String _typeLabel(bool english, String type) => switch (type) {
  'single' => _t(english, 'বাছাই', 'Choice'),
  'multi' => _t(english, 'একাধিক', 'Multi-choice'),
  'number' => _t(english, 'সংখ্যা', 'Number'),
  _ => _t(english, 'লেখা', 'Text'),
};

/// Whether an answer trips the bank item's admin-set "notable" rule. Mirrors
/// `isFlaggedAnswer` in the backend's prescription-data.ts; kept in sync by hand since the
/// rule travels with the sent form's own copy of the question (so it never depends on the
/// bank, or a network call, by the time the doctor is reading answers).
bool _isFlagged(CareJson question, Object? answer) {
  final flags = question['flags'];
  if (flags is! Map) return false;
  final type = question['type'];
  if (type == 'single' || type == 'multi') {
    final options = (flags['options'] as List?)?.whereType<String>().toSet();
    if (options == null || options.isEmpty) return false;
    final given = answer is List
        ? answer.whereType<String>()
        : answer is String
        ? [answer]
        : const <String>[];
    return given.any(options.contains);
  }
  if (type == 'number' && answer is num) {
    final above = flags['above'];
    final below = flags['below'];
    if (above is num && answer > above) return true;
    if (below is num && answer < below) return true;
  }
  return false;
}

String _answerText(bool english, CareJson question, Object? answer) {
  if (answer == null) return '';
  if (answer is List) return answer.whereType<String>().join('، ');
  if (answer is num) {
    final unit = question['unit']?.toString();
    final n = answer == answer.roundToDouble()
        ? answer.toInt().toString()
        : answer.toString();
    return unit != null && unit.isNotEmpty ? '$n $unit' : n;
  }
  return answer.toString();
}

/// Doctor-only: confirm or change the species for one consultation. Shows the live animal
/// catalog, grouped the same way the question bank is; changing it keeps every earlier
/// questionnaire and its answers untouched (they carry their own copy of the questions) and
/// tells the patient in the chat. Returns true if the species was changed.
Future<bool> showDoctorSpeciesSheet(
  BuildContext context, {
  required CareRequest request,
  required bool english,
  required String consultationId,
  String? currentSpeciesCode,
  String? currentSpeciesLabel,
  void Function(String code, String label)? onChanged,
}) async {
  final changed = await showModalBottomSheet<({String code, String label})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _DoctorSpeciesSheet(
      request: request,
      english: english,
      consultationId: consultationId,
      currentSpeciesCode: currentSpeciesCode,
      currentSpeciesLabel: currentSpeciesLabel,
    ),
  );
  if (changed == null) return false;
  onChanged?.call(changed.code, changed.label);
  return true;
}

class _DoctorSpeciesSheet extends StatefulWidget {
  const _DoctorSpeciesSheet({
    required this.request,
    required this.english,
    required this.consultationId,
    this.currentSpeciesCode,
    this.currentSpeciesLabel,
  });
  final CareRequest request;
  final bool english;
  final String consultationId;
  final String? currentSpeciesCode;
  final String? currentSpeciesLabel;
  @override
  State<_DoctorSpeciesSheet> createState() => _DoctorSpeciesSheetState();
}

class _DoctorSpeciesSheetState extends State<_DoctorSpeciesSheet> {
  List<CareJson> species = [];
  bool loading = true, busy = false;
  String? error;
  String? picked;
  String t(String bn, String en) => _t(widget.english, bn, en);

  @override
  void initState() {
    super.initState();
    picked = widget.currentSpeciesCode;
    load();
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final data = await widget.request('GET', '/api/telemed/animal-catalog');
      if (!mounted) return;
      setState(
        () => species = (data['species'] as List? ?? [])
            .whereType<Map>()
            .map(CareJson.from)
            .toList(),
      );
    } catch (_) {
      if (mounted)
        setState(
          () => error = t(
            'প্রজাতির তালিকা পাওয়া যায়নি।',
            'Could not load species.',
          ),
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> confirm() async {
    final code = picked;
    if (code == null || busy) return;
    if (code == widget.currentSpeciesCode) {
      Navigator.pop(context);
      return;
    }
    setState(() => busy = true);
    try {
      await widget.request(
        'POST',
        '/api/telemed/service/${widget.consultationId}/species',
        {'species': code},
      );
      if (mounted) Navigator.pop(context, (
        code: code,
        label: species.where((s) => s['code'] == code).firstOrNull?['label']?.toString() ?? code,
      ));
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('প্রজাতি বদলানো যায়নি।', 'Could not change species.'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final scheme = TelemedTheme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(4)),
            )),
            const SizedBox(height: 12),
            Text(
              t('প্রজাতি নিশ্চিত করুন', 'Confirm species'),
              style: TelemedTheme.of(context).textTheme.titleLarge,
            ),
            if ((widget.currentSpeciesLabel ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                t(
                  'রোগী বেছেছেন: ${widget.currentSpeciesLabel}',
                  'Patient picked: ${widget.currentSpeciesLabel}',
                ),
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              Column(children: [
                Text(error!, style: TextStyle(color: scheme.error)),
                TextButton(onPressed: load, child: Text(t('আবার চেষ্টা করুন', 'Retry'))),
              ])
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 520 ? 4 : 3;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: species.length,
                    itemBuilder: (context, index) {
                      final s = species[index];
                      final code = s['code']?.toString();
                      final selected = picked == code;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: s['label']?.toString() ?? '',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() => picked = code),
                          child: Ink(
                            decoration: BoxDecoration(
                              color: selected
                                  ? scheme.primaryContainer
                                  : scheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                  radius: 17,
                                  backgroundColor: scheme.secondaryContainer,
                                  foregroundColor: scheme.onSecondaryContainer,
                                  child: Text(
                                    (s['label']?.toString() ?? '?')
                                        .characters
                                        .first,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s['label']?.toString() ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected ? scheme.primary : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(TelemedTokens.spaceMD),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                        Icons.warning_amber_outlined,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t(
                        'বদলালে প্রশ্নের তালিকা নতুন প্রজাতি অনুযায়ী হবে। আগে পাঠানো প্রশ্নপত্র ও উত্তর অপরিবর্তিত থাকবে। রোগী নোটিফিকেশন পাবেন।',
                        'Changing it updates which questions you can send; earlier forms and answers stay as they were. The patient is notified.',
                      ),
                      style: TelemedTheme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSecondaryContainer, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.pop(context),
                    child: Text(t('বাতিল', 'Cancel')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: (busy || picked == null) ? null : confirm,
                    child: busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(t('প্রজাতি বদলান', 'Change species')),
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

/// Doctor-side: build a question form for one consultation from the species-filtered bank, and
/// send it. Shows the current species with a "বদলান" action (opens [showDoctorSpeciesSheet]) so
/// the doctor never has to leave this page to correct it first.
class TelemedQuestionnaireBuilderPage extends StatefulWidget {
  const TelemedQuestionnaireBuilderPage({
    super.key,
    required this.request,
    required this.english,
    required this.consultationId,
    this.speciesCode,
    this.speciesLabel,
    this.patientName,
  });
  final CareRequest request;
  final bool english;
  final String consultationId;
  final String? speciesCode;
  final String? speciesLabel;
  final String? patientName;
  @override
  State<TelemedQuestionnaireBuilderPage> createState() =>
      _TelemedQuestionnaireBuilderPageState();
}

class _TelemedQuestionnaireBuilderPageState
    extends State<TelemedQuestionnaireBuilderPage> {
  bool loading = true, sending = false, preview = false;
  bool allRequired = false;
  String? error;
  String? speciesCode;
  String? speciesLabel;
  /// Question-bank group of the animal's species (dog, cattle ...). Sent with the doctor's own saved
  /// questions so a question written for a dog is not offered on a goat consultation.
  String? planGroup;
  List<CareJson> categories = [];
  List<CareJson> sets = [];
  Map<String, CareJson> byCode = {};
  Set<String> selected = {};
  final title = TextEditingController();
  final note = TextEditingController();
  String t(String bn, String en) => _t(widget.english, bn, en);

  @override
  void initState() {
    super.initState();
    speciesCode = widget.speciesCode;
    speciesLabel = widget.speciesLabel;
    load();
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      List<String> known = [];
      String? sex;
      try {
        final summary = await widget.request(
          'GET',
          '/api/telemed/service/${widget.consultationId}/patient-summary',
        );
        known = (summary['answers'] as Map? ?? {}).keys.cast<String>().toList();
        // Milk and pregnancy questions are marked FEMALE in the bank. Without the animal's sex they
        // would be offered for a bull or a male dog, so pass it whenever the summary knows it.
        final animal = summary['animal'] is Map ? summary['animal'] as Map : const {};
        final answers = (summary['answers'] as Map? ?? const {});
        final rawSex = (animal['sex'] ?? answers['g_sex'] ?? answers['sex'])
            ?.toString()
            .trim() ??
            '';
        final upper = rawSex.toUpperCase();
        sex = upper == 'MALE' || rawSex == 'পুরুষ'
            ? 'MALE'
            : upper == 'FEMALE' || rawSex == 'স্ত্রী' || rawSex == 'মহিলা'
            ? 'FEMALE'
            : null;
      } catch (_) {
        // Patient-summary is a convenience lookup; a form can still be built without it.
      }
      final query = <String>[
        if (speciesCode != null)
          'species=${Uri.encodeQueryComponent(speciesCode!)}',
        'known=${known.join(',')}',
        if (sex != null) 'sex=$sex',
      ].join('&');
      final plan = await widget.request('GET', '/api/telemed/question-plan?$query');
      if (speciesCode != null && speciesLabel == null) {
        try {
          final catalog = await widget.request('GET', '/api/telemed/animal-catalog');
          final match = (catalog['species'] as List? ?? [])
              .whereType<Map>().where((s) => s['code'] == speciesCode).firstOrNull;
          speciesLabel = match?['label']?.toString();
        } catch (_) {
          // The plan remains usable if the catalog label is unavailable.
        }
      }
      final cats = (plan['categories'] as List? ?? [])
          .whereType<Map>()
          .map(CareJson.from)
          .toList();
      final map = <String, CareJson>{};
      for (final c in cats) {
        for (final item in (c['questions'] as List? ?? []).whereType<Map>()) {
          map[item['code'] as String] = CareJson.from(item);
        }
      }
      if (mounted)
        setState(() {
          categories = cats;
          byCode = map;
          planGroup = plan['group']?.toString();
          sets = (plan['sets'] as List? ?? [])
              .whereType<Map>()
              .map(CareJson.from)
              .toList();
        });
    } catch (caught) {
      if (mounted)
        setState(
          () => error = careOffline(caught)
              ? t(
                  'ইন্টারনেট সংযোগ নেই। সংযোগ ফিরে এলে আবার চেষ্টা করুন।',
                  'No internet connection. Retry when you are back online.',
                )
              : t(
                  'প্রশ্নের তালিকা পাওয়া যায়নি। আবার চেষ্টা করুন।',
                  'Could not load the questions. Please retry.',
                ),
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> changeSpecies() async {
    final changed = await showDoctorSpeciesSheet(
      context,
      request: widget.request,
      english: widget.english,
      consultationId: widget.consultationId,
      currentSpeciesCode: speciesCode,
      currentSpeciesLabel: speciesLabel,
      onChanged: (code, label) {
        speciesCode = code;
        speciesLabel = label;
      },
    );
    if (changed && mounted) {
      setState(() {
        selected.clear();
      });
      await load();
    }
  }

  void toggleSet(CareJson set) {
    final codes = (set['itemCodes'] as List? ?? []).whereType<String>();
    final allIn = codes.every(selected.contains);
    setState(() {
      for (final c in codes) {
        if (!byCode.containsKey(c)) continue;
        if (allIn) {
          selected.remove(c);
        } else if (selected.length < _maxQuestions) {
          selected.add(c);
        }
      }
    });
  }

  void toggle(String code) {
    setState(() {
      if (!selected.remove(code) && selected.length < _maxQuestions) {
        selected.add(code);
      }
    });
  }

  /// A question the doctor writes here, which the bank does not have. Keeping it is optional: the
  /// doctor may save it for the next consultation of the same species group, or use it once.
  Future<void> addOwnQuestion() async {
    final created = await showDialog<CareJson>(
      context: context,
      builder: (_) => _OwnQuestionDialog(
        english: widget.english,
        request: widget.request,
        groupCode: planGroup,
        groupLabel: speciesLabel,
      ),
    );
    if (created == null || !mounted) return;
    setState(() {
      final code = created['code'] as String;
      byCode[code] = created;
      final index = categories.indexWhere((c) => c['code'] == 'my_questions');
      if (index >= 0) {
        final list = categories[index]['questions'];
        if (list is List) list.add(created);
      } else {
        categories.insert(0, CareJson.from({
          'code': 'my_questions',
          'title': t('আমার নিজের প্রশ্ন', 'My own questions'),
          'questions': [created],
        }));
      }
      if (selected.length < _maxQuestions) selected.add(code);
    });
  }

  Future<void> send() async {
    if (selected.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      final questions = [
        for (final code in selected)
          if (byCode[code] case final q?)
            {
              'id': code,
              if ((q['key'] as String?)?.isNotEmpty == true) 'key': q['key'],
              'text': q['text'],
              'type': q['type'],
              'required': allRequired,
              if (q['type'] == 'single' || q['type'] == 'multi')
                'options': q['options'],
              if (q['type'] == 'number' &&
                  (q['unit'] as String?)?.isNotEmpty == true)
                'unit': q['unit'],
              if (q['flags'] != null) 'flags': q['flags'],
            },
      ];
      final chosenTitle = title.text.trim().isEmpty
          ? t('প্রশ্নপত্র', 'Question form')
          : title.text.trim();
      await widget.request(
        'POST',
        '/api/telemed/service/${widget.consultationId}/questionnaires',
        {'title': chosenTitle, 'questions': questions,
          if (note.text.trim().isNotEmpty) 'note': note.text.trim()},
      );
      if (mounted) Navigator.pop(context, true);
    } catch (caught) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              careOffline(caught)
                  ? t(
                      'ইন্টারনেট সংযোগ নেই। সংযোগ ফিরে এলে আবার পাঠান।',
                      'No internet connection. Send again when you are back online.',
                    )
                  : t(
                      'সার্ভার প্রশ্নপত্রটি নেয়নি। আবার চেষ্টা করুন।',
                      'The server did not accept the form. Please retry.',
                    ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final scheme = TelemedTheme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: widget.patientName != null && !preview ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('প্রশ্নপত্র পাঠান', 'Send questionnaire')),
          Text([widget.patientName, speciesLabel].whereType<String>().join(' · '), style: TelemedTheme.of(context).textTheme.labelSmall),
        ]) : Text(
          preview
              ? t('পাঠানোর আগে দেখুন', 'Review before sending')
              : t('প্রশ্নপত্র তৈরি', 'Build question form'),
        ),
        leading: preview
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => preview = false),
              )
            : const BackButton(),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(error!),
              TextButton(onPressed: load, child: Text(t('আবার চেষ্টা করুন', 'Retry'))),
            ]))
          : preview
          ? _buildPreview(scheme)
          : _buildSelector(scheme),
    );
  }

  /// One horizontally scrollable row of quick-set cards (R9): the species guide first and highlighted,
  /// each card showing its icon, title and how many of its questions apply to this animal.
  Widget _quickSetRow(ColorScheme scheme) {
    final guideIndex = sets.indexWhere((s) {
      final title = (s['title']?.toString() ?? '').toLowerCase();
      return title.contains('নির্দেশিকা') || title.contains('guide');
    });
    final ordered = <int>[
      if (guideIndex >= 0) guideIndex,
      for (var i = 0; i < sets.length; i++) if (i != guideIndex) i,
    ];
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: ordered.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, position) {
          final index = ordered[position];
          final s = sets[index];
          final codes = (s['itemCodes'] as List? ?? []).whereType<String>().toList();
          final isGuide = index == guideIndex;
          final isSelected = codes.isNotEmpty && codes.every(selected.contains);
          final count = codes.where(byCode.containsKey).length;
          final fill = isSelected ? scheme.primaryContainer : (isGuide ? scheme.secondaryContainer : scheme.surface);
          final fg = isSelected ? scheme.onPrimaryContainer : (isGuide ? scheme.onSecondaryContainer : scheme.onSurface);
          return SizedBox(
            width: 168,
            child: Material(
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                side: BorderSide(color: isGuide ? scheme.primary : scheme.outlineVariant),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                onTap: () => toggleSet(s),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Icon(isGuide ? Icons.menu_book : (isSelected ? Icons.check_circle : Icons.playlist_add_check), color: fg),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s['title']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: fg)),
                      Text(t('${count} প্রশ্ন', '$count questions'),
                        style: TextStyle(fontSize: 11, color: isGuide || isSelected ? fg : scheme.onSurfaceVariant)),
                    ]),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
  Widget _buildSelector(ColorScheme scheme) {
    return Column(
      children: [
        _speciesBar(scheme),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            children: [
              _infoBanner(scheme),
              const SizedBox(height: 10),
              if (sets.isNotEmpty) ...[
                Text(
                  t('দ্রুত সেট', 'Quick sets'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                _quickSetRow(scheme),
                const SizedBox(height: 10),
              ],
              Text(t('প্রশ্ন বাছুন', 'Select questions'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: addOwnQuestion,
                  icon: const Icon(Icons.edit_note),
                  label: Text(t('নিজের প্রশ্ন যোগ করুন', 'Add my own question')),
                ),
              ),
              const SizedBox(height: 4),
              if (categories.isEmpty)
                Text(t('এই প্রজাতির জন্য প্রশ্ন নেই।', 'No questions for this species.')),
              for (var i = 0; i < categories.length; i++)
                _categoryTile(categories[i], scheme, initiallyExpanded: i < 2),
            ],
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.all(TelemedTokens.spaceLG),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t('${selected.length} নির্বাচিত · সর্বোচ্চ $_maxQuestionsটি', '${selected.length} selected · maximum $_maxQuestions')),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: selected.isEmpty ? null : () => setState(() => preview = true),
              child: Text(t('পাঠানোর আগে দেখুন', 'Review before sending')))),
          ]),
        ),
      ],
    );
  }

  Widget _speciesBar(ColorScheme scheme) {
    return Material(
      color: scheme.surface,
      child: InkWell(
        onTap: changeSpecies,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.pets, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  speciesLabel == null
                      ? t('প্রজাতি জানা নেই', 'Species not set')
                      : t('প্রজাতি: $speciesLabel', 'Species: $speciesLabel'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                speciesCode == null
                    ? t('বাছাই করুন', 'Pick')
                    : t('বদলান', 'Change'),
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoBanner(ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 18,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t(
                'প্রাণীর পরিচিত তথ্য থাকলে তা আবার জিজ্ঞাসা হবে না।',
                'Known animal details are not asked again.',
              ),
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(CareJson c, ColorScheme scheme, {required bool initiallyExpanded}) {
    final questions = (c['questions'] as List? ?? []).whereType<Map>().toList();
    final count = questions.where((q) => selected.contains(q['code'])).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        title: Text(
          c['title']?.toString() ?? '',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(t('$countটি', '$count')),
          const Icon(Icons.expand_more),
        ]),
        children: [
          for (final q in questions) ...[
            CheckboxListTile(
              value: selected.contains(q['code']),
              onChanged: (_) => toggle(q['code'] as String),
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(q['text']?.toString() ?? '',
                style: TelemedTheme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5)),
            ),
            const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(ColorScheme scheme) {
    final chosen = [
      for (final code in selected)
        if (byCode[code] case final q?) q,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            children: [
              TextField(
                controller: title,
                decoration: InputDecoration(
                  labelText: t('প্রশ্নপত্রের নাম', 'Form title'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                maxLines: 3,
                maxLength: 300,
                decoration: InputDecoration(
                  counterText: '',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  labelText: t(
                    'রোগীর জন্য বার্তা (ঐচ্ছিক)',
                    'Note for the patient (optional)',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                color: scheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            label: Text(
                              t(
                                '${chosen.length}টি প্রশ্ন',
                                '${chosen.length} questions',
                              ),
                            ),
                          ),
                          for (final type in ['single', 'multi', 'number', 'text'])
                            if (chosen.any((q) => q['type'] == type))
                              Chip(label: Text(
                                '${chosen.where((q) => q['type'] == type).length} ${_typeLabel(widget.english, type)}',
                              )),
                        ],
                      ),
                      const Divider(),
                      for (var i = 0; i < chosen.length && i < 5; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 12,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  chosen[i]['text']?.toString() ?? '',
                                ),
                              ),
                              Chip(
                                label: Text(
                                  _typeLabel(
                                    widget.english,
                                    chosen[i]['type']?.toString() ?? 'text',
                                  ),
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ),
                        if (i < chosen.length - 1 && i < 4) const Divider(height: 1),
                      ],
                      if (chosen.length > 5)
                        Text(t('… আরও ${chosen.length - 5}টি', '… ${chosen.length - 5} more')),
                    ],
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: allRequired,
                onChanged: (value) => setState(() => allRequired = value),
                title: Text(t('সব প্রশ্নের উত্তর আবশ্যিক', 'Require all answers')),
                subtitle: Text(t('বন্ধ থাকলে রোগী এড়িয়ে যেতে পারবেন', 'When off, the patient may skip questions')),
              ),
            ],
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.all(TelemedTokens.spaceLG),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: sending ? null : send,
            icon: sending
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(t('রোগীকে পাঠান', 'Send to patient')),
          )),
        ),
      ],
    );
  }
}

/// Writes one question that the bank does not have.
///
/// Two ways out: use it once on this form, or keep it for later consultations of the same species
/// group. Keeping it stores it under the doctor's own account only — the shared bank is unchanged,
/// and no other doctor sees it.
class _OwnQuestionDialog extends StatefulWidget {
  const _OwnQuestionDialog({
    required this.english,
    required this.request,
    required this.groupCode,
    required this.groupLabel,
  });
  final bool english;
  final CareRequest request;
  final String? groupCode;
  final String? groupLabel;
  @override
  State<_OwnQuestionDialog> createState() => _OwnQuestionDialogState();
}

class _OwnQuestionDialogState extends State<_OwnQuestionDialog> {
  final text = TextEditingController();
  final option = TextEditingController();
  final unit = TextEditingController();
  final options = <String>[];
  String type = 'text';
  bool keep = true;
  bool busy = false;
  String? error;
  String t(String bn, String en) => _t(widget.english, bn, en);

  @override
  void dispose() {
    text.dispose();
    option.dispose();
    unit.dispose();
    super.dispose();
  }

  bool get valid =>
      text.text.trim().length >= 3 &&
      (type != 'single' && type != 'multi' || options.length >= 2);

  void addOption() {
    final value = option.text.trim();
    if (value.isEmpty || options.contains(value) || options.length >= 12) return;
    setState(() {
      options.add(value);
      option.clear();
    });
  }

  /// Form-free questions get a code of their own; a saved one uses the tail of its row id, because a
  /// sent form allows 20 characters for a question id.
  Future<void> confirm() async {
    if (!valid || busy) return;
    final body = <String, dynamic>{
      'text': text.text.trim(),
      'type': type,
      if (type == 'single' || type == 'multi') 'options': options,
      if (type == 'number' && unit.text.trim().isNotEmpty) 'unit': unit.text.trim(),
      if (widget.groupCode != null) 'groupCode': widget.groupCode,
    };
    var code = 'm${DateTime.now().millisecondsSinceEpoch}';
    String? rowId;
    if (keep) {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        final saved = await widget.request('POST', '/api/telemed/my-questions', body);
        rowId = saved['id']?.toString();
        if (rowId != null && rowId.length > 12) {
          code = 'dq${rowId.substring(rowId.length - 12)}';
        }
      } catch (_) {
        if (!mounted) return;
        setState(() {
          busy = false;
          error = t('সংরক্ষণ করা যায়নি। প্রশ্নটি শুধু এই ফর্মে যোগ করতে পারেন।',
            'Could not save it. You can still add it to this form only.');
        });
        return;
      }
    }
    if (!mounted) return;
    Navigator.pop(context, <String, dynamic>{
      'code': code,
      'text': body['text'],
      'type': type,
      if (type == 'single' || type == 'multi') 'options': options,
      if (body['unit'] != null) 'unit': body['unit'],
      'key': null,
      'flags': null,
      if (rowId != null) 'doctorQuestionId': rowId,
    });
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: (context) {
      final scheme = TelemedTheme.of(context).colorScheme;
      return AlertDialog(
        title: Text(t('নিজের প্রশ্ন যোগ করুন', 'Add my own question')),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: text, maxLength: 200, maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: t('প্রশ্ন', 'Question'), counterText: '',
                  border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              Text(t('উত্তরের ধরন', 'Answer type'), style: TelemedTheme.of(context).textTheme.labelMedium),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final kind in ['text', 'single', 'multi', 'number'])
                  ChoiceChip(label: Text(_typeLabel(widget.english, kind)), selected: type == kind,
                    onSelected: (_) => setState(() => type = kind)),
              ]),
              if (type == 'single' || type == 'multi') ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(controller: option, maxLength: 60,
                    onSubmitted: (_) => addOption(),
                    decoration: InputDecoration(labelText: t('বিকল্প লিখুন', 'Add an option'), counterText: '',
                      border: const OutlineInputBorder()))),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(onPressed: addOption, tooltip: t('যোগ করুন', 'Add'),
                    icon: const Icon(Icons.add)),
                ]),
                if (options.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final value in options)
                      InputChip(label: Text(value),
                        onDeleted: () => setState(() => options.remove(value))),
                  ])),
                if (options.length < 2) Padding(padding: const EdgeInsets.only(top: 6),
                  child: Text(t('কমপক্ষে ২টি বিকল্প দিন', 'Add at least two options'),
                    style: TextStyle(color: scheme.error))),
              ],
              if (type == 'number') ...[
                const SizedBox(height: 12),
                TextField(controller: unit, maxLength: 20,
                  decoration: InputDecoration(labelText: t('একক (কেজি, °ফা, দিন)', 'Unit (kg, °F, days)'),
                    counterText: '', border: const OutlineInputBorder())),
              ],
              const SizedBox(height: 6),
              CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                value: keep, onChanged: (v) => setState(() => keep = v == true),
                title: Text(t('পরে ব্যবহারের জন্য সংরক্ষণ', 'Save for later use'), style: TelemedTheme.of(context).textTheme.bodyMedium),
                subtitle: Text(widget.groupCode == null
                  ? t('প্রজাতি জানা না থাকলে সংরক্ষণ সব প্রজাতিতে দেখাবে', 'Without a species, it is offered for every species')
                  : t('পরের বার ${widget.groupLabel ?? ''} দেখালে এটি পাবেন', 'It will be offered next time for ${widget.groupLabel ?? ''}'),
                  style: TelemedTheme.of(context).textTheme.labelSmall)),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 6),
                child: Text(error!, style: TextStyle(color: scheme.error))),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(t('বাতিল', 'Cancel'))),
          FilledButton(onPressed: valid && !busy ? confirm : null,
            child: busy
              ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(t('যোগ করুন', 'Add'))),
        ],
      );
    }),
  );
}

/// One page for both roles, keyed by what the API says: the patient answers one question at a
/// time (with a local draft so leaving mid-way never loses progress), the doctor only ever
/// reads, with notable answers highlighted from each question's own stored flag rule.
class TelemedQuestionnaireAnswerPage extends StatefulWidget {
  const TelemedQuestionnaireAnswerPage({
    super.key,
    required this.request,
    required this.english,
    required this.questionnaireId,
    this.consultationId,
    this.grouped = false,
    this.senderName,
  });
  final CareRequest request;
  final bool english;
  final String questionnaireId;
  final String? consultationId;
  final bool grouped;
  final String? senderName;
  @override
  State<TelemedQuestionnaireAnswerPage> createState() =>
      _TelemedQuestionnaireAnswerPageState();
}

class _TelemedQuestionnaireAnswerPageState
    extends State<TelemedQuestionnaireAnswerPage> {
  bool loading = true, submitting = false, reviewing = false;
  bool draftSaved = false, draftFailed = false;
  int draftRevision = 0;
  String? error;
  CareJson? form;
  List<CareJson> questions = [];
  Map<String, Object?> answers = {};
  int step = 0;
  final Map<String, TextEditingController> _controllers = {};
  String t(String bn, String en) => _t(widget.english, bn, en);

  TextEditingController _ctrl(String id, String initial) =>
      _controllers.putIfAbsent(id, () => TextEditingController(text: initial));

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get draftKey => 'telemed_qdraft_${widget.questionnaireId}';

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await widget.request(
        'GET',
        '/api/telemed/questionnaires/${widget.questionnaireId}',
      );
      final qs = (data['questions'] as List? ?? [])
          .whereType<Map>()
          .map(CareJson.from)
          .toList();
      final given = data['answers'] is Map
          ? CareJson.from(data['answers'] as Map)
          : <String, Object?>{};
      final isAnswered = data['status'] == 'ANSWERED';
      Map<String, Object?> draft = {};
      if (!isAnswered && data['role'] == 'PATIENT') {
        try {
          final prefs = await SharedPreferences.getInstance();
          final raw = prefs.getString(draftKey);
          if (raw != null) {
            final decoded = jsonDecode(raw);
            if (decoded is Map) draft = Map<String, Object?>.from(decoded);
          }
        } catch (_) {
          // A missing/unreadable draft just means starting fresh.
        }
      }
      if (!mounted) return;
      setState(() {
        form = data;
        questions = qs;
        answers = isAnswered ? given : draft;
        reviewing = isAnswered;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error = t(
            'প্রশ্নপত্র পাওয়া যায়নি।',
            'Could not load the form.',
          ),
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> saveDraft() async {
    final revision = ++draftRevision;
    if (mounted) setState(() { draftSaved = false; draftFailed = false; });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(draftKey, jsonEncode(answers));
      if (mounted && revision == draftRevision) setState(() => draftSaved = true);
    } catch (_) {
      if (mounted && revision == draftRevision) setState(() => draftFailed = true);
    }
  }

  Future<bool> clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(draftKey);
    } catch (_) { return false; }
  }

  void setAnswer(String id, Object? value) {
    setState(() => answers[id] = value);
    saveDraft();
  }

  bool get isDoctor => form?['role'] == 'DOCTOR';
  bool get isAnswered => form?['status'] == 'ANSWERED';

  bool hasAnswer(Object? value) => value != null &&
      (value is! String || value.trim().isNotEmpty) &&
      (value is! List || value.isNotEmpty);
  int get answeredCount => questions.where((q) => hasAnswer(answers[q['id']?.toString()])).length;

  Future<bool> confirmExit() async {
    if (reviewing && !isAnswered && !isDoctor) {
      setState(() => reviewing = false);
      return false;
    }
    if (isDoctor || isAnswered || answers.isEmpty) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: TelemedTheme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('এখন বের হবেন?', 'Leave now?'), style: TelemedTheme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text(t('$answeredCountটি উত্তর এই ফোনে সংরক্ষিত আছে। পরে এসে বাকিগুলো দিতে পারবেন। ডাক্তার এখনো উত্তর পাননি।',
                  'Your draft is on this phone. You can return to finish later. Your doctor has not received it yet.'),
                  style: TelemedTheme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5)),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: Text(t('সংরক্ষণ করে বের হন', 'Save and leave'))),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => Navigator.pop(context, 'stay'), child: Text(t('চালিয়ে যান', 'Keep answering'))),
                TextButton(onPressed: () => Navigator.pop(context, 'clear'),
                  style: TextButton.styleFrom(foregroundColor: TelemedTheme.of(context).colorScheme.error),
                  child: Text(t('উত্তর মুছে বের হন', 'Clear answers and leave'))),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == 'clear') {
      final cleared = await clearDraft();
      if (!cleared && mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('খসড়া মোছা যায়নি।', 'Could not clear the draft.'))));
      return cleared;
    }
    if (choice == 'save') {
      await saveDraft();
      return draftSaved && !draftFailed;
    }
    return false;
  }

  Future<void> submit() async {
    if (submitting) return;
    final missing = questions.indexWhere((q) => q['required'] != false &&
        !hasAnswer(answers[q['id']?.toString()]));
    if (missing >= 0 && !isDoctor) {
      setState(() { reviewing = false; step = missing; });
      return;
    }
    setState(() => submitting = true);
    try {
      await widget.request(
        'POST',
        '/api/telemed/questionnaires/${widget.questionnaireId}/answer',
        {'answers': answers},
      );
      await clearDraft();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'জমা দেওয়া যায়নি। আবার চেষ্টা করুন।',
                'Could not submit. Please retry.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmExit() && mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          leading: IconButton(
            tooltip: t('পিছনে', 'Back'),
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              if (await confirmExit() && mounted) Navigator.pop(context);
            },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(isDoctor ? widget.senderName ?? t('উত্তরের সারাংশ', 'Doctor answers') : reviewing && !isAnswered && !isDoctor
                  ? t('উত্তর দেখে জমা দিন', 'Review and submit answers')
                  : t('প্রশ্নপত্র', 'Question form')),
              if (isDoctor && isAnswered)
                Text(t('উত্তর $answeredCountটি · ${questions.length}টির মধ্যে', '$answeredCount of ${questions.length} answered'),
                  style: TelemedTheme.of(context).textTheme.labelSmall)
              else if (reviewing && !isAnswered && !isDoctor)
                Text(t('${questions.length}টির মধ্যে $answeredCountটি উত্তর দেওয়া',
                    '$answeredCount of ${questions.length} answered'), style: TelemedTheme.of(context).textTheme.labelSmall)
              else if (form?['role'] == 'PATIENT')
                Text(widget.senderName == null ? t('ডাক্তারের পাঠানো', 'Sent by your doctor') :
                  t('${widget.senderName}ের পাঠানো', 'Sent by ${widget.senderName}'), style: TelemedTheme.of(context).textTheme.labelSmall),
            ],
          ),
          actions: [
            if (!widget.grouped && !isDoctor && !isAnswered && !reviewing)
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () async {
                  if (await confirmExit() && mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(error!),
                TextButton(onPressed: load, child: Text(t('আবার চেষ্টা করুন', 'Retry'))),
              ]))
            : reviewing && !isDoctor && !isAnswered
            ? _buildPatientReview()
            : isDoctor
            ? _buildDoctorAnswers()
            : isAnswered
            ? _buildReview()
            : widget.grouped ? _buildGroupedQuestions() : _buildQuestion(),
      ),
    );
  }

  Widget _buildPatientReview() {
    final scheme = TelemedTheme.of(context).colorScheme;
    final groups = <String, List<int>>{};
    for (var i = 0; i < questions.length; i++) {
      final name = (questions[i]['categoryTitle'] ?? questions[i]['category'])?.toString() ?? '';
      (groups[name] ??= []).add(i);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
        for (final group in groups.entries) ...[
        Text(group.key.isEmpty ? (form?['title']?.toString() ?? t('প্রশ্নপত্র', 'Question form')) : group.key,
            style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero, color: scheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), side: BorderSide(color: scheme.outlineVariant)),
          child: Column(children: [
            for (final (index, i) in group.value.indexed) ...[
              if (index > 0) const Divider(height: 1),
              InkWell(onTap: () => setState(() { reviewing = false; step = i; }),
                child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
                  Expanded(flex: 3, child: Text(questions[i]['text']?.toString() ?? '',
                      style: TelemedTheme.of(context).textTheme.bodyMedium)),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: Text(
                    hasAnswer(answers[questions[i]['id']?.toString()])
                      ? _answerText(widget.english, questions[i], answers[questions[i]['id']?.toString()])
                      : t('এড়ানো হয়েছে', 'Skipped'),
                    textAlign: TextAlign.end,
                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                  )),
                  Icon(Icons.edit_outlined, size: 18, color: scheme.onSurfaceVariant),
                ]))),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        ],
        Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(
          color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lock_outline, color: scheme.onSecondaryContainer), const SizedBox(width: 8),
            Expanded(child: Text(t('জমা দিলে ডাক্তার সাথে সাথে দেখবেন। জমার পর উত্তর বদলানো যায় না। কিছু বদলাতে চাইলে চ্যাটে ডাক্তারকে জানান।',
              'Your doctor can see the answers when you submit. You cannot change them afterward. Tell your doctor in chat if something needs changing.'),
              style: TextStyle(color: scheme.onSecondaryContainer, height: 1.5))),
          ])),
      ])),
      SafeArea(minimum: const EdgeInsets.all(TelemedTokens.spaceLG), child: FilledButton.icon(
        onPressed: submitting ? null : submit,
        icon: submitting ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
        label: Text(t('জমা দিন', 'Submit')),
      )),
    ]);
  }

  Widget _progress() {
    final scheme = TelemedTheme.of(context).colorScheme;
    final title =
        form?['title']?.toString() ?? t('প্রশ্নপত্র', 'Question form');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TelemedTheme.of(context).textTheme.labelMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${step + 1} / ${questions.length}',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: questions.isEmpty ? 0 : (step + 1) / questions.length,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedQuestions() {
    if (questions.isEmpty) return Center(child: Text(t('কোনো প্রশ্ন নেই।', 'No questions.')));
    final s = TelemedTheme.of(context).colorScheme;
    final q = questions[step];
    final currentAnswered = hasAnswer(answers[q['id']?.toString()]);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 10), child: Column(children: [
        Row(children: [
          Expanded(child: Text('${_digits(step + 1)} / ${_digits(questions.length)} ${t('প্রশ্ন', 'questions')}')),
          Text(draftFailed ? t('সংরক্ষণ ব্যর্থ', 'Save failed') : t('উত্তর সংরক্ষিত হচ্ছে', 'Answers are saved')),
        ]),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: (step + 1) / questions.length, borderRadius: BorderRadius.circular(6)),
      ])),
      Divider(height: 1, color: s.outlineVariant),
      Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = step; i < questions.length && i < step + 3; i++) ...[
            Text('${_digits(i + 1)}. ${questions[i]['text'] ?? ''}', style: TelemedTheme.of(context).textTheme.titleSmall),
            const SizedBox(height: 10),
            if (questions[i]['type'] == 'number')
              TextField(controller: _ctrl(questions[i]['id'].toString(), answers[questions[i]['id']]?.toString() ?? ''),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(border: const OutlineInputBorder(), suffixText: questions[i]['unit']?.toString()),
                onChanged: (v) => setAnswer(questions[i]['id'].toString(), num.tryParse(v)))
            else _questionField(questions[i]),
            if (questions[i]['type'] == 'number') Padding(padding: const EdgeInsets.only(top: 6),
              child: Text(t('মাপা না থাকলে খালি রাখুন', 'Leave blank if not measured'), style: TelemedTheme.of(context).textTheme.bodySmall)),
            const SizedBox(height: 18),
          ],
        ]))),
      CareBottomBar(actions: [
        if (step > 0) CareAction(label: t('আগের', 'Back'), onPressed: () => setState(() => step--)),
        CareAction(label: step < questions.length - 1 ? t('পরের', 'Next') : t('পর্যালোচনা', 'Review'),
          onPressed: !currentAnswered && q['required'] != false ? null :
            () => setState(() { if (step < questions.length - 1) step++; else reviewing = true; }),
          primary: true),
      ]),
    ]);
  }

  String _digits(int value) => widget.english ? '$value' : '$value'.split('').map((c) {
    final i = '0123456789'.indexOf(c);
    return i < 0 ? c : '০১২৩৪৫৬৭৮৯'[i];
  }).join();

  Widget _questionField(CareJson q) {
    final id = q['id']?.toString() ?? '';
    Widget field;
    switch (q['type']) {
      case 'single':
        final selected = answers[id] as String?;
        field = RadioGroup<String>(
          groupValue: selected,
          onChanged: (v) => setAnswer(id, v),
          child: Column(
            children: [
              for (final o in (q['options'] as List? ?? []).whereType<String>())
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  elevation: 0,
                  color: selected == o
                      ? TelemedTheme.of(context).colorScheme.primaryContainer
                      : TelemedTheme.of(context).colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: selected == o
                          ? TelemedTheme.of(context).colorScheme.primary
                          : TelemedTheme.of(context).colorScheme.outlineVariant,
                      width: selected == o ? 2 : 1,
                    ),
                  ),
                  child: RadioListTile<String>(
                    value: o,
                    title: Text(o, style: const TextStyle(height: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
            ],
          ),
        );
        break;
      case 'multi':
        final chosen =
            (answers[id] as List?)?.whereType<String>().toSet() ?? <String>{};
        field = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in (q['options'] as List? ?? []).whereType<String>())
              FilterChip(
                  label: Text(o),
                  selected: chosen.contains(o),
                  onSelected: (v) {
                    final next = {...chosen};
                    if (v == true) {
                      next.add(o);
                    } else {
                      next.remove(o);
                    }
                    setAnswer(id, next.toList());
                  },
              ),
          ],
        );
        break;
      case 'number':
        final unit = q['unit']?.toString();
        void adjust(int delta) {
          final value = ((answers[id] as num?) ?? 0) + delta;
          if (value < 0) return;
          _ctrl(id, '').text = value.toString();
          setAnswer(id, value);
        }
        field = Row(
          children: [
            IconButton.filledTonal(onPressed: () => adjust(-1), tooltip: t('কমান', 'Decrease'), icon: const Icon(Icons.remove)),
            const SizedBox(width: 4),
            Expanded(
              child: TextField(
                key: ValueKey('num_$id'),
                controller: _ctrl(id, (answers[id] as num?)?.toString() ?? ''),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  suffixText: unit,
                ),
                onChanged: (v) => setAnswer(id, num.tryParse(v)),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(onPressed: () => adjust(1), tooltip: t('বাড়ান', 'Increase'), icon: const Icon(Icons.add)),
          ],
        );
        break;
      default:
        field = TextField(
          key: ValueKey('txt_$id'),
          controller: _ctrl(id, answers[id]?.toString() ?? ''),
          maxLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          onChanged: (v) => setAnswer(id, v),
        );
    }
    return field;
  }

  Widget _buildQuestion() {
    if (questions.isEmpty)
      return Center(child: Text(t('কোনো প্রশ্ন নেই।', 'No questions.')));
    final q = questions[step];
    final id = q['id']?.toString() ?? '';
    final required = q['required'] != false;
    final field = _questionField(q);
    final answered =
        !((answers[id] == null) ||
            (answers[id] is String && (answers[id] as String).trim().isEmpty) ||
            (answers[id] is List && (answers[id] as List).isEmpty));
    return Column(
      children: [
        _progress(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('প্রশ্ন ${step + 1} · ${switch (q['type']) {
                    'single' => 'একটি বাছুন', 'multi' => 'একাধিক বাছুন',
                    'number' => 'সংখ্যা লিখুন', _ => 'লিখে জানান',
                  }}', 'Question ${step + 1} · ${_typeLabel(true, q['type']?.toString() ?? 'text')}'),
                  style: TelemedTheme.of(context).textTheme.labelMedium?.copyWith(
                    color: TelemedTheme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Text(
                  q['text']?.toString() ?? '',
                  style: TelemedTheme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700, height: 1.5),
                ),
                const SizedBox(height: 16),
                field,
                if (draftSaved || draftFailed) ...[
                  const SizedBox(height: 8),
                  if (draftFailed)
                    TextButton(onPressed: saveDraft, child: Text(t('সংরক্ষণ আবার চেষ্টা করুন', 'Retry saving')))
                  else
                    Row(children: [
                      Icon(Icons.check, size: 16, color: TelemedTheme.of(context).colorScheme.primary),
                      const SizedBox(width: 4),
                      Expanded(child: Text(t('উত্তর নিজে নিজেই সংরক্ষিত হচ্ছে', 'Answers are saved on this device'),
                          style: TelemedTheme.of(context).textTheme.bodySmall)),
                    ]),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.all(TelemedTokens.spaceLG),
          child: Row(
            children: [
              if (step > 0)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => step -= 1),
                    child: Text(t('আগের', 'Back')),
                  ),
                ),
              if (step > 0) const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: (!answered && required)
                      ? null
                      : () => setState(() {
                          if (step < questions.length - 1) {
                            step += 1;
                          } else {
                            reviewing = true;
                          }
                        }),
                  child: Text(
                    step < questions.length - 1
                        ? t('পরের', 'Next')
                        : t('পর্যালোচনা', 'Review'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDoctorAnswers() {
    final scheme = TelemedTheme.of(context).colorScheme;
    final flagged = questions.where((q) => _isFlagged(q, answers[q['id']?.toString()])).toList();
    String category(CareJson q) => (q['categoryTitle'] ?? q['category'])?.toString() ?? '';
    final groups = <String, List<CareJson>>{};
    for (final q in questions) { (groups[category(q)] ??= []).add(q); }
    return Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
        if (form?['sample'] == true)
          Chip(label: Text(t('নমুনা তথ্য — প্রকৃত মান নয়', 'Sample information — not actual values')),
            avatar: const Icon(Icons.warning_amber_rounded, size: 16)),
        if (!isAnswered) Text(form?['title']?.toString() ?? t('প্রশ্নপত্র', 'Question form'),
          style: TelemedTheme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (!isAnswered)
          Text(t('এখনো উত্তর আসেনি।', 'No answers yet.'))
        else ...[
          if (flagged.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusCard)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('লক্ষণীয় উত্তর', 'Notable answers'),
                      style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w700))),
                ]),
                Wrap(spacing: 12, runSpacing: 8, children: [
                  for (final q in flagged) Text(
                    _answerText(widget.english, q, answers[q['id']?.toString()]),
                    style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
          const SizedBox(height: 16),
          for (final group in groups.entries) ...[
          if (group.key.isNotEmpty) ...[
            Text(group.key, style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
          ],
          Card(margin: EdgeInsets.zero, color: scheme.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), side: BorderSide(color: scheme.outlineVariant)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < group.value.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Padding(padding: const EdgeInsets.all(14), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(group.value[i]['text']?.toString() ?? '', style: TelemedTheme.of(context).textTheme.labelMedium),
                    const SizedBox(height: 6),
                    Text(hasAnswer(answers[group.value[i]['id']?.toString()])
                      ? _answerText(widget.english, group.value[i], answers[group.value[i]['id']?.toString()])
                      : t('এড়িয়ে যাওয়া হয়েছে', 'Skipped'),
                      style: TextStyle(fontWeight: FontWeight.w600,
                        color: _isFlagged(group.value[i], answers[group.value[i]['id']?.toString()]) ? scheme.error : scheme.onSurface)),
                  ])),
              ],
            ])),
          const SizedBox(height: 12),
          ],
        ],
      ])),
      if (widget.consultationId != null)
        SafeArea(minimum: const EdgeInsets.all(TelemedTokens.spaceLG), child: Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
              TelemedQuestionnaireBuilderPage(request: widget.request, english: widget.english,
                consultationId: widget.consultationId!, patientName: widget.senderName))),
            icon: const Icon(Icons.add), label: Text(t('আরও প্রশ্ন', 'More questions')),
          )),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(
            onPressed: !isAnswered ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
              TelemedPrescriptionPage(request: widget.request, english: widget.english,
                consultationId: widget.consultationId!, fromAnswers: true))),
            icon: const Icon(Icons.assignment_outlined), label: Text(t('প্রেসক্রিপশন শুরু', 'Start Rx')),
          )),
        ])),
    ]);
  }

  Widget _buildReview() {
    final showFlags = isDoctor;
    final rows = [
      for (final q in questions) (q, answers[q['id']?.toString() ?? '']),
    ];
    final flagged = showFlags
        ? rows.where((r) => _isFlagged(r.$1, r.$2)).toList()
        : const <(CareJson, Object?)>[];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            children: [
              if (isDoctor && form?['status'] != 'ANSWERED')
                Card(
                  color: TelemedTheme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(t('এখনো উত্তর আসেনি।', 'No answers yet.')),
                  ),
                ),
              if (flagged.isNotEmpty)
                Card(
                  color: Colors.red.withValues(alpha: .06),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.red,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              t('লক্ষণীয় উত্তর', 'Notable answers'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final r in flagged)
                              Chip(
                                label: Text(
                                  _answerText(widget.english, r.$1, r.$2),
                                ),
                                backgroundColor: Colors.red.withValues(
                                  alpha: .12,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              for (var i = 0; i < rows.length; i++)
                Builder(
                  builder: (context) {
                    final (q, a) = rows[i];
                    final isFlag = showFlags && _isFlagged(q, a);
                    final empty =
                        a == null ||
                        (a is String && a.trim().isEmpty) ||
                        (a is List && a.isEmpty);
                    return ListTile(
                      dense: true,
                      title: Text(
                        q['text']?.toString() ?? '',
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: empty
                          ? Text(
                              t('এড়িয়ে যাওয়া হয়েছে', 'Skipped'),
                              style: TextStyle(
                                color: TelemedTheme.of(context).colorScheme.outline,
                              ),
                            )
                          : Text(
                              _answerText(widget.english, q, a),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isFlag ? Colors.red : null,
                              ),
                            ),
                      trailing: (!isDoctor && !isAnswered)
                          ? IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => setState(() {
                                reviewing = false;
                                step = i;
                              }),
                            )
                          : null,
                    );
                  },
                ),
            ],
          ),
        ),
        if (!isDoctor && !isAnswered)
          SafeArea(
            minimum: const EdgeInsets.all(TelemedTokens.spaceLG),
            child: FilledButton.icon(
              onPressed: submitting ? null : submit,
              icon: submitting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(t('জমা দিন', 'Submit')),
            ),
          ),
      ],
    );
  }
}
