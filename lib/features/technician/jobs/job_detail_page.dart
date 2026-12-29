/// B03 and B04 — one request, seen as an offer before acceptance and as a running job after it.
///
/// The screen is the same because the request is the same; what changes is how much the server lets the technician
/// know and which single button moves the job forward. The button is taken from the server's status, never from a
/// local counter, so a second device that already moved the job is not overridden by this one.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/animal_tile.dart';
import '../widgets/step_timeline.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'chat_page.dart';
import 'record_flow_page.dart';
import 'service_record_page.dart';

class TechnicianJobDetailPage extends StatefulWidget {
  const TechnicianJobDetailPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.requestId,
    this.initial,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String requestId;

  /// The row the list already had, so the screen draws its frame while the full record loads.
  final TechnicianRequest? initial;

  @override
  State<TechnicianJobDetailPage> createState() => _TechnicianJobDetailPageState();
}

class _TechnicianJobDetailPageState extends State<TechnicianJobDetailPage> {
  TechnicianRequest? _request;
  List<SemenStockLot> _lots = const [];
  String? _error;
  bool _loading = true;
  bool _busy = false;

  /// Set when this screen changed the request, so the list behind knows to reload.
  bool _changed = false;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _request = widget.initial;
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final request = await widget.api.request(widget.requestId);
      List<SemenStockLot> lots = const [];
      if (request.isOpenPool) {
        try {
          lots = (await widget.api.company.stock()).items;
        } catch (_) {
          // No company link yet: the stock panel is hidden rather than shown as zero.
        }
      }
      if (!mounted) return;
      setState(() {
        _request = request;
        _lots = lots;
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

  Future<void> _accept() => _run(() async {
    await widget.api.accept(widget.requestId);
    _changed = true;
  });

  Future<void> _advance(String status) => _run(() async {
    await widget.api.setStatus(widget.requestId, status);
    _changed = true;
  });

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (error) {
      if (!mounted) return;
      final failure = widget.errors.of(error);
      if (failure.blocking) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(t('সম্ভব হয়নি', 'Could not do that')),
            content: Text(failure.text(widget.english)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t('ঠিক আছে', 'OK')),
              ),
            ],
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.text(widget.english))),
        );
      }
      // A conflict means another device already moved the job: re-read rather than argue with the server.
      if (failure.code == 'ALREADY_TAKEN' || failure.code == 'INVALID_STATUS') {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline(TechnicianRequest request) async {
    final reason = await showTechnicianDeclineSheet(
      context,
      english: widget.english,
      openPool: request.isOpenPool,
    );
    if (reason == null || !mounted) return;
    await _run(() async {
      await widget.api.decline(widget.requestId, reason: reason);
      _changed = true;
    });
    if (mounted) Navigator.of(context).pop(_changed);
  }

  Future<void> _openRecord() async {
    final request = _request;
    if (request == null) return;
    final done = await Navigator.of(context).push<TechnicianRecord?>(
      MaterialPageRoute<TechnicianRecord>(
        builder: (_) => TechnicianRecordFlowPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          requestId: request.id,
          animalType: request.animalType,
          animalName: request.animalName,
          requestedBreed: request.breed ?? request.service?.breedOrSemenType,
          suggestedFee: request.estimatedFee,
          service: request.service,
          request: request,
        ),
      ),
    );
    if (!mounted) return;
    if (done != null) {
      _changed = true;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianRecordSavedPage(
            api: widget.api,
            format: widget.format,
            english: widget.english,
            record: done,
          ),
        ),
      );
      if (mounted) {
        await _load();
      }
    }
  }

  void _openChat(TechnicianRequest request) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechnicianFarmerChatPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          requestId: request.id,
          title: request.animalName ?? animalLabel(request.animalType, english: widget.english),
        ),
      ),
    );
  }

  ExistingBullStock? get _requestedInStock {
    final breed = (_request?.breed ?? _request?.service?.breedOrSemenType ?? '')
        .trim()
        .toLowerCase();
    if (breed.isEmpty) return null;
    var count = 0;
    String? code;
    for (final lot in _lots) {
      if (!lot.usable) continue;
      final haystack = [lot.bullCode ?? '', lot.bullNameBn ?? '', lot.bullNameEn ?? '']
          .join(' ')
          .toLowerCase();
      if (haystack.contains(breed)) {
        count += lot.onHand;
        code ??= lot.bullCode;
      }
    }
    if (count == 0) return null;
    return (code: code, count: count);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final request = _request;
    final isOffer = request?.isOpenPool ?? false;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isOffer
                    ? t('নতুন অনুরোধ', 'New request')
                    : request?.completed == true
                    ? t('সম্পন্ন কাজ', 'Completed job')
                    : t('চলমান কাজ', 'Running job'),
                style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
              ),
              if (request != null)
                Text(
                  widget.format.dateTime(TechnicianFormat.parse(request.createdAt)),
                  style: TechnicianText.helper.copyWith(color: theme.hintColor),
                ),
            ],
          ),
          actions: [
            if (request?.isEmergency == true)
              Padding(
                padding: const EdgeInsets.only(right: TelemedTokens.spaceLG),
                child: Center(
                  child: TechnicianStatusChip(
                    label: t('জরুরি', 'Emergency'),
                    tone: ChipTone.warning,
                    icon: Icons.bolt,
                  ),
                ),
              ),
          ],
        ),
        body: _loading && request == null
            ? const Padding(
                padding: EdgeInsets.all(TelemedTokens.spaceLG),
                child: TechnicianLoadingList(rows: 4),
              )
            : _error != null
            ? ListView(
                padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                children: [
                  TechnicianErrorState(
                    message: _error!,
                    onRetry: _load,
                    retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                  ),
                ],
              )
            : request == null
            ? const SizedBox.shrink()
            : _body(theme, request),
        bottomNavigationBar: request == null ? null : _bottomBar(request),
      ),
    );
  }

  Widget _body(ThemeData theme, TechnicianRequest request) {
    return RefreshIndicator(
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
          _animalCard(theme, request),
          if (request.locationRevealed) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            _addressCard(theme, request),
          ],
          if (!request.isOpenPool) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            _timelineCard(theme, request),
          ],
          if (request.isOpenPool) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            _heatCard(theme, request),
          ],
          if (request.isOpenPool && _requestedInStock != null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            _stockCard(theme, _requestedInStock!),
          ],
          const SizedBox(height: TelemedTokens.spaceMD),
          _moneyCard(theme, request),
          if (request.isOpenPool)
            Padding(
              padding: const EdgeInsets.only(top: TelemedTokens.spaceMD),
              child: TechnicianNotice(
                text: t(
                  'খামারির নাম, পূর্ণ ঠিকানা ও চ্যাট অনুরোধ গ্রহণের পর দেখা যাবে।',
                  'The farmer’s name, full address and chat appear after you accept.',
                ),
                tone: NoticeTone.info,
                icon: Icons.lock_outline,
              ),
            ),
          if (request.healthIssueNote != null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TechnicianSectionTitle(t('খামারি যা জানিয়েছেন', 'What the farmer reported')),
                  Text(
                    request.healthIssueNote!,
                    style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                  ),
                ],
              ),
            ),
          ],
          if (request.completed && request.recordId != null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianPrimaryButton(
              label: t('রেকর্ড দেখুন', 'View the record'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TechnicianRecordPage(
                    api: widget.api,
                    format: widget.format,
                    errors: widget.errors,
                    english: widget.english,
                    recordId: request.recordId!,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _animalCard(ThemeData theme, TechnicianRequest request) {
    final breed = request.breed ?? request.service?.breedOrSemenType;
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimalTile(animalType: request.animalType, size: 64),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.animalName ?? animalLabel(request.animalType, english: widget.english),
                      style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                    ),
                    Text(
                      [
                        animalLabel(request.animalType, english: widget.english),
                        if (breed != null && breed.trim().isNotEmpty) breed.trim(),
                        if (request.animalAge != null) widget.format.digits(request.animalAge!),
                      ].join(', '),
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                    if (request.farmerDisplayName != null)
                      Text(
                        request.farmerDisplayName!,
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (!request.isOpenPool &&
              request.addressDetail != null &&
              !request.cancelled) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianSecondaryButton(
              label: t('খামারির সঙ্গে কথা বলুন', 'Talk to the farmer'),
              icon: Icons.chat_bubble_outline,
              onPressed: () => _openChat(request),
            ),
          ],
          if (!request.isOpenPool && request.addressDetail != null) ...[
            const SizedBox(height: TelemedTokens.spaceSM),
            TechnicianNotice(
              text: t(
                'খামারির সঙ্গে সব যোগাযোগ এই অ্যাপেই থাকবে। ফোন নম্বর দেখানো হয় না।',
                'All contact with the farmer stays in this app. No phone numbers are shown.',
              ),
              tone: NoticeTone.info,
              icon: Icons.lock_outline,
            ),
          ],
        ],
      ),
    );
  }

  Widget _addressCard(ThemeData theme, TechnicianRequest request) {
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TechnicianColors.of(context).successContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.place_outlined, size: 20, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.locationLine,
                      style: TechnicianText.form.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (request.addressDetail != null)
                      Text(
                        request.addressDetail!,
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (request.preferredTime != null) ...[
            const SizedBox(height: TelemedTokens.spaceSM),
            Text(
              t('খামারি চেয়েছেন: ${request.preferredTime}', 'Farmer asked for: ${request.preferredTime}'),
              style: TechnicianText.helper.copyWith(color: theme.hintColor),
            ),
          ],
        ],
      ),
    );
  }

  Widget _heatCard(ThemeData theme, TechnicianRequest request) {
    final rows = <KeyValueRow>[
      KeyValueRow(
        'প্রথম দেখা গেছে',
        'First seen',
        TechnicianFormat.parse(request.lastHeatDate) == null
            ? null
            : widget.format.dateTime(TechnicianFormat.parse(request.lastHeatDate)),
      ),
      KeyValueRow('খামারির ভাষায়', 'In the farmer’s words', request.heatSymptoms),
      KeyValueRow('আগে প্রজনন', 'Earlier AI', request.previousAiHistory),
      KeyValueRow('খামারি চেয়েছেন', 'Farmer asked for', request.preferredTime),
    ];
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TechnicianSectionTitle(t('হিটের তথ্য', 'Heat information')),
          TechnicianKeyValueList(rows: rows, english: widget.english),
        ],
      ),
    );
  }

  Widget _stockCard(ThemeData theme, ExistingBullStock stock) {
    final breed = _request?.breed ?? _request?.service?.breedOrSemenType ?? '';
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TechnicianSectionTitle(
                  t('চাওয়া হয়েছে: ${breed.trim()}', 'Asked for: ${breed.trim()}'),
                ),
              ),
              Text(
                t('${widget.format.digits('${stock.count}')}টি আছে', '${stock.count} in stock'),
                style: TechnicianText.form.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          StrawIndicator(
            bullLabel: breed.trim(),
            bullCode: stock.code,
            count: stock.count,
          ),
        ],
      ),
    );
  }

  Widget _moneyCard(ThemeData theme, TechnicianRequest request) {
    final service = request.service;
    // The server sends decimal strings; every figure on the card goes through the same formatter so Bengali mode
    // shows Bengali digits on the parts as well as the total.
    String? money(String? raw) {
      final parsed = raw == null ? null : num.tryParse(raw);
      return parsed == null ? null : widget.format.taka(parsed);
    }

    final rows = <KeyValueRow>[
      KeyValueRow('সিমেন', 'Semen', money(service?.semenPrice)),
      KeyValueRow('সার্ভিস চার্জ', 'Service charge', money(service?.aiServiceCharge)),
      KeyValueRow('যাতায়াত', 'Travel', money(service?.visitFee)),
      if (service?.emergencyFee != null && request.isEmergency)
        KeyValueRow('জরুরি', 'Emergency', money(service!.emergencyFee)),
    ].where((row) => row.value != null).toList();
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TechnicianKeyValueList(
            rows: [
              ...rows,
              KeyValueRow(
                'আনুমানিক মোট',
                'Estimated total',
                money(request.estimatedFee),
              ),
            ],
            english: widget.english,
          ),
        ],
      ),
    );
  }

  Widget _timelineCard(ThemeData theme, TechnicianRequest request) {
    const order = ['ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS', 'COMPLETED'];
    final index = order.indexOf(request.status);
    final current = index < 0 ? 0 : index;
    final labels = <(String, String)>[
      ('গ্রহণ করেছেন', 'Accepted'),
      ('রওনা দিয়েছেন', 'On the way'),
      ('পৌঁছেছেন', 'Arrived'),
      ('সেবা শুরু', 'Service started'),
      ('রেকর্ড ও সম্পন্ন', 'Recorded and completed'),
    ];
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TechnicianSectionTitle(t('কাজের অগ্রগতি', 'Job progress')),
          const SizedBox(height: TelemedTokens.spaceXS),
          TechnicianStepTimeline(
            currentIndex: current,
            steps: [
              for (var i = 0; i < labels.length; i++)
                TimelineStep(
                  label: widget.english ? labels[i].$2 : labels[i].$1,
                  done: i < current || request.status == 'COMPLETED',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(TechnicianRequest request) {
    if (request.isOpenPool) {
      return TechnicianBottomBar(
        secondary: TechnicianSecondaryButton(
          label: t('এবার পারছি না', 'Not this time'),
          onPressed: _busy ? null : () => _decline(request),
        ),
        primary: TechnicianPrimaryButton(
          label: t('অনুরোধ গ্রহণ করুন', 'Accept the request'),
          busy: _busy,
          onPressed: _accept,
        ),
      );
    }
    switch (request.status) {
      case 'ACCEPTED':
        return TechnicianBottomBar(
          primary: TechnicianPrimaryButton(
            label: t('রওনা দিয়েছি', 'On my way'),
            busy: _busy,
            onPressed: () => _advance('ON_THE_WAY'),
          ),
        );
      case 'ON_THE_WAY':
        return TechnicianBottomBar(
          primary: TechnicianPrimaryButton(
            label: t('আমি পৌঁছেছি', 'I have arrived'),
            busy: _busy,
            onPressed: () => _advance('ARRIVED'),
          ),
        );
      case 'ARRIVED':
        return TechnicianBottomBar(
          primary: TechnicianPrimaryButton(
            label: t('সেবা শুরু করুন', 'Start the service'),
            busy: _busy,
            onPressed: () => _advance('IN_PROGRESS'),
          ),
        );
      case 'IN_PROGRESS':
        return TechnicianBottomBar(
          primary: TechnicianPrimaryButton(
            label: t('রেকর্ড লিখে শেষ করুন', 'Write the record and finish'),
            busy: _busy,
            onPressed: _openRecord,
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

/// The count of a bull the farmer asked for, when this technician already holds it.
typedef ExistingBullStock = ({String? code, int count});

/// Asks why. Returns the reason, or null when the technician backs out.
///
/// The copy differs by request kind on purpose: an open-pool request really does stay visible to everyone else, while
/// one sent straight to this technician does not — telling them otherwise would be a lie about what declining does.
Future<String?> showTechnicianDeclineSheet(
  BuildContext context, {
  required bool english,
  required bool openPool,
}) {
  final controller = TextEditingController();
  String? error;
  // The four reasons the sheet offers. The chosen label is what the farmer reads, so it is sent as the reason itself.
  final reasons = <(String, String)>[
    ('এখন অন্য কাজে আছি', 'I am on another job'),
    ('দুরত্ব বেশি', 'Too far away'),
    ('এই সিমেন আমার কাছে নেই', 'I do not have this semen'),
    ('অন্য কারণ', 'Another reason'),
  ];
  var chosen = 0;
  String t(String bn, String en) => english ? en : bn;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final theme = Theme.of(context);
        final custom = chosen == reasons.length - 1;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceSM,
            TelemedTokens.spaceLG,
            MediaQuery.viewInsetsOf(context).bottom + TelemedTokens.spaceLG,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('কেন পারছেন না?', 'Why can’t you take it?'),
                style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: TelemedTokens.spaceXS),
              TechnicianNotice(
                text: openPool
                    ? t(
                        'অনুরোধটি শুধু আপনার তালিকা থেকে সরবে। এলাকার অন্য কর্মীরা দেখতে পাবেন।',
                        'The request only leaves your list. Other technicians in the area will still see it.',
                      )
                    : t(
                        'কারণটি খামারি দেখতে পাবেন। এই অনুরোধটি আপনার জন্যই পাঠানো হয়েছিল।',
                        'The farmer can see the reason. This request was sent to you directly.',
                      ),
                tone: NoticeTone.info,
                icon: Icons.info_outline,
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              for (var i = 0; i < reasons.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                  child: _ReasonOption(
                    label: english ? reasons[i].$2 : reasons[i].$1,
                    selected: chosen == i,
                    onTap: () => setState(() {
                      chosen = i;
                      error = null;
                    }),
                  ),
                ),
              if (custom) ...[
                TextField(
                  controller: controller,
                  maxLines: 3,
                  maxLength: 200,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    labelText: t('কারণ', 'Reason'),
                    errorText: error,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    if (error != null) setState(() => error = null);
                  },
                ),
                const SizedBox(height: TelemedTokens.spaceSM),
              ],
              FilledButton(
                onPressed: () {
                  if (!custom) {
                    Navigator.of(context).pop(
                      english ? reasons[chosen].$2 : reasons[chosen].$1,
                    );
                    return;
                  }
                  final typed = controller.text.trim();
                  if (typed.isEmpty) {
                    setState(() => error = t('কারণ লিখুন', 'Write a reason'));
                    return;
                  }
                  Navigator.of(context).pop(typed);
                },
                child: Text(
                  openPool
                      ? t('তালিকা থেকে সরান', 'Remove from my list')
                      : t('অনুরোধটি নেব না', 'I won’t take this request'),
                ),
              ),
              const SizedBox(height: TelemedTokens.spaceSM),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t('ফিরে যান', 'Go back')),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// One reason in the decline sheet: a radio and its label inside a card that turns teal when chosen.
class _ReasonOption extends StatelessWidget {
  const _ReasonOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.06)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : theme.dividerColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? theme.colorScheme.primary : theme.hintColor,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TechnicianText.form.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
