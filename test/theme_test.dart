import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitty_story/src/theme/app_theme.dart';

void main() {
  // Regression: the FilledButton theme must not force an infinite min width,
  // or FilledButtons placed in a Row (e.g. the community detail action bar and
  // the player controls) fail to lay out and the screen renders blank.
  testWidgets('FilledButton lays out inside a Row', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: Row(
            children: [
              const Text('left'),
              const Spacer(),
              FilledButton(onPressed: () {}, child: const Text('Play')),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Play'), findsOneWidget);
  });

  testWidgets('filled and outlined buttons are the same size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Column(
          children: [
            FilledButton(onPressed: () {}, child: const Text('Go')),
            OutlinedButton(onPressed: () {}, child: const Text('Go')),
          ],
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(FilledButton)),
      tester.getSize(find.byType(OutlinedButton)),
    );
  });

  test('the bedtime player is readable all the way down its sky', () {
    double contrast(Color a, Color b) {
      final l = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (l[1] + 0.05) / (l[0] + 0.05);
    }

    final night = AppTheme.night.colorScheme;
    for (final behind in [
      ...AppTheme.nightSky.colors,
      night.surfaceContainerLow, // the sleep-timer sheet
    ]) {
      // Titles, secondary text, and the gold on buttons and the scrubber.
      for (final text in [
        night.onSurface,
        night.onSurfaceVariant,
        night.primary,
      ]) {
        expect(contrast(text, behind), greaterThan(4.5));
      }
      // The sleep timer's outline needs 3:1, as a control's edge does.
      expect(contrast(night.outline, behind), greaterThan(3));
    }
    expect(contrast(night.onPrimary, night.primary), greaterThan(4.5));
  });

  // Material's letter-spacing is drawn for Roboto and reads as loose in
  // San Francisco. Android keeps it.
  testWidgets(
    'only iOS text is tightened to suit its own font',
    (tester) async {
      late TextStyle body;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) {
              body = Theme.of(context).textTheme.bodyLarge!;
              return const SizedBox();
            },
          ),
        ),
      );
      final onIOS = defaultTargetPlatform == TargetPlatform.iOS;
      expect(body.letterSpacing, onIOS ? isNegative : isPositive);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
