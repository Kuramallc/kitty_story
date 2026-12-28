import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitty_story/src/common/errors.dart';
import 'package:kitty_story/src/common/widgets/async_value_widget.dart';

void main() {
  final quota = FirebaseException(
    plugin: 'firebase_functions',
    code: 'resource-exhausted',
    message: "You've reached the free plan's weekly limit.",
    stackTrace: StackTrace.current,
  );

  test('shows the server message, not the stack trace', () {
    // The guard is only meaningful if toString() really does leak frames.
    expect(quota.toString(), contains('#0'));
    expect(friendlyError(quota), "You've reached the free plan's weekly limit.");
  });

  test('falls back when there is nothing useful to say', () {
    expect(friendlyError(Exception('boom')), 'please try again.');
    expect(friendlyError(Exception('boom'), fallback: 'Nope.'), 'Nope.');
    final blank = FirebaseException(plugin: 'p', code: 'c', message: '');
    expect(friendlyError(blank), 'please try again.');
  });

  testWidgets('a page that fails to load says so without the exception', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AsyncValueWidget<int>(
          value: AsyncValue.error(quota, StackTrace.empty),
          data: (_) => const SizedBox(),
        ),
      ),
    );
    final shown = tester.widget<Text>(find.byType(Text)).data!;
    expect(shown, contains('Check your connection'));
    expect(shown, isNot(contains('firebase_functions')));
  });
}
