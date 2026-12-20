import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';

import 'public_media_cache.dart';

/// One-to-one call presentation shared by the user and partner apps.
/// Media widgets are supplied by the call session so controls can be tested
/// without starting a camera or joining a room.
class PraniCallScreen extends StatefulWidget {
  const PraniCallScreen({
    super.key,
    required this.english,
    required this.peer,
    required this.video,
    required this.connected,
    required this.mic,
    required this.camera,
    required this.speaker,
    required this.busy,
    required this.status,
    required this.onBack,
    required this.onEnd,
    this.startedAt,
    this.remainingSeconds,
    this.peerAvatar,
    this.remoteVideo,
    this.localVideo,
    this.error,
    this.onRetry,
    this.onMic,
    this.onCamera,
    this.onSpeaker,
    this.onSwitchCamera,
  });

  final bool english, video, connected, mic, camera, speaker, busy;
  final String peer;
  final String? status, error;
  final String? peerAvatar;
  final DateTime? startedAt;
  final int? remainingSeconds;
  final Widget? remoteVideo, localVideo;
  final VoidCallback onBack, onEnd;
  final VoidCallback? onRetry, onMic, onCamera, onSpeaker, onSwitchCamera;

  @override
  State<PraniCallScreen> createState() => _PraniCallScreenState();
}

class _PraniCallScreenState extends State<PraniCallScreen> {
  bool controls = true, swapped = false;
  Offset previewPosition = const Offset(1, 0);
  Timer? hideTimer;

  String t(String bn, String en) => widget.english ? en : bn;

  void scheduleHide() {
    hideTimer?.cancel();
    if (widget.connected && widget.video && widget.remoteVideo != null) {
      hideTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => controls = false);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    scheduleHide();
  }

  @override
  void didUpdateWidget(PraniCallScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connected != widget.connected ||
        oldWidget.video != widget.video ||
        (oldWidget.remoteVideo == null) != (widget.remoteVideo == null)) {
      controls = true;
      scheduleHide();
    }
    if (widget.localVideo == null || widget.remoteVideo == null) {
      swapped = false;
    }
  }

  @override
  void dispose() {
    hideTimer?.cancel();
    super.dispose();
  }

  void toggleControls() {
    if (!widget.connected || !widget.video) return;
    setState(() => controls = !controls);
    if (controls) {
      scheduleHide();
    } else {
      hideTimer?.cancel();
    }
  }

  void interact(VoidCallback? action) {
    if (action == null) return;
    scheduleHide();
    action();
  }

  Future<void> more(ColorScheme colors) async {
    hideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: colors.surfaceContainerHigh,
      builder: (context) => Theme(
        data: ThemeData(colorScheme: colors, useMaterial3: true),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: Text(t('চ্যাটে ফিরুন', 'Return to chat')),
                onTap: () {
                  Navigator.pop(context);
                  widget.onBack();
                },
              ),
              ListTile(
                leading: const Icon(Icons.cameraswitch_outlined),
                title: Text(t('ক্যামেরা বদলান', 'Switch camera')),
                enabled: widget.onSwitchCamera != null && !widget.busy,
                onTap: widget.onSwitchCamera == null || widget.busy
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.onSwitchCamera?.call();
                      },
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) scheduleHide();
  }

  Widget avatar(ColorScheme colors, {bool small = false}) {
    final name = widget.peer.trim();
    final uri = Uri.tryParse(widget.peerAvatar ?? '');
    final photo =
        !small &&
        uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || uri.scheme == 'http');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: small ? 24 : 56,
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          foregroundImage: photo ? publicMediaImage(uri.toString()) : null,
          onForegroundImageError: photo ? (_, _) {} : null,
          child: Icon(
            !widget.connected
                ? (widget.video ? Icons.videocam_outlined : Icons.call_outlined)
                : Icons.person_outline,
            size: small ? 28 : 64,
          ),
        ),
        if (!small && name.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            name,
            textAlign: TextAlign.center,
            style: TelemedTheme.of(context).textTheme.titleLarge
                ?.copyWith(color: colors.onSurface, height: 1.5),
          ),
        ],
        if (!small &&
            widget.connected &&
            widget.video &&
            widget.remoteVideo == null &&
            widget.status == null) ...[
          const SizedBox(height: 8),
          Text(
            t('ক্যামেরা বন্ধ', 'Camera off'),
            style: TelemedTheme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant, height: 1.5),
          ),
        ],
      ],
    );
  }

  Widget actionButton({
    required ColorScheme colors,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool? selected,
    bool end = false,
  }) {
    final background = end
        ? colors.error
        : selected == true
        ? colors.primaryContainer
        : colors.surfaceContainerHighest;
    final foreground = end
        ? colors.onError
        : selected == true
        ? colors.onPrimaryContainer
        : colors.onSurface;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        toggled: selected,
        child: IconButton(
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            disabledForegroundColor: colors.onSurfaceVariant,
            minimumSize: const Size.square(48),
          ),
          icon: Icon(icon),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      TelemedTheme(child: Builder(builder: _buildTelemedContent));

  Widget _buildTelemedContent(BuildContext context) {
    // The media surface uses the dark Material palette in either app theme.
    final colors = ColorScheme.fromSeed(
      seedColor: TelemedTheme.of(context).colorScheme.primary,
      brightness: Brightness.dark,
    );
    final showPreview =
        widget.video &&
        widget.connected &&
        (widget.localVideo != null || widget.camera);
    final canSwap =
        showPreview && widget.remoteVideo != null && widget.localVideo != null;
    final mainVideo = swapped && canSwap
        ? widget.localVideo
        : widget.remoteVideo;
    final preview = swapped && canSwap ? widget.remoteVideo : widget.localVideo;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: colors.scrim),
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              key: const ValueKey('call-main-video'),
              behavior: HitTestBehavior.opaque,
              onTap: toggleControls,
              child: widget.error != null
                  ? const SizedBox.expand()
                  : mainVideo != null && widget.video
                  ? mainVideo
                  : widget.video && widget.connected
                  ? Align(
                      alignment: const Alignment(0, -.12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam_outlined,
                            size: 40,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t('ডাক্তারের ভিডিও', "Doctor's video"),
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: avatar(colors),
                      ),
                    ),
            ),
            if (widget.video && mainVideo != null && controls)
              IgnorePointer(
                child: Column(
                  children: [
                    Container(
                      height: 160,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colors.scrim.withValues(alpha: .9),
                            colors.scrim.withValues(alpha: .65),
                            colors.scrim.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      height: 128,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colors.scrim.withValues(alpha: 0),
                            colors.scrim.withValues(alpha: .65),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final height = constraints.maxHeight;
                  final previewWidth = width < 380 ? 88.0 : 100.0;
                  final previewHeight = previewWidth * 1.35;
                  final leftLimit = (width - previewWidth - 24).clamp(
                    0.0,
                    double.infinity,
                  );
                  final topInset = controls ? 84.0 : 12.0;
                  final verticalLimit =
                      (height - topInset - previewHeight - (controls ? 84 : 12))
                          .clamp(0.0, double.infinity);
                  return Stack(
                    children: [
                      if (showPreview && height > 250)
                        Positioned(
                          key: const ValueKey('call-preview'),
                          left: 12 + previewPosition.dx * leftLimit,
                          top: topInset + previewPosition.dy * verticalLimit,
                          width: previewWidth,
                          height: previewHeight,
                          child: Semantics(
                            label: canSwap
                                ? t('ভিডিওর অবস্থান বদলান', 'Swap video views')
                                : t('নিজের ভিডিও', 'Your video'),
                            child: GestureDetector(
                              onPanUpdate: (details) {
                                setState(() {
                                  previewPosition = Offset(
                                    (previewPosition.dx +
                                            details.delta.dx /
                                                (leftLimit == 0
                                                    ? 1
                                                    : leftLimit))
                                        .clamp(0.0, 1.0),
                                    (previewPosition.dy +
                                            details.delta.dy /
                                                (verticalLimit == 0
                                                    ? 1
                                                    : verticalLimit))
                                        .clamp(0.0, 1.0),
                                  );
                                });
                              },
                              onTap: canSwap
                                  ? () => setState(() => swapped = !swapped)
                                  : null,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  TelemedTokens.radiusControl,
                                ),
                                child: ColoredBox(
                                  color: colors.surfaceContainerHighest,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      preview ??
                                          Center(
                                            child: Text(
                                              t('আপনি', 'You'),
                                              style: TextStyle(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                          ),
                                      if (preview == null)
                                        IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                color: colors.onSurface,
                                                width: 2,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    TelemedTokens.radiusControl,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      if (controls &&
                                          !widget.video &&
                                          widget.onSwitchCamera != null &&
                                          !swapped)
                                        Positioned(
                                          top: 0,
                                          right: 0,
                                          child: IconButton(
                                            tooltip: t(
                                              'ক্যামেরা বদলান',
                                              'Switch camera',
                                            ),
                                            onPressed: widget.busy
                                                ? null
                                                : () => interact(
                                                    widget.onSwitchCamera,
                                                  ),
                                            style: IconButton.styleFrom(
                                              backgroundColor: colors
                                                  .surfaceContainerHighest,
                                              foregroundColor: colors.onSurface,
                                              minimumSize: const Size.square(
                                                48,
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.cameraswitch_outlined,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (controls && widget.video && widget.connected)
                        Positioned(
                          top: 8,
                          left: 16,
                          right: 16,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.peer,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TelemedTheme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            color: colors.onSurface,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    if (widget.startedAt != null)
                                      _CallClock(
                                        startedAt: widget.startedAt!,
                                        colors: colors,
                                      ),
                                  ],
                                ),
                              ),
                              Tooltip(
                                message: t('আরও', 'More options'),
                                child: InkWell(
                                  onTap: () => more(colors),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.wifi,
                                          size: 16,
                                          color: colors.onPrimaryContainer,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          t('সংযোগ আছে', 'Connected'),
                                          style: TextStyle(
                                            color: colors.onPrimaryContainer,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if ((controls || !widget.video || !widget.connected) &&
                          !(widget.video && widget.connected))
                        Positioned(
                          top: 8,
                          left: 12,
                          right: 12,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              IconButton(
                                tooltip: widget.connected
                                    ? t('চ্যাটে ফিরুন', 'Return to chat')
                                    : t('ফিরুন', 'Back'),
                                onPressed: widget.onBack,
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  foregroundColor: colors.onSurface,
                                  minimumSize: const Size.square(48),
                                ),
                                icon: Icon(
                                  widget.connected
                                      ? Icons.keyboard_arrow_down
                                      : Icons.arrow_back,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.peer,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TelemedTheme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            color: colors.onSurface,
                                            height: 1.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (widget.status != null)
                                      Container(
                                        margin: const EdgeInsets.only(top: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          widget.status!,
                                          style: TelemedTheme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color:
                                                    colors.onPrimaryContainer,
                                              ),
                                        ),
                                      )
                                    else if (widget.startedAt != null)
                                      _CallClock(
                                        startedAt: widget.startedAt!,
                                        colors: colors,
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 56),
                            ],
                          ),
                        ),
                      if (controls || !widget.video || !widget.connected)
                        Positioned(
                          bottom: 12,
                          left: 12,
                          right: 12,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 360),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: widget.video
                                      ? Colors.transparent
                                      : colors.surfaceContainerHigh.withValues(
                                          alpha: .94,
                                        ),
                                  borderRadius: BorderRadius.circular(
                                    TelemedTokens.radiusSheet,
                                  ),
                                  border: widget.video
                                      ? null
                                      : Border.all(
                                          color: colors.outlineVariant,
                                        ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    TelemedTokens.spaceSM,
                                  ),
                                  child: Row(
                                    mainAxisSize: widget.video
                                        ? MainAxisSize.max
                                        : MainAxisSize.min,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      if (widget.connected) ...[
                                        actionButton(
                                          colors: colors,
                                          label: widget.mic
                                              ? t(
                                                  'মাইক বন্ধ করুন',
                                                  'Mute microphone',
                                                )
                                              : t(
                                                  'মাইক চালু করুন',
                                                  'Unmute microphone',
                                                ),
                                          icon: widget.mic
                                              ? Icons.mic
                                              : Icons.mic_off,
                                          onPressed: widget.busy
                                              ? null
                                              : () => interact(widget.onMic),
                                          selected: !widget.mic,
                                        ),
                                        actionButton(
                                          colors: colors,
                                          label: widget.camera
                                              ? t(
                                                  'ক্যামেরা বন্ধ করুন',
                                                  'Turn camera off',
                                                )
                                              : t(
                                                  'ক্যামেরা চালু করুন',
                                                  'Turn camera on',
                                                ),
                                          icon: widget.camera
                                              ? Icons.videocam
                                              : Icons.videocam_off,
                                          onPressed: widget.busy
                                              ? null
                                              : () => interact(widget.onCamera),
                                          selected: widget.video
                                              ? null
                                              : widget.camera,
                                        ),
                                        if (widget.video) ...[
                                          actionButton(
                                            colors: colors,
                                            label: t(
                                              'ক্যামেরা বদলান',
                                              'Switch camera',
                                            ),
                                            icon: Icons.cameraswitch_outlined,
                                            onPressed: widget.busy
                                                ? null
                                                : () => interact(
                                                    widget.onSwitchCamera,
                                                  ),
                                          ),
                                          actionButton(
                                            colors: colors,
                                            label: t(
                                              'চ্যাটে ফিরুন',
                                              'Return to chat',
                                            ),
                                            icon: Icons.chat_bubble_outline,
                                            onPressed: widget.onBack,
                                          ),
                                        ] else ...[
                                          actionButton(
                                            colors: colors,
                                            label: t('স্পিকার', 'Speaker'),
                                            icon: widget.speaker
                                                ? Icons.volume_up
                                                : Icons.hearing,
                                            onPressed: widget.busy
                                                ? null
                                                : () => interact(
                                                    widget.onSpeaker,
                                                  ),
                                            selected: widget.speaker,
                                          ),
                                          actionButton(
                                            colors: colors,
                                            label: t('আরও', 'More options'),
                                            icon: Icons.more_horiz,
                                            onPressed: () => more(colors),
                                          ),
                                        ],
                                      ],
                                      actionButton(
                                        colors: colors,
                                        label: t('কল শেষ করুন', 'End call'),
                                        icon: widget.video
                                            ? Icons.close
                                            : Icons.call_end,
                                        onPressed: widget.onEnd,
                                        end: true,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (widget.error != null)
                        Positioned.fill(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  TelemedTokens.spaceXL,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.error!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: colors.onSurface,
                                        height: 1.5,
                                      ),
                                    ),
                                    if (widget.onRetry != null)
                                      TextButton(
                                        onPressed: widget.onRetry,
                                        child: Text(
                                          t('আবার চেষ্টা করুন', 'Retry'),
                                          style: TextStyle(
                                            color: colors.primary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CallClock extends StatefulWidget {
  const _CallClock({required this.startedAt, required this.colors});
  final DateTime startedAt;
  final ColorScheme colors;

  @override
  State<_CallClock> createState() => _CallClockState();
}

class _CallClockState extends State<_CallClock> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = DateTime.now()
        .difference(widget.startedAt)
        .inSeconds
        .clamp(0, 864000);
    final minutes = seconds ~/ 60;
    final text =
        '${minutes.toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: widget.colors.onSurfaceVariant),
    );
  }
}
