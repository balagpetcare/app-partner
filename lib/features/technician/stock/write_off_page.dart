/// C08 — writing straws off: damaged, or past their date.
///
/// This is not a use. Nothing was inseminated, so no service record follows and the farmer pays nothing; the straws
/// leave the shelf and the reason is kept with the movement, because a write-off nobody explained is a hole in a
/// ledger that a company audits.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianWriteOffPage extends StatefulWidget {
  const TechnicianWriteOffPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.lotId,
    required this.bullLine,
    required this.onHand,
    this.expired = false,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String lotId;
  final String bullLine;
  final int onHand;

  /// An expired lot can only be written off as expired; a usable one only as damaged.
  final bool expired;

  @override
  State<TechnicianWriteOffPage> createState() => _TechnicianWriteOffPageState();
}

class _TechnicianWriteOffPageState extends State<TechnicianWriteOffPage> {
  final _reason = TextEditingController();
  int _quantity = 1;
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    if (reason.length < 3) {
      setState(() => _error = t('কারণ লিখুন', 'Write a reason'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.company.damageStraws(
        widget.lotId,
        quantity: _quantity,
        reason: reason,
        kind: widget.expired ? 'EXPIRED_WRITEOFF' : 'DAMAGED',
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
    final max = widget.onHand.clamp(1, 1000);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.expired
              ? t('মেয়াদ শেষে বাদ', 'Write off expired')
              : t('নষ্ট স্ট্র বাদ', 'Write off damaged'),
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
                KeyValueRow('ষাঁড়', 'Bull', widget.bullLine),
                KeyValueRow(
                  'হাতে আছে',
                  'On hand',
                  t(
                    '${widget.format.digits('${widget.onHand}')}টি',
                    '${widget.onHand}',
                  ),
                ),
              ],
              english: widget.english,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          if (_error != null) ...[
            TechnicianNotice(text: _error!, tone: NoticeTone.danger),
            const SizedBox(height: TelemedTokens.spaceMD),
          ],
          TechnicianCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t('কতটি', 'How many'),
                    style: TechnicianText.form.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                TechnicianStepper(
                  value: _quantity,
                  min: 1,
                  max: max,
                  semanticLabel: t('স্ট্র সংখ্যা', 'Straw count'),
                  onChanged: (next) => setState(() => _quantity = next),
                ),
              ],
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TextField(
            controller: _reason,
            maxLines: 3,
            maxLength: 300,
            style: TechnicianText.form,
            decoration: InputDecoration(
              labelText: t('কারণ', 'Reason'),
              helperText: widget.expired
                  ? t('যেমন: মেয়াদ শেষ', 'for example: past its date')
                  : t('যেমন: স্ট্র ভেঙে গেছে', 'for example: the straw broke'),
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TechnicianNotice(
            text: t(
              'এই স্ট্রগুলো স্টক থেকে কমবে, কিন্তু কোনো সেবার রেকর্ড হবে না।',
              'These straws leave your stock, but no service record is created.',
            ),
            tone: NoticeTone.info,
            icon: Icons.info_outline,
          ),
        ],
      ),
      bottomNavigationBar: TechnicianBottomBar(
        primary: TechnicianPrimaryButton(
          label: t('বাদ দিন', 'Write off'),
          busy: _busy,
          onPressed: _submit,
        ),
      ),
    );
  }
}
