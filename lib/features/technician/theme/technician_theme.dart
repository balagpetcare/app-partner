/// The technician workspace's theme: the telemedicine tokens, plus the few colours it needs that they do not carry.
///
/// The workspace is wrapped in [TechnicianTheme] once, at the shell, so every screen inside reads the same
/// `ColorScheme` roles and the same two extensions — no screen names a raw colour. Doctor screens keep the app's
/// existing seed and are never wrapped, which is what keeps this change out of their way.
library;

import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

export 'package:telemed_mobile/telemed_tokens.g.dart';

/// The palette from `reference/Foundation.png` that `TelemedTokens` does not already define.
@immutable
class TechnicianColors extends ThemeExtension<TechnicianColors> {
  const TechnicianColors({
    required this.primaryStrong,
    required this.dangerContainer,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.neutralContainer,
    required this.onNeutralContainer,
    required this.strawPalette,
    required this.header,
    required this.pageBackground,
    required this.cardSurface,
    required this.cardBorder,
  });

  /// `#0B5A54` — the pressed/darker green used for the second green swatch.
  final Color primaryStrong;
  final Color dangerContainer;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color neutralContainer;
  final Color onNeutralContainer;

  /// The band behind the technician's name and the bell on the home screen.
  final Color header;

  /// The page behind the cards: `#F5F7F6` in the light theme, near-black green in the dark one.
  final Color pageBackground;

  /// The card fill, and the hairline that separates two white cards on a grey page.
  final Color cardSurface;
  final Color cardBorder;

  /// One colour per bull, picked by a stable hash of the bull code, so a straw colour never changes between screens.
  final List<Color> strawPalette;

  static const light = TechnicianColors(
    primaryStrong: Color(0xFF0B5A54),
    dangerContainer: Color(0xFFFDECEA),
    successContainer: Color(0xFFE3F3F0),
    onSuccessContainer: Color(0xFF0B5A54),
    neutralContainer: Color(0xFFE9EEED),
    onNeutralContainer: Color(0xFF586763),
    header: Color(0xFF0B5A54),
    pageBackground: Color(0xFFF5F7F6),
    cardSurface: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFDDE5E3),
    strawPalette: [
      Color(0xFF0F766E),
      Color(0xFF1D4F91),
      Color(0xFF8A5300),
      Color(0xFF7A3E9D),
      Color(0xFFB42318),
      Color(0xFF4C6B2F),
    ],
  );

  static const dark = TechnicianColors(
    primaryStrong: Color(0xFF7FD3C8),
    dangerContainer: Color(0xFF3A1E1C),
    successContainer: Color(0xFF12332F),
    onSuccessContainer: Color(0xFF9FE0D6),
    neutralContainer: Color(0xFF2A3331),
    onNeutralContainer: Color(0xFFB6C2C0),
    header: Color(0xFF0B5A54),
    pageBackground: Color(0xFF0F1513),
    cardSurface: Color(0xFF182220),
    cardBorder: Color(0xFF24312E),
    strawPalette: [
      Color(0xFF7FD3C8),
      Color(0xFF9EC2F0),
      Color(0xFFE0B26A),
      Color(0xFFCBA3E8),
      Color(0xFFF0A39C),
      Color(0xFFB4D08A),
    ],
  );

  /// Text and icons on [header]. The header is the same deep teal in both brightnesses, so what sits on it is always
  /// white: `colorScheme.onPrimary` turns dark in dark mode and disappears there.
  static const onHeader = Color(0xFFFFFFFF);

  static TechnicianColors of(BuildContext context) =>
      Theme.of(context).extension<TechnicianColors>() ?? light;

  /// The colour for one bull, stable across every screen and both brightnesses.
  Color strawFor(String? bullCode) {
    final key = (bullCode ?? '').trim();
    if (key.isEmpty) return strawPalette.first;
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return strawPalette[hash % strawPalette.length];
  }

  @override
  TechnicianColors copyWith({
    Color? primaryStrong,
    Color? dangerContainer,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? neutralContainer,
    Color? onNeutralContainer,
    List<Color>? strawPalette,
    Color? header,
    Color? pageBackground,
    Color? cardSurface,
    Color? cardBorder,
  }) => TechnicianColors(
    primaryStrong: primaryStrong ?? this.primaryStrong,
    dangerContainer: dangerContainer ?? this.dangerContainer,
    successContainer: successContainer ?? this.successContainer,
    onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
    neutralContainer: neutralContainer ?? this.neutralContainer,
    onNeutralContainer: onNeutralContainer ?? this.onNeutralContainer,
    strawPalette: strawPalette ?? this.strawPalette,
    header: header ?? this.header,
    pageBackground: pageBackground ?? this.pageBackground,
    cardSurface: cardSurface ?? this.cardSurface,
    cardBorder: cardBorder ?? this.cardBorder,
  );

  @override
  TechnicianColors lerp(TechnicianColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return TechnicianColors(
      primaryStrong: mix(primaryStrong, other.primaryStrong),
      dangerContainer: mix(dangerContainer, other.dangerContainer),
      successContainer: mix(successContainer, other.successContainer),
      onSuccessContainer: mix(onSuccessContainer, other.onSuccessContainer),
      neutralContainer: mix(neutralContainer, other.neutralContainer),
      onNeutralContainer: mix(onNeutralContainer, other.onNeutralContainer),
      header: mix(header, other.header),
      pageBackground: mix(pageBackground, other.pageBackground),
      cardSurface: mix(cardSurface, other.cardSurface),
      cardBorder: mix(cardBorder, other.cardBorder),
      strawPalette: [
        for (var i = 0; i < strawPalette.length; i++)
          mix(strawPalette[i], other.strawPalette[i % other.strawPalette.length]),
      ],
    );
  }
}

/// Wraps a subtree in the technician theme. Use once, around the shell.
class TechnicianTheme extends StatelessWidget {
  const TechnicianTheme({super.key, required this.child, this.english = false});

  final Widget child;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final themed = TelemedTheme.themeFor(base);
    final dark = themed.brightness == Brightness.dark;
    final colors = dark ? TechnicianColors.dark : TechnicianColors.light;
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      borderSide: BorderSide(color: colors.cardBorder),
    );
    return Theme(
      data: themed.copyWith(
        extensions: [
          ...themed.extensions.values,
          colors,
        ],
        // The page is grey-green and the cards are white with a hairline border. Everything inside the workspace that
        // already asked the theme for `surface` or `dividerColor` therefore lands on the reference palette without
        // each screen naming a colour of its own.
        colorScheme: themed.colorScheme.copyWith(
          surface: colors.pageBackground,
          surfaceContainerLowest: colors.cardSurface,
        ),
        scaffoldBackgroundColor: colors.pageBackground,
        dividerColor: colors.cardBorder,
        appBarTheme: themed.appBarTheme.copyWith(
          backgroundColor: colors.pageBackground,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: themed.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: colors.cardSurface,
          border: fieldBorder,
          enabledBorder: fieldBorder,
          focusedBorder: fieldBorder.copyWith(
            borderSide: BorderSide(color: themed.colorScheme.primary, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
            ),
            // Based on the theme's own label style rather than a bare TextStyle: a bare one drops the Bengali font
            // family and the label falls back to whatever the device picks.
            textStyle: (themed.textTheme.labelLarge ?? const TextStyle()).copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 52),
            side: BorderSide(color: themed.colorScheme.primary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
            ),
            textStyle: (themed.textTheme.labelLarge ?? const TextStyle()).copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        cardTheme: themed.cardTheme.copyWith(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          ),
        ),
        chipTheme: themed.chipTheme.copyWith(
          shape: const StadiumBorder(),
          side: BorderSide.none,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 15, height: 1.6),
        child: child,
      ),
    );
  }
}

/// The type scale from the foundation sheet, so a heading is the same size on every screen.
abstract final class TechnicianText {
  static const screenTitle = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3);
  static const section = TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.35);
  static const body = TextStyle(fontSize: 15, height: 1.6);
  static const form = TextStyle(fontSize: 16, height: 1.5);
  static const label = TextStyle(fontSize: 14, height: 1.45);
  static const helper = TextStyle(fontSize: 14, height: 1.45);
}
