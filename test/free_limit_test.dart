// The Firebase exceptions these repositories throw have protected constructors.
// ignore_for_file: invalid_use_of_protected_member
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitty_story/src/common/widgets/paced_progress.dart';
import 'package:kitty_story/src/features/stories/data/story_repository.dart';
import 'package:kitty_story/src/features/stories/domain/story.dart';
import 'package:kitty_story/src/features/stories/presentation/story_detail_screen.dart';
import 'package:kitty_story/src/features/subscription/data/subscription_repository.dart';
import 'package:kitty_story/src/features/subscription/presentation/paywall_screen.dart';
import 'package:kitty_story/src/features/voices/data/voice_repository.dart';
import 'package:kitty_story/src/features/voices/domain/voice_profile.dart';
import 'package:kitty_story/src/theme/app_theme.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class _Voices extends Fake implements VoiceRepository {
  _Voices(this.names);

  final List<String> names;

  @override
  Future<List<VoiceProfile>> fetchVoices() async => [
    for (final name in names)
      VoiceProfile(id: name, name: name, status: VoiceStatus.ready),
  ];
}

class _Stories extends Fake implements StoryRepository {
  final narration = Completer<String>();

  @override
  Future<String> synthesize({required Story story, required String voiceId}) =>
      narration.future;
}

class _Subscriptions extends Fake implements SubscriptionRepository {
  @override
  Future<Offering?> currentOffering() async {
    const context = PresentedOfferingContext('default', null, null);
    const product = StoreProduct('id', '', '', 1.99, r'$1.99', 'USD');
    const package = Package('m', PackageType.monthly, product, context);
    return const Offering('default', '', {}, [package]);
  }
}

void main() {
  const story = Story(
    id: 's',
    source: StorySource.generated,
    title: 'Luna',
    text: 'Once upon a time.',
  );
  const limit = 'You have used your 2 free stories this week.';

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    _Stories? stories,
    List<String> voices = const ['Dad'],
    double textScale = 1,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        voiceRepositoryProvider.overrideWithValue(_Voices(voices)),
        storyRepositoryProvider.overrideWithValue(stories ?? _Stories()),
        subscriptionRepositoryProvider.overrideWithValue(_Subscriptions()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );

  // Regression: this screen had its own copy of the "tell it in a voice" flow,
  // which reported the limit as a passing error and never offered the upgrade.
  testWidgets('running out of free stories offers the upgrade', (tester) async {
    final stories = _Stories();
    await pump(tester, const StoryDetailScreen(story: story), stories: stories);
    await tester.tap(find.text('Tell it in a voice'));
    await tester.pump();
    stories.narration.completeError(
      FirebaseFunctionsException(code: 'resource-exhausted', message: limit),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kitty Stories Unlimited'), findsOneWidget);
    expect(find.text(limit), findsOneWidget);
    // Not still "preparing" behind the sheet.
    expect(find.text('Tell it in a voice'), findsOneWidget);
  });

  testWidgets('the progress bar waits for a voice to be picked', (
    tester,
  ) async {
    await pump(
      tester,
      const StoryDetailScreen(story: story),
      voices: ['Dad', 'Grandma'],
    );
    await tester.tap(find.text('Tell it in a voice'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Whose voice should tell it?'), findsOneWidget);
    expect(find.byType(PacedProgress), findsNothing);

    await tester.tap(find.text('Grandma'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PacedProgress), findsOneWidget);
  });

  // App Store 3.1.2 needs the price, the renewal terms and both links to be
  // reachable here. Large text used to push them off the bottom of the sheet.
  for (final textScale in [1.0, 3.1]) {
    testWidgets('the upgrade sheet reads to the end at ${textScale}x text', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPaywall(context, reason: limit),
              child: const Text('Open'),
            ),
          ),
        ),
        textScale: textScale,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final text in ['Terms of Use', 'Privacy Policy']) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        final rect = tester.getRect(find.text(text));
        expect(rect.bottom, lessThanOrEqualTo(568));
        expect(rect.right, lessThanOrEqualTo(320));
      }
    });
  }
}
