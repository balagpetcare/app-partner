import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import 'features/auth/partner_onboarding.dart';
import 'features/auth/partner_onboarding_gate.dart';
import 'core/network/partner_api.dart';
import 'core/presence/presence_service.dart';
import 'core/theme/partner_review_colors.dart';
import 'features/community/community_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PartnerRuntimeConfig.initialize();
  await PresenceService.initialize();
  runApp(const PraniDoctorPartnerApp());
  unawaited(TelemedPush.initialize('com.pranidoctor.partner'));
}

class PraniDoctorPartnerApp extends StatelessWidget {
  const PraniDoctorPartnerApp({super.key});

  ThemeData theme(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xff14532d),
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [
        PartnerReviewColors.forBrightness(brightness),
        // COMMUNITY BEGIN
        brightness == Brightness.dark
            ? CommunityColors.dark
            : CommunityColors.light,
        // COMMUNITY END
      ],
      fontFamily: 'NotoSansBengali',
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Prani Doctor Partner',
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: PartnerOnboardingGate(
      childBuilder: (api) => PartnerOnboarding(api: api),
    ),
  );
}
