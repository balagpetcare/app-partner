/// C03 — receiving a delivery.
///
/// What the company says it sent is shown next to what the technician counted, and the two are only allowed to differ
/// with a reason: a short delivery that nobody wrote down becomes the technician's loss at the next audit.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianDeliveryPage extends StatefulWidget {
  const TechnicianDeliveryPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.issue,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final SemenCompanyIssue issue;

  @override
  State<TechnicianDeliveryPage> createState() => _TechnicianDeliveryPageState();
}

class _TechnicianDeliveryPageState extends State<TechnicianDeliveryPage> {
  static const _reasons = <({String key, String bn, String en})>[
    (key: 'short', bn: 'গোনায় কম পেয়েছি', en: 'Counted fewer'),
    (key: 'broken', bn: 'পথে নষ্ট হয়েছে', en: 'Damaged on the way'),
    (key: 'other', bn: 'অন্য কারণ', en: 'Another reason'),
  ];

  late int _counted = widget.issue.quantityIssued;
  String? _reasonKey;
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _mismatch => _counted != widget.issue.quantityIssued;

  Future<void> _confirm() async {
    if (_mismatch && _reasonKey == null) {
      setState(() => _error = t('কেন কম বা বেশি, কারণ বেছে নিন', 'Choose why the count differs'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.company.confirmIssue(
        widget.issue.issueId,
        quantityConfirmed: _counted,
        disputeReason: _mismatch ? _reasonKey : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.errors.of(error).text(widget.english);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issue = widget.issue;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('ডেলিভারি গ্রহণ', 'Receive delivery'),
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
            child: TechnicianKeyValueList(
              rows: [
                KeyValueRow('ষাঁড়', 'Bull', issue.bullCode),
                KeyValueRow('ব্যাচ', 'Batch', issue.batchNo),
                KeyValueRow(
                  'পাঠানো হয়েছে',
                  'Sent',
                  t(
                    '${widget.format.digits('${issue.quantityIssued}')}টি স্ট্র',
                    '${issue.quantityIssued} straws',
                  ),
                ),
                KeyValueRow(
                  'পাঠানোর তারিখ',
                  'Sent on',
                  widget.format.date(TechnicianFormat.parse(issue.issuedAt)),
                ),
              ],
              english: widget.english,
              hideWhenEmpty: true,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceLG),
          TechnicianSectionTitle(t('গুনে দেখুন', 'Count them')),
          TechnicianCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t('হাতে পেয়েছেন', 'You counted'),
                        style: TechnicianText.form.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    TechnicianStepper(
                      value: _counted,
                      min: 0,
                      max: maxOf(issue.quantityIssued * 3, 20),
                      semanticLabel: t('গোনা সংখ্যা', 'Counted'),
                      onChanged: (next) => setState(() {
                        _counted = next;
                        if (!_mismatch) _reasonKey = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: TelemedTokens.spaceSM),
                StrawIndicator(
                  bullLabel: issue.bullCode ?? issue.batchNo,
                  bullCode: issue.bullCode,
                  count: _counted,
                ),
              ],
            ),
          ),
          if (_mismatch) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianNotice(
              text: t(
                'পাঠানোর সংখ্যার চেয়ে ${(issue.quantityIssued - _counted).abs()}টি কম। কারণ জানান।',
                '${(issue.quantityIssued - _counted).abs()} fewer than sent. Tell us why.',
              ),
              tone: NoticeTone.warning,
            ),
            const SizedBox(height: TelemedTokens.spaceSM),
            for (final reason in _reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                child: TechnicianRadioCard(
                  label: widget.english ? reason.en : reason.bn,
                  selected: _reasonKey == reason.key,
                  onTap: () => setState(() {
                    _reasonKey = reason.key;
                    _error = null;
                  }),
                ),
              ),
            TextField(
              controller: _note,
              maxLines: 2,
              maxLength: 200,
              style: TechnicianText.form,
              decoration: InputDecoration(
                labelText: t('সংক্ষেপে লিখুন (ঐচ্ছিক)', 'Say a little more (optional)'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: TelemedTokens.spaceMD),
          if (_error != null) ...[
            TechnicianNotice(text: _error!, tone: NoticeTone.danger),
            const SizedBox(height: TelemedTokens.spaceMD),
          ],
          Text(
            t(
              'নিশ্চিত করলে ${widget.format.digits('$_counted')}টি স্ট্র আপনার স্টকে যোগ হবে।',
              'Confirming adds $_counted straws to your stock.',
            ),
            style: TechnicianText.helper.copyWith(color: theme.hintColor),
          ),
        ],
      ),
      bottomNavigationBar: TechnicianBottomBar(
        primary: TechnicianPrimaryButton(
          label: t(
            '${widget.format.digits('$_counted')}টি গ্রহণ করুন',
            'Receive $_counted',
          ),
          busy: _busy,
          onPressed: _confirm,
        ),
      ),
    );
  }
}

int maxOf(int a, int b) => a > b ? a : b;
