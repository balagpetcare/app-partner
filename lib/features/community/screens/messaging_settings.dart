import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'blocks.dart';

/// Receive-messages switch (design 09). Only doctors see the switch; the
/// backend answers 403 for other roles, which this screen treats as "not a
/// doctor" and shows an explanatory card instead.
class PartnerMessagingSettingsScreen extends StatefulWidget {
  const PartnerMessagingSettingsScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerMessagingSettingsScreen> createState() =>
      _PartnerMessagingSettingsScreenState();
}

class _PartnerMessagingSettingsScreenState
    extends State<PartnerMessagingSettingsScreen> {
  Future<CommunityJson>? _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.api.messagingSettingFull();
  }

  Future<void> _reload() {
    setState(() {
      _future = widget.api.messagingSettingFull();
    });
    return _future!;
  }

  Future<void> _toggle(bool accepts) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.setMessaging(accepts);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(accepts ? 'বার্তা গ্রহণ চালু হয়েছে।' : 'বার্তা গ্রহণ বন্ধ হয়েছে।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('সেটিংস বদলানো যায়নি। আবার চেষ্টা করুন।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'বার্তা সেটিংস',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<CommunityJson>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(message: 'তথ্য নেই'),
        builder: (context, setting) {
          final isDoctor = setting['isDoctor'] == true;
          if (!isDoctor) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: CommunityBanner(
                tone: CommunityTone.info,
                message: 'বার্তা গ্রহণের সেটিংস শুধুমাত্র ডাক্তারদের জন্য।',
              ),
            );
          }
          final accepts = setting['acceptsMessages'] == true;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.line),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    value: accepts,
                    onChanged: _busy ? null : (value) => _toggle(value),
                    title: const Text(
                      'বার্তা গ্রহণ করুন',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      accepts
                          ? 'সদস্যরা আপনাকে বার্তা পাঠাতে পারবেন।'
                          : 'এই মুহূর্তে নতুন বার্তা নিচ্ছেন না।',
                      style: TextStyle(color: colors.muted),
                    ),
                    secondary: Icon(CommunityIcons.chat, color: colors.primary),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.infoBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'বার্তা বন্ধ থাকলে সদস্যরা দেখবেন যে আপনি বর্তমানে বার্তা নিচ্ছেন না।',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: colors.infoInk,
                  ),
                ),
              ),
              const CommunityMessageRules(),
              CommunityBlocksTile(api: widget.api),
            ],
          );
        },
      ),
    );
  }
}
