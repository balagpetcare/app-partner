/// Form and reading widgets: a card, a key-value list, a radio card, an integer stepper and a switch row.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/technician_format.dart';
import '../theme/technician_theme.dart';

/// Shows typed digits in the workspace's script. One digit maps to one digit, so the cursor never moves; the value is
/// read back with [TechnicianFormat.parseAmount] or [TechnicianFormat.parseCount].
class TechnicianDigitsFormatter extends TextInputFormatter {
  TechnicianDigitsFormatter(this.format);

  final TechnicianFormat format;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: format.digits(TechnicianFormat.latinDigits(newValue.text)));
}

/// The white surface every block on a screen sits on.
class TechnicianCard extends StatelessWidget {
  const TechnicianCard({super.key, required this.child, this.padding, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TelemedTokens.spaceLG),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: theme.dividerColor),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        child: content,
      ),
    );
  }
}

/// A small heading above a block.
class TechnicianSectionTitle extends StatelessWidget {
  const TechnicianSectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// One labelled value. A null value writes `তথ্য নেই` rather than disappearing, unless the row itself is optional.
class KeyValueRow {
  const KeyValueRow(this.labelBn, this.labelEn, this.value);
  final String labelBn;
  final String labelEn;
  final String? value;
}

class TechnicianKeyValueList extends StatelessWidget {
  const TechnicianKeyValueList({
    super.key,
    required this.rows,
    required this.english,
    this.hideWhenEmpty = false,
  });

  final List<KeyValueRow> rows;
  final bool english;
  final bool hideWhenEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = hideWhenEmpty
        ? rows.where((row) => (row.value ?? '').trim().isNotEmpty).toList()
        : rows;
    return Column(
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) Divider(height: 1, color: theme.dividerColor),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    english ? shown[i].labelEn : shown[i].labelBn,
                    style: TechnicianText.label.copyWith(color: theme.hintColor),
                  ),
                ),
                const SizedBox(width: TelemedTokens.spaceMD),
                Expanded(
                  flex: 6,
                  child: Text(
                    (shown[i].value ?? '').trim().isEmpty
                        ? (english ? 'No data' : 'তথ্য নেই')
                        : shown[i].value!.trim(),
                    textAlign: TextAlign.right,
                    style: TechnicianText.body.copyWith(
                      color: (shown[i].value ?? '').trim().isEmpty
                          ? theme.hintColor
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A card that behaves like a radio: border and a filled dot carry the selection, the label carries the meaning.
class TechnicianRadioCard extends StatelessWidget {
  const TechnicianRadioCard({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.caption,
    this.trailing,
    this.enabled = true,
    this.semanticLabel,
  });

  final String label;
  final String? caption;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final Widget? trailing;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderColor = !enabled
        ? theme.dividerColor
        : selected
        ? scheme.primary
        : theme.dividerColor;
    return Semantics(
      selected: selected,
      enabled: enabled,
      label: semanticLabel ?? label,
      child: Material(
        color: selected && enabled ? TechnicianColors.of(context).successContainer : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceMD, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
              border: Border.all(color: borderColor, width: selected ? 1.6 : 1),
            ),
            child: Row(
              children: [
                _Dot(selected: selected, enabled: enabled),
                const SizedBox(width: TelemedTokens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TechnicianText.form.copyWith(
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: enabled ? scheme.onSurface : theme.hintColor,
                        ),
                      ),
                      if (caption != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          caption!,
                          style: TechnicianText.helper.copyWith(color: theme.hintColor),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: TelemedTokens.spaceSM),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.selected, required this.enabled});

  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = enabled ? scheme.primary : theme.hintColor;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? ink : theme.dividerColor, width: 2),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              ),
            )
          : null,
    );
  }
}

/// An integer stepper: one tap per step, never a spinner that can land on an invalid value.
class TechnicianStepper extends StatelessWidget {
  const TechnicianStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 99,
    this.semanticLabel,
    this.format = const TechnicianFormat(english: false),
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final String? semanticLabel;

  /// Bengali digits by default, like the rest of the workspace; an English-mode screen passes its own formatter.
  final TechnicianFormat format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget button(IconData icon, int next, bool enabled, String tooltip) => Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: enabled ? () => onChanged(next) : null,
          borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
          child: Container(
            width: 56,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
              border: Border.all(color: enabled ? scheme.primary : theme.dividerColor),
            ),
            child: Icon(icon, size: 22, color: enabled ? scheme.primary : theme.hintColor),
          ),
        ),
      ),
    );
    return Semantics(
      label: semanticLabel,
      value: format.digits('$value'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.remove, value - 1, value > min, 'কমান'),
          const SizedBox(width: TelemedTokens.spaceMD),
          SizedBox(
            width: 40,
            child: Text(
              format.digits('$value'),
              textAlign: TextAlign.center,
              style: TechnicianText.section.copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceMD),
          button(Icons.add, value + 1, value < max, 'বাড়ান'),
        ],
      ),
    );
  }
}

/// A settings row with a switch. The whole row is tappable, not just the switch.
class TechnicianSwitchRow extends StatelessWidget {
  const TechnicianSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.caption,
    this.busy = false,
  });

  final String title;
  final String? caption;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: title,
      toggled: value,
      child: InkWell(
        onTap: busy ? null : () => onChanged(!value),
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: TelemedTokens.spaceSM),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TechnicianText.form.copyWith(color: theme.colorScheme.onSurface),
                    ),
                    if (caption != null) ...[
                      const SizedBox(height: 2),
                      Text(caption!, style: TechnicianText.helper.copyWith(color: theme.hintColor)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: TelemedTokens.spaceMD),
              if (busy)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                ExcludeSemantics(
                  child: Switch(value: value, onChanged: (next) => onChanged(next)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
