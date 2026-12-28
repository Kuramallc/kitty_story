import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../routing/app_router.dart';
import '../application/audio_providers.dart';
import '../audio/audio_handler.dart';
import 'player_screen.dart';

/// Wraps every screen ([child]) and keeps a slim "now playing" bar under it
/// while a story is playing.
///
/// Narration deliberately keeps going when you leave the player — you might
/// browse for the next story while this one finishes. But until now there was
/// no way back: `/player` is only reachable by pushing from a story, so once
/// popped, the only way to stop playback was the lock screen or the Android
/// notification shade. That is a poor ask of someone holding a sleeping child.
///
/// Tapping the bar reopens the full player; the buttons pause and stop in
/// place. It hides itself on the player screen, where it would be redundant.
class MiniPlayer extends ConsumerStatefulWidget {
  const MiniPlayer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends ConsumerState<MiniPlayer> {
  @override
  void initState() {
    super.initState();
    playerScreensOpen.addListener(_onPlayerScreensChanged);
  }

  @override
  void dispose() {
    playerScreensOpen.removeListener(_onPlayerScreensChanged);
    super.dispose();
  }

  void _onPlayerScreensChanged() {
    // PlayerScreen bumps the count from initState/dispose, i.e. while a frame
    // is being built. Marking this widget dirty right then is illegal — it
    // lives on a different branch of the tree, mounted from MaterialApp's
    // builder rather than under the Navigator — and the rebuild is dropped,
    // with notifyListeners swallowing the error. Repaint next frame instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.watch(audioHandlerOrNullProvider);
    if (handler == null) return widget.child;

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, item) => StreamBuilder<PlaybackState>(
        stream: handler.playbackState,
        builder: (context, state) {
          final bar = _bar(context, handler, item.data, state.data);
          return Column(
            children: [
              Expanded(
                // The bar covers the home indicator, so the screen above it
                // must not leave room for that as well: the two together left
                // an empty strip between them. Here even with nothing to
                // remove, so the whole app isn't re-parented each time the
                // bar comes or goes.
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: bar != null,
                  child: widget.child,
                ),
              ),
              ?bar,
            ],
          );
        },
      ),
    );
  }

  /// The bar, or null when it has nothing to offer.
  Widget? _bar(
    BuildContext context,
    StoryAudioHandler handler,
    MediaItem? item,
    PlaybackState? state,
  ) {
    // Redundant while the full player is up.
    if (playerScreensOpen.value > 0) return null;
    // In the way while typing: it would sit between the field and the keyboard.
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return null;
    // idle means stopped, completed means the story finished — in neither case
    // is there anything to come back to.
    const gone = {AudioProcessingState.idle, AudioProcessingState.completed};
    if (item == null || state == null || gone.contains(state.processingState)) {
      return null;
    }
    // The router itself, not context.push: this widget is mounted from
    // MaterialApp.router's builder, which sits above GoRouter's inherited
    // widget, so there is no GoRouter in this context to read.
    final router = ref.read(appRouterProvider);
    return _Bar(
      title: item.title,
      playing: state.playing,
      onPlayPause: () => state.playing ? handler.pause() : handler.play(),
      onStop: handler.stop,
      // No url: the player attaches to this story as it is, so opening it from
      // a paused bar doesn't start the story up again.
      onOpen: () =>
          router.push('/player', extra: PlayerArgs(title: item.title)),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.title,
    required this.playing,
    required this.onPlayPause,
    required this.onStop,
    required this.onOpen,
  });

  final String title;
  final bool playing;
  final VoidCallback onPlayPause;
  final VoidCallback onStop;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Material(
      color: theme.colorScheme.secondaryContainer,
      // Its own node: without this the label and the tap merge into the whole
      // page, and VoiceOver reads "Now playing" wherever nothing else is.
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          onTap: onOpen,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Icon(Icons.nightlight_round, size: 20, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      semanticsLabel: 'Now playing: $title',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: color),
                    ),
                  ),
                  // Labelled on the icon, not with a tooltip: those need an
                  // Overlay, and this bar sits above the app's.
                  IconButton(
                    onPressed: onPlayPause,
                    icon: Icon(
                      playing ? Icons.pause : Icons.play_arrow,
                      semanticLabel: playing ? 'Pause' : 'Play',
                    ),
                    color: color,
                  ),
                  IconButton(
                    onPressed: onStop,
                    icon: const Icon(Icons.close, semanticLabel: 'Stop'),
                    color: color,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
