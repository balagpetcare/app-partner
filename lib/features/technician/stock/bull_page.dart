/// C04 and C05 — the bulls the technician works with, and what is known about one of them.
///
/// The list is the technician's own batches, because a bull the technician has no straw of cannot be used today. The
/// detail adds the approved catalogue description when the batch's bull matches one: the app shows only what the
/// semen company has published and been approved for, and says nothing when there is nothing to say.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianBullListPage extends StatefulWidget {
  const TechnicianBullListPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    this.lots = const [],
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final List<SemenStockLot> lots;

  @override
  State<TechnicianBullListPage> createState() => _TechnicianBullListPageState();
}

class _TechnicianBullListPageState extends State<TechnicianBullListPage> {
  final _search = TextEditingController();
  List<SemenBullBatch> _batches = const [];
  List<SemenStockLot> _lots = const [];
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _lots = widget.lots;
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final batches = await widget.api.company.catalog();
      if (_lots.isEmpty) {
        try {
          _lots = (await widget.api.company.stock()).items;
        } catch (_) {
          // No company link: the list still works, it just shows no stock.
        }
      }
      if (!mounted) return;
      setState(() {
        _batches = batches;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = widget.errors.of(error).text(widget.english);
        _loading = false;
      });
    }
  }

  int _stockOf(SemenBullBatch batch) {
    var count = 0;
    for (final lot in _lots) {
      if (!lot.usable) continue;
      if (lot.bullCode != null && lot.bullCode == batch.bullCode) {
        count += lot.onHand;
      } else if (lot.batchNo == batch.batchNo) {
        count += lot.onHand;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final rows = _batches.where((batch) {
      if (query.isEmpty) return true;
      return [batch.bullCode ?? '', batch.bullName ?? '', batch.batchNo, batch.providerName]
          .join(' ')
          .toLowerCase()
          .contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('ষাঁড় ও ব্যাচ', 'Bulls and batches'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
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
              controller: _search,
              style: TechnicianText.form,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: t('ষাঁড় বা ব্যাচ খুঁজুন', 'Search a bull or batch'),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            if (_loading)
              const TechnicianLoadingList(rows: 3)
            else if (_error != null)
              TechnicianErrorState(
                message: _error!,
                onRetry: _load,
                retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
              )
            else if (rows.isEmpty)
              TechnicianEmpty(
                title: t('কোনো ব্যাচ পাওয়া গেল না', 'No batch found'),
                body: t(
                  'কোম্পানি অনুমোদিত ব্যাচ পাঠালে এখানে দেখা যাবে।',
                  'Approved batches appear here when a company sends them.',
                ),
                icon: Icons.science_outlined,
              )
            else
              for (final batch in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                  child: TechnicianCard(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TechnicianBullPage(
                          api: widget.api,
                          format: widget.format,
                          errors: widget.errors,
                          english: widget.english,
                          batch: batch,
                          onHand: _stockOf(batch),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                batch.bullName ?? batch.bullCode ?? batch.batchNo,
                                style: TechnicianText.form.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                [
                                  if (batch.bullCode != null) batch.bullCode!,
                                  batch.batchNo,
                                  if (batch.providerName.isNotEmpty) batch.providerName,
                                ].join(' · '),
                                style: TechnicianText.helper.copyWith(color: theme.hintColor),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          t(
                            '${widget.format.digits('${_stockOf(batch)}')}টি',
                            '${_stockOf(batch)}',
                          ),
                          style: TechnicianText.form.copyWith(
                            fontWeight: FontWeight.w600,
                            color: _stockOf(batch) > 0
                                ? theme.colorScheme.primary
                                : theme.hintColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// C05 — one bull's approved description and this technician's stock of it.
class TechnicianBullPage extends StatefulWidget {
  const TechnicianBullPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.batch,
    required this.onHand,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final SemenBullBatch batch;
  final int onHand;

  @override
  State<TechnicianBullPage> createState() => _TechnicianBullPageState();
}

class _TechnicianBullPageState extends State<TechnicianBullPage> {
  Json? _template;
  Json? _bull;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _loadTemplate();
  }

  /// The catalogue entry is matched on the bull's code or name, and only then shown. No match means no description,
  /// which is the honest state — nothing is filled in from the batch record.
  Future<void> _loadTemplate() async {
    final bullId = widget.batch.bullId;
    if (bullId != null) {
      try {
        _bull = await widget.api.bull(bullId);
      } catch (_) {
        // The dossier could not be read; the batch facts and any template still stand.
      }
    }
    try {
      final templates = await widget.api.semenTemplates();
      final code = (widget.batch.bullCode ?? '').toLowerCase();
      final name = (widget.batch.bullName ?? '').toLowerCase();
      for (final row in templates) {
        final label = '${row['internalName'] ?? ''}'.toLowerCase();
        if ((code.isNotEmpty && label.contains(code)) ||
            (name.isNotEmpty && label.contains(name))) {
          _template = row;
          break;
        }
      }
    } catch (_) {
      // Catalogue unavailable: the batch facts below still stand on their own.
    }
    if (mounted) setState(() => _loading = false);
  }

  /// The approved dossier, one card per subject. A field the station left empty has no row: nothing is guessed.
  List<Widget> _dossier(ThemeData theme, Json bull) {
    String? text(String key) {
      final value = '${bull[key] ?? ''}'.trim();
      return value.isEmpty ? null : value;
    }

    String? both(String bn, String en) =>
        widget.english ? text(en) ?? text(bn) : text(bn) ?? text(en);

    String? measure(String key, String unitBn, String unitEn) {
      final value = bull[key];
      if (value is! num) return null;
      final shown = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
      return '${widget.format.digits(shown)}${t(unitBn, unitEn)}';
    }

    final semenType = switch (text('semenType')) {
      'CONVENTIONAL' => t('সাধারণ', 'Conventional'),
      'SEXED_FEMALE' => t('বকনা বাছুরের জন্য (সেক্সড)', 'Sexed, female'),
      'SEXED_MALE' => t('এঁড়ে বাছুরের জন্য (সেক্সড)', 'Sexed, male'),
      final other => other,
    };
    final born = TechnicianFormat.parse(bull['birthDate']);

    Widget? card(String title, List<KeyValueRow> all) {
      final rows = all.where((row) => row.value != null).toList();
      if (rows.isEmpty) return null;
      return Padding(
        padding: const EdgeInsets.only(top: TelemedTokens.spaceMD),
        child: TechnicianCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TechnicianSectionTitle(title),
              TechnicianKeyValueList(rows: rows, english: widget.english),
            ],
          ),
        ),
      );
    }

    final description = both('descriptionBn', 'descriptionEn') ?? both('summaryBn', 'summaryEn');
    return [
      ?card(t('ষাঁড়ের পরিচয়', 'About the bull'), [
        KeyValueRow('নাম', 'Name', both('nameBn', 'name')),
        KeyValueRow('জাত', 'Breed', both('breedBn', 'breedEn')),
        KeyValueRow('সিমেনের ধরন', 'Semen type', semenType),
        KeyValueRow('জন্ম তারিখ', 'Born', born == null ? null : widget.format.date(born)),
        KeyValueRow('রেজিস্ট্রেশন', 'Registration', text('registrationNo')),
        KeyValueRow('উৎস দেশ', 'Origin', text('countryOfOrigin')),
      ]),
      ?card(t('বংশ পরিচয়', 'Pedigree'), [
        KeyValueRow('বাবা', 'Sire', text('sireName')),
        KeyValueRow('বাবার জাত', 'Sire breed', text('sireBreed')),
        KeyValueRow('মা', 'Dam', text('damName')),
        KeyValueRow('মায়ের জাত', 'Dam breed', text('damBreed')),
        KeyValueRow('মায়ের দৈনিক দুধ', 'Dam daily milk', measure('damDailyMilkLitres', ' লিটার', ' L')),
        KeyValueRow('মায়ের দুধের ফ্যাট', 'Dam milk fat', measure('damFatPercent', '%', '%')),
      ]),
      ?card(t('ফলাফল', 'Performance'), [
        KeyValueRow('গর্ভধারণের হার', 'Conception rate', measure('conceptionRatePercent', '%', '%')),
        KeyValueRow('ষাঁড়ের ওজন', 'Weight', measure('currentWeightKg', ' কেজি', ' kg')),
      ]),
      if (description != null)
        Padding(
          padding: const EdgeInsets.only(top: TelemedTokens.spaceMD),
          child: TechnicianCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TechnicianSectionTitle(t('বিবরণ', 'Description')),
                Text(
                  description,
                  style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bull = _bull;
    final batch = widget.batch;
    final template = _template;
    final breeds = template?['breedMix'] is List
        ? (template!['breedMix'] as List)
              .whereType<Map>()
              .map((m) {
                final breed = m['breed'] is Map ? m['breed'] as Map : const {};
                final label = (widget.english ? breed['nameEn'] : breed['nameBn']) ?? breed['nameEn'];
                return '${m['percentage'] ?? ''}% ${label ?? ''}'.trim();
              })
              .where((line) => line.isNotEmpty)
              .toList()
        : const <String>[];

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          batch.bullName ?? batch.bullCode ?? batch.batchNo,
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          TelemedTokens.spaceLG,
          TelemedTokens.spaceMD,
          TelemedTokens.spaceLG,
          TelemedTokens.spaceXXL,
        ),
        children: [
          TechnicianCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TechnicianKeyValueList(
                  rows: [
                    KeyValueRow('কোড', 'Code', batch.bullCode),
                    KeyValueRow('ব্যাচ', 'Batch', batch.batchNo),
                    KeyValueRow('কোম্পানি', 'Company', batch.providerName),
                    KeyValueRow(
                      'মেয়াদ',
                      'Expires',
                      TechnicianFormat.parse(batch.expiresOn) == null
                          ? null
                          : widget.format.date(TechnicianFormat.parse(batch.expiresOn)),
                    ),
                  ],
                  english: widget.english,
                  hideWhenEmpty: true,
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                StrawIndicator(
                  bullLabel: batch.bullName ?? batch.bullCode ?? batch.batchNo,
                  bullCode: batch.bullCode,
                  count: widget.onHand,
                  caption: t('আপনার স্টকে', 'In your stock'),
                ),
              ],
            ),
          ),
          if (!_loading && bull != null) ..._dossier(theme, bull),
          if (_loading) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            const TechnicianLoadingList(rows: 2),
          ] else if (template != null) ...[
            if (breeds.isNotEmpty) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TechnicianSectionTitle(t('জাতের মিশ্রণ', 'Breed mix')),
                    for (final line in breeds)
                      Text(
                        line,
                        style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                      ),
                  ],
                ),
              ),
            ],
            if (template['detailedDescription'] != null ||
                template['shortDescription'] != null) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TechnicianSectionTitle(t('বিবরণ', 'Description')),
                    Text(
                      '${template['detailedDescription'] ?? template['shortDescription']}',
                      style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                    ),
                  ],
                ),
              ),
            ],
            if (template['expectedBenefits'] != null) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TechnicianSectionTitle(t('প্রত্যাশিত সুফল', 'Expected benefits')),
                    Text(
                      '${template['expectedBenefits']}',
                      style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                    ),
                  ],
                ),
              ),
            ],
            if (template['warningsContraindications'] != null) ...[
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianNotice(
                text: '${template['warningsContraindications']}',
                tone: NoticeTone.warning,
              ),
            ],
          ] else if (bull == null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianNotice(
              text: t(
                'এই ষাঁড়ের অনুমোদিত বিবরণ এখন পাওয়া যাচ্ছে না।',
                'No approved description is available for this bull.',
              ),
              tone: NoticeTone.info,
              icon: Icons.info_outline,
            ),
          ],
        ],
      ),
    );
  }
}
