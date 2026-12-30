import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/audio_providers.dart';
import '../audio/audio_handler.dart';
import '../../../common/widgets/option_sheet.dart';
import '../../../common/widgets/page_width.dart';
import '../../../theme/app_theme.dart';

/// Navigation payload for the player.
class PlayerArgs {
  const PlayerArgs({this.url, required this.title, this.voiceName});

  /// The narration to load, or null to attach to whatever is already playing.
  ///
  /// Shuffle has already loaded and started a story by the time it opens this
  /// screen; reloading would restart it, and there is no URL to hand over
  /// anyway since the next one is chosen as the last finishes.
  final String? url;

  /// Shown until the handler reports a media item. Shuffle moves on to other
  /// stories, so the live title comes from the handler, not from here.
  final String title;

  /// Whose voice [url] is in.
  final String? voiceName;
}

const _sleepOptions = <int>[2, 5, 10, 30];

/// How many player screens are currently mounted — 0 or 1 in practice.
///
/// The mini-player hides while this is above zero, rather than inspecting the
/// router: the screen itself knows whether it is up, regardless of how
/// navigation got there.
///
/// A count, not a bool, because Flutter builds a replacement State before
/// disposing the one it replaces. With a bool, that order runs `initState`
/// (true) then `dispose` (false), leaving the flag off while the screen is
/// plainly still up.
final ValueNotifier<int> playerScreensOpen = ValueNotifier<int>(0);

/// The bedtime player: large controls, a scrubber, and a sleep timer.
/// Background + lock-screen playback come from the audio_service handler.
///
/// Always dark, whatever the system setting — see [AppTheme.night].
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.args});

  final PlayerArgs args;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  @override
  void initState() {
    super.initState();
    playerScreensOpen.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final url = widget.args.url;
      if (url == null) return; // something is already playing
      final handler = ref.read(audioHandlerProvider);
      await handler.loadStory(
        url: url,
        title: widget.args.title,
        voiceName: widget.args.voiceName,
      );
      // Not awaited: just_audio completes this future when the clip *ends*,
      // so awaiting it parks here for the length of the story.
      unawaited(handler.play());
    });
  }

  @override
  void dispose() {
    playerScreensOpen.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.watch(audioHandlerProvider);
    return Theme(
      data: AppTheme.night,
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.nightSky),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text('Now playing'),
            backgroundColor: Colors.transparent,
          ),
          body: SafeArea(
            child: StreamBuilder<MediaItem?>(
              stream: handler.mediaItem,
              // Shuffle moves between stories while this screen is open, so
              // the title follows the handler rather than the arguments it was
              // opened with. Falls back to those until the first item arrives.
              builder: (context, item) => _NowPlaying(
                handler: handler,
                title: item.data?.title ?? widget.args.title,
                voice: item.data?.artist,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({
    required this.handler,
    required this.title,
    required this.voice,
  });

  final StoryAudioHandler handler;
  final String title;
  final String? voice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final voice = this.voice;
    final controls = [
      Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
      ),
      if (voice != null) ...[
        const SizedBox(height: 4),
        Text(
          voice,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
      const SizedBox(height: 16),
      _ScrubBar(handler: handler),
      const SizedBox(height: 8),
      _Controls(handler: handler),
      const SizedBox(height: 16),
      _SleepTimer(handler: handler),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // A phone on its side is too short to stack them: the picture alone
        // would push Play off the bottom. So they sit side by side.
        if (constraints.maxHeight < 480 &&
            constraints.maxWidth > constraints.maxHeight) {
          return Row(
            children: [
              const Expanded(flex: 2, child: _Artwork()),
              Expanded(
                flex: 3,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: PageWidth(
                      maxWidth: kFormWidth,
                      child: Column(children: controls),
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: PageWidth(
              maxWidth: kFormWidth,
              child: ConstrainedBox(
                // Fills a phone; stays one compact group on a tablet.
                constraints: BoxConstraints(
                  minHeight: min(constraints.maxHeight, 800),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      // The picture gets whatever the rest leaves over. Large
                      // text shrinks it, down to this height, before anything
                      // is pushed off the screen.
                      const Expanded(
                        child: SizedBox(height: 120, child: _Artwork()),
                      ),
                      ...controls,
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The app icon's illustration, its edges dissolving into the sky behind it.
class _Artwork extends StatelessWidget {
  const _Artwork();

  static Widget _fade(Alignment from, Alignment to, Widget child) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => LinearGradient(
      begin: from,
      end: to,
      colors: const [
        Colors.transparent,
        Colors.black,
        Colors.black,
        Colors.transparent,
      ],
      stops: const [0, 0.1, 0.9, 1],
    ).createShader(bounds),
    child: child,
  );

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 1,
      child: _fade(
        Alignment.topCenter,
        Alignment.bottomCenter,
        _fade(
          Alignment.centerLeft,
          Alignment.centerRight,
          Image.asset('assets/player/night.jpg', excludeFromSemantics: true),
        ),
      ),
    ),
  );
}

String _clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// For screen readers, which read "1:12" out as a time of day.
String _spoken(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  return [
    if (minutes > 0) '$minutes ${minutes == 1 ? 'minute' : 'minutes'}',
    '$seconds ${seconds == 1 ? 'second' : 'seconds'}',
  ].join(' ');
}

class _ScrubBar extends StatefulWidget {
  const _ScrubBar({required this.handler});

  final StoryAudioHandler handler;

  @override
  State<_ScrubBar> createState() => _ScrubBarState();
}

class _ScrubBarState extends State<_ScrubBar> {
  /// Where the thumb has been dragged to, or null when nobody is holding it.
  /// The story only jumps on release: following the thumb would stutter
  /// through scraps of narration all the way along.
  double? _drag;

  Future<void> _seek(double ms) async {
    await widget.handler.seek(Duration(milliseconds: ms.round()));
    if (mounted) setState(() => _drag = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Equal-width digits, so the times don't shuffle about as they count.
    final timeStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return StreamBuilder<Duration?>(
      stream: widget.handler.durationStream,
      builder: (context, durSnap) {
        final duration = durSnap.data ?? Duration.zero;
        final maxMs = duration.inMilliseconds.toDouble();
        final sliderMax = maxMs <= 0 ? 1.0 : maxMs;
        return StreamBuilder<Duration>(
          stream: widget.handler.positionStream,
          builder: (context, posSnap) {
            final playedMs = (posSnap.data ?? Duration.zero).inMilliseconds;
            final posMs = (_drag ?? playedMs.toDouble()).clamp(0.0, sliderMax);
            final position = Duration(milliseconds: posMs.round());
            return Column(
              children: [
                Slider(
                  value: posMs,
                  max: sliderMax,
                  onChanged: (v) => setState(() => _drag = v),
                  onChangeEnd: _seek,
                  semanticFormatterCallback: (v) =>
                      '${_spoken(Duration(milliseconds: v.round()))} '
                      'of ${_spoken(duration)}',
                ),
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_clock(position), style: timeStyle),
                        Text(_clock(duration), style: timeStyle),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.handler});

  final StoryAudioHandler handler;

  @override
  Widget build(BuildContext context) {
    // The icons have "10" drawn into them, so they and
    // [StoryAudioHandler.skip] have to change together.
    final seconds = StoryAudioHandler.skip.inSeconds;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          iconSize: 44,
          icon: const Icon(Icons.replay_10),
          tooltip: 'Back $seconds seconds',
          onPressed: handler.rewind,
        ),
        const SizedBox(width: 16),
        StreamBuilder<bool>(
          stream: handler.playingStream,
          builder: (context, snap) {
            final playing = snap.data ?? false;
            return FilledButton(
              onPressed: () => playing ? handler.pause() : handler.play(),
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(20),
              ),
              child: Icon(
                playing ? Icons.pause : Icons.play_arrow,
                size: 40,
                semanticLabel: playing ? 'Pause' : 'Play',
              ),
            );
          },
        ),
        const SizedBox(width: 16),
        IconButton(
          iconSize: 44,
          icon: const Icon(Icons.forward_10),
          tooltip: 'Forward $seconds seconds',
          onPressed: handler.fastForward,
        ),
      ],
    );
  }
}

class _SleepTimer extends StatelessWidget {
  const _SleepTimer({required this.handler});

  final StoryAudioHandler handler;

  Future<void> _pick(BuildContext context) async {
    final minutes = await showOptionSheet<int>(
      context,
      title: 'Pause after…',
      options: _sleepOptions,
      label: (m) => '$m minutes',
      icon: Icons.bedtime_outlined,
    );
    if (minutes != null) handler.setSleepTimer(Duration(minutes: minutes));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<Duration?>(
      valueListenable: handler.sleepRemaining,
      builder: (context, remaining, _) {
        if (remaining != null) {
          return Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Icon(Icons.bedtime, size: 18),
              Text(
                'Sleeping in ${_clock(remaining)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextButton(
                onPressed: () => handler.setSleepTimer(null),
                child: const Text('Cancel'),
              ),
            ],
          );
        }
        return OutlinedButton.icon(
          onPressed: () => _pick(context),
          icon: const Icon(Icons.bedtime_outlined),
          label: const Text('Sleep timer'),
          // Quieter than the theme's full-size buttons: Play is the control
          // that matters here.
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(64, 44),
            textStyle: theme.textTheme.labelLarge,
          ),
        );
      },
    );
  }
}
