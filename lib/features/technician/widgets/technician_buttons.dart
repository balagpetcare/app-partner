/// Buttons and the bottom action bar, matching `reference/Foundation.png`.
///
/// Every primary action is 52 dp tall because a technician uses this outdoors, often one-handed. A button that is
/// carrying out a request shows a spinner and refuses further taps: the screen behind it may be mid-write, and a
/// second tap is how a straw gets deducted twice.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/technician_theme.dart';

class TechnicianPrimaryButton extends StatelessWidget {
  const TechnicianPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      onPressed: busy ? null : onPressed,
      child: _ButtonLabel(label: label, busy: busy, icon: icon),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class TechnicianSecondaryButton extends StatelessWidget {
  const TechnicianSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final button = OutlinedButton(
      onPressed: busy ? null : onPressed,
      child: _ButtonLabel(label: label, busy: busy, icon: icon),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Destructive and irreversible: a decline, an end to a company link, a write-off.
class TechnicianDangerButton extends StatelessWidget {
  const TechnicianDangerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = OutlinedButton(
      onPressed: busy ? null : onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.error,
        side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      child: _ButtonLabel(label: label, busy: busy),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({required this.label, required this.busy, this.icon});

  final String label;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final text = Text(label, textAlign: TextAlign.center, style: TechnicianText.form);
    if (icon == null) return text;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: TelemedTokens.spaceSM),
        Flexible(child: text),
      ],
    );
  }
}

/// The bar pinned under a screen's content: one primary action, optional secondary beside it.
///
/// It lifts with the keyboard so a form's main button is never covered, and it sits above the system inset so the
/// gesture bar does not eat the bottom of the button.
class TechnicianBottomBar extends StatelessWidget {
  const TechnicianBottomBar({
    super.key,
    required this.primary,
    this.secondary,
    this.notice,
  });

  final Widget primary;
  final Widget? secondary;

  /// A line of context above the buttons: the amount about to be collected, the straw count about to leave stock.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceMD,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceMD,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (notice != null) ...[
                notice!,
                const SizedBox(height: TelemedTokens.spaceSM),
              ],
              if (secondary == null)
                primary
              else ...[
                // The reference stacks the two actions full width, the primary above the secondary.
                primary,
                const SizedBox(height: TelemedTokens.spaceSM),
                secondary!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
