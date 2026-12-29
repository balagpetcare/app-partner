import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// In-app video for feed posts and the doctor's own lessons. Nothing plays
/// until the viewer taps play. [source] is asked for the address each time the
/// player is (re)created, so an expired signed link can be renewed by a tap.
class CommunityVideoPlayer extends StatefulWidget {
  const CommunityVideoPlayer({
    super.key,
    required this.source,
    this.posterUrl = '',
    this.durationSec = 0,
    this.startAt = 0,
    this.showControlsBeforePlay = false,
  });
  final Future<String> Function() source;
  final String posterUrl;
  final int durationSec;
  final int startAt;
  final bool showControlsBeforePlay;

  @override
  State<CommunityVideoPlayer> createState() => _CommunityVideoPlayerState();
}

class _CommunityVideoPlayerState extends State<CommunityVideoPlayer> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;
  late int _resumeAt = widget.startAt;

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _drop() {
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_update);
    controller?.dispose();
  }

  void _update() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    if (controller.value.hasError) {
      _drop();
      setState(() => _failed = true);
      return;
    }
    _resumeAt = controller.value.position.inSeconds;
    setState(() {});
  }

  Future<void> _toggle() async {
    if (_loading) return;
    final current = _controller;
    if (current != null) {
      await (current.value.isPlaying ? current.pause() : current.play());
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    VideoPlayerController? created;
    try {
      final uri = Uri.parse(await widget.source());
      if (!uri.hasScheme) throw const FormatException('No video address');
      created = VideoPlayerController.networkUrl(uri);
      await created.initialize();
      if (_resumeAt > 0 && _resumeAt < created.value.duration.inSeconds) {
        await created.seekTo(Duration(seconds: _resumeAt));
      }
      if (!mounted) {
        created.dispose();
        return;
      }
      created.addListener(_update);
      setState(() {
        _controller = created;
        _loading = false;
      });
      await created.play();
    } catch (_) {
      if (_controller == created) _controller = null;
      created?.removeListener(_update);
      created?.dispose();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _openFullscreen() {
    final controller = _controller;
    if (controller == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FullscreenVideo(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: const Color(0xFF1B3A2D),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (controller != null)
                _Surface(controller: controller)
              else if (widget.posterUrl.isNotEmpty)
                Image.network(
                  widget.posterUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              _PlayLayer(
                loading: _loading,
                playing: controller?.value.isPlaying ?? false,
                onTap: _toggle,
              ),
              if (_failed)
                const Positioned(
                  left: 12,
                  right: 12,
                  top: 10,
                  child: Text(
                    'ভিডিও চালানো যায়নি। আবার চাপুন।',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.white),
                  ),
                ),
              if (controller != null || widget.showControlsBeforePlay)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _ControlBar(
                    position: controller?.value.position.inSeconds ?? _resumeAt,
                    duration:
                        controller?.value.duration.inSeconds ??
                        widget.durationSec,
                    onSeek: controller == null
                        ? null
                        : (seconds) =>
                              controller.seekTo(Duration(seconds: seconds)),
                    onFullscreen: controller == null ? null : _openFullscreen,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.controller});
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: controller.value.aspectRatio,
      child: VideoPlayer(controller),
    ),
  );
}

/// Tapping anywhere on the picture plays or pauses; the button is hidden while
/// the video plays so it does not cover it.
class _PlayLayer extends StatelessWidget {
  const _PlayLayer({
    required this.loading,
    required this.playing,
    required this.onTap,
  });
  final bool loading;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: playing ? 'বিরাম দিন' : 'চালু করুন',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: loading
            ? const CircularProgressIndicator(color: Colors.white70)
            : playing
            ? const SizedBox.shrink()
            : const Icon(
                Icons.play_circle_fill_rounded,
                size: 60,
                color: Colors.white70,
              ),
      ),
    ),
  );
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.onFullscreen,
    this.fullscreen = false,
  });
  final int position;
  final int duration;
  final ValueChanged<int>? onSeek;
  final VoidCallback? onFullscreen;
  final bool fullscreen;

  static String _clock(int seconds) {
    String two(int value) => value.toString().padLeft(2, '0');
    final hours = seconds ~/ 3600;
    final rest = '${two(seconds % 3600 ~/ 60)}:${two(seconds % 60)}';
    return hours > 0 ? '$hours:$rest' : rest;
  }

  @override
  Widget build(BuildContext context) {
    final seek = onSeek;
    final max = duration > 0 ? duration : 1;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black54],
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          Text(
            '${_clock(position)} / ${_clock(duration)}',
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
          Expanded(
            child: Slider(
              value: position.clamp(0, max).toDouble(),
              max: max.toDouble(),
              activeColor: Colors.white,
              inactiveColor: Colors.white30,
              onChanged: seek == null ? null : (value) => seek(value.round()),
            ),
          ),
          IconButton(
            tooltip: fullscreen ? 'ছোট করুন' : 'ফুল স্ক্রিন',
            onPressed: onFullscreen,
            color: Colors.white,
            disabledColor: Colors.white38,
            icon: Icon(
              fullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full screen on the same controller, so the position carries over. Wide
/// videos turn the phone sideways; leaving restores the normal state.
class _FullscreenVideo extends StatefulWidget {
  const _FullscreenVideo({required this.controller});
  final VideoPlayerController controller;

  @override
  State<_FullscreenVideo> createState() => _FullscreenVideoState();
}

class _FullscreenVideoState extends State<_FullscreenVideo> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.controller.value.aspectRatio > 1) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final value = controller.value;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Surface(controller: controller),
            _PlayLayer(
              loading: false,
              playing: value.isPlaying,
              onTap: () =>
                  value.isPlaying ? controller.pause() : controller.play(),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _ControlBar(
                position: value.position.inSeconds,
                duration: value.duration.inSeconds,
                onSeek: (seconds) =>
                    controller.seekTo(Duration(seconds: seconds)),
                onFullscreen: () => Navigator.of(context).pop(),
                fullscreen: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
