import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kitty_story/src/features/player/application/audio_providers.dart';
import 'package:kitty_story/src/features/player/audio/audio_handler.dart';
import 'package:kitty_story/src/features/player/presentation/mini_player.dart';
import 'package:kitty_story/src/features/player/presentation/player_screen.dart';
import 'package:kitty_story/src/routing/app_router.dart';
import 'package:kitty_story/src/theme/app_theme.dart';

/// A story part-way through playing, with no audio plugin behind it.
class _Handler extends BaseAudioHandler implements StoryAudioHandler {
  _Handler() {
    mediaItem.add(
      const MediaItem(id: 'url', title: 'Luna', artist: "In Dad's voice"),
    );
    setPlaying(true);
  }

  final seeks = <Duration>[];

  void setPlaying(bool playing) => playbackState.add(
    PlaybackState(
      playing: playing,
      processingState: AudioProcessingState.ready,
    ),
  );

  @override
  final sleepRemaining = ValueNotifier<Duration?>(null);
  @override
  bool get playing => playbackState.value.playing;
  @override
  Duration get position => const Duration(seconds: 72);
  @override
  Stream<bool> get playingStream => playbackState.map((s) => s.playing);
  @override
  Stream<Duration> get positionStream => Stream.value(position);
  @override
  Stream<Duration?> get durationStream =>
      Stream.value(const Duration(minutes: 3));
  @override
  Future<void> seek(Duration position) async => seeks.add(position);
  @override
  Future<void> loadStory({
    required String url,
    required String title,
    String? voiceName,
  }) async {}
  @override
  void setSleepTimer(Duration? total) => sleepRemaining.value = total;
}

void main() {
  late _Handler handler;
  setUp(() => handler = _Handler());

  void useScreen(WidgetTester tester, Size size) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('player', () {
    Future<void> open(
      WidgetTester tester, {
      double textScale = 1,
      Size size = const Size(390, 844),
    }) async {
      useScreen(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioHandlerProvider.overrideWithValue(handler)],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const PlayerScreen(args: PlayerArgs(title: 'Luna')),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('stays dark when the phone is in light mode, sheet included', (
      tester,
    ) async {
      await open(tester);
      final sky = AppTheme.night.colorScheme.surface;
      Color surfaceAt(Finder f) =>
          Theme.of(tester.element(f)).colorScheme.surface;
      expect(surfaceAt(find.text('Luna')), sky);

      await tester.tap(find.text('Sleep timer'));
      await tester.pumpAndSettle();
      expect(surfaceAt(find.text('10 minutes')), sky);
    });

    testWidgets('names whose voice is reading', (tester) async {
      await open(tester);
      expect(find.text("In Dad's voice"), findsOneWidget);
    });

    testWidgets('the skip buttons say, show and do the same number', (
      tester,
    ) async {
      await open(tester);
      final seconds = StoryAudioHandler.skip.inSeconds;
      expect(find.byTooltip('Back $seconds seconds'), findsOneWidget);
      expect(find.byTooltip('Forward $seconds seconds'), findsOneWidget);
      // These glyphs have the number drawn into them.
      expect(seconds, 10);
      expect(find.byIcon(Icons.replay_10), findsOneWidget);
      expect(find.byIcon(Icons.forward_10), findsOneWidget);
    });

    testWidgets('dragging the scrubber jumps once, on release', (tester) async {
      await open(tester);
      final slider = find.byType(Slider);
      final gesture = await tester.startGesture(tester.getCenter(slider));
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      expect(handler.seeks, isEmpty);

      await gesture.up();
      await tester.pump();
      expect(handler.seeks, hasLength(1));
    });

    testWidgets('every control has a name for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.bySemanticsLabel('Pause'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(Slider)),
        isSemantics(value: '1 minute 12 seconds of 3 minutes 0 seconds'),
      );
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('large text shrinks the picture, not the controls', (
      tester,
    ) async {
      // The largest size that still leaves everything on one phone screen.
      await open(tester, textScale: 2.3);
      expect(tester.takeException(), isNull);
      for (final control in [
        find.byType(Slider),
        find.byIcon(Icons.pause),
        find.text('Sleep timer'),
      ]) {
        expect(tester.getRect(control).bottom, lessThan(844));
      }
    });

    // Regression: stacked, the picture left half of Play below the screen.
    testWidgets('on its side, the picture makes way for the controls', (
      tester,
    ) async {
      await open(tester, size: const Size(844, 390));
      expect(tester.takeException(), isNull);
      final picture = tester.getRect(find.byType(Image));
      for (final control in [
        find.byType(Slider),
        find.byIcon(Icons.replay_10),
        find.byIcon(Icons.pause),
        find.byIcon(Icons.forward_10),
        find.text('Sleep timer'),
      ]) {
        final rect = tester.getRect(control);
        // Clear of the home indicator's 21pt, and beside the picture.
        expect(rect.bottom, lessThan(390 - 21));
        expect(rect.left, greaterThan(picture.right));
      }
    });
  });

  group('now-playing bar', () {
    late GoRouter router;
    late EdgeInsets seenPadding;
    PlayerArgs? opened;

    setUp(() {
      opened = null;
      router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) {
              seenPadding = MediaQuery.paddingOf(context);
              return const Scaffold();
            },
          ),
          GoRoute(
            path: '/player',
            builder: (_, state) {
              opened = state.extra! as PlayerArgs;
              return const Scaffold();
            },
          ),
        ],
      );
    });

    Future<void> open(WidgetTester tester) async {
      useScreen(tester, const Size(390, 844));
      tester.view.padding = const FakeViewPadding(bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioHandlerOrNullProvider.overrideWithValue(handler),
            appRouterProvider.overrideWithValue(router),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (_, child) => MiniPlayer(child: child!),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('leaves room for the home indicator exactly once', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Luna'), findsOneWidget);
      expect(seenPadding.bottom, 0);

      handler.mediaItem.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsNothing);
      expect(seenPadding.bottom, 34);
    });

    testWidgets('gets out of the way of the keyboard', (tester) async {
      await open(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pump();
      expect(find.text('Luna'), findsNothing);
    });

    testWidgets('reopens the player without reloading the story', (
      tester,
    ) async {
      await open(tester);
      handler.setPlaying(false);
      await tester.pump();
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      // A url would load it again and set a paused story playing.
      expect(opened?.url, isNull);
      expect(opened?.title, 'Luna');
    });

    testWidgets('its buttons have names for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.bySemanticsLabel('Pause'), findsOneWidget);
      expect(find.bySemanticsLabel('Stop'), findsOneWidget);
      semantics.dispose();
    });

    // Regression: the bar's label and tap merged into the page around it, so
    // VoiceOver read "Now playing" over any blank part of the whole screen.
    testWidgets('is a button of its own size to screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      final bar = tester.getSemantics(find.bySemanticsLabel(RegExp('^Now')));
      expect(bar, isSemantics(isButton: true, hasTapAction: true));
      expect(bar.rect.height, lessThan(120));
      semantics.dispose();
    });
  });
}
