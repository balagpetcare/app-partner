import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';

class TelemedTheme extends StatelessWidget {
  const TelemedTheme({super.key, required this.child});
  final Widget child;

  static ThemeData of(BuildContext context) => themeFor(Theme.of(context));

  static ThemeData themeFor(ThemeData base) {
    final dark = base.brightness == Brightness.dark;
    final scheme = dark
        ? ColorScheme.fromSeed(seedColor: TelemedTokens.primary, brightness: Brightness.dark)
        : base.colorScheme.copyWith(
            primary: TelemedTokens.primary,
            onPrimary: TelemedTokens.onPrimary,
            primaryContainer: TelemedTokens.primaryContainer,
            onPrimaryContainer: TelemedTokens.onPrimaryContainer,
            secondary: TelemedTokens.secondary,
            secondaryContainer: TelemedTokens.infoContainer,
            onSecondaryContainer: TelemedTokens.onInfoContainer,
            tertiaryContainer: TelemedTokens.warningContainer,
            onTertiaryContainer: TelemedTokens.onWarningContainer,
            surface: TelemedTokens.surfaceContainer,
            surfaceContainerLow: TelemedTokens.surface,
            surfaceContainerHigh: TelemedTokens.surfaceContainerLow,
            surfaceContainerHighest: TelemedTokens.surfaceContainerLow,
            onSurface: TelemedTokens.onSurface,
            onSurfaceVariant: TelemedTokens.onSurfaceVariant,
            outline: TelemedTokens.outline,
            outlineVariant: TelemedTokens.outline,
            error: TelemedTokens.error,
          );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl));
    final inputBorder = OutlineInputBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      borderSide: BorderSide(color: scheme.outlineVariant));
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? scheme.surface : TelemedTokens.surface,
      appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: base.textTheme.titleMedium?.copyWith(
          color: scheme.onSurface, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true, fillColor: scheme.surface, border: inputBorder, enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(borderSide: BorderSide(color: scheme.primary, width: 2)),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(), backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer, side: BorderSide(color: scheme.outlineVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(style: (base.filledButtonTheme.style ?? const ButtonStyle())
        .copyWith(shape: WidgetStatePropertyAll(shape))),
      outlinedButtonTheme: OutlinedButtonThemeData(style: (base.outlinedButtonTheme.style ?? const ButtonStyle())
        .copyWith(shape: WidgetStatePropertyAll(shape))),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(data: of(context), child: child);
}
