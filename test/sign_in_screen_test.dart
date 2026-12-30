import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitty_story/src/features/auth/application/auth_controller.dart';
import 'package:kitty_story/src/features/auth/presentation/sign_in_screen.dart';
import 'package:kitty_story/src/theme/app_theme.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

class _Idle extends AuthController {
  @override
  Future<void> build() async {}
}

void main() {
  Future<void> pump(WidgetTester tester, ThemeData theme) => tester.pumpWidget(
    ProviderScope(
      overrides: [authControllerProvider.overrideWith(_Idle.new)],
      child: MaterialApp(theme: theme, home: const SignInScreen()),
    ),
  );

  final onIPhone = TargetPlatformVariant.only(TargetPlatform.iOS);

  // Regression: left at its default the button is black, and on the dark theme
  // that was black on near-black — there, but next to invisible.
  testWidgets("Apple's button stands out in light and dark", (tester) async {
    SignInWithAppleButtonStyle style() => tester
        .widget<SignInWithAppleButton>(find.byType(SignInWithAppleButton))
        .style;

    await pump(tester, AppTheme.light);
    await tester.pumpAndSettle();
    expect(style(), SignInWithAppleButtonStyle.black);

    await pump(tester, AppTheme.dark);
    await tester.pumpAndSettle();
    expect(style(), SignInWithAppleButtonStyle.white);
  }, variant: onIPhone);

  // Apple asks that its button be no smaller than the others.
  testWidgets("Apple's button is as tall as the rest", (tester) async {
    await pump(tester, AppTheme.light);
    await tester.pumpAndSettle();
    final apple = tester.getSize(find.byType(SignInWithAppleButton));
    final google = tester.getSize(find.bySubtype<OutlinedButton>());
    final email = tester.getSize(find.bySubtype<FilledButton>());
    expect(apple, google);
    expect(apple, email);
  }, variant: onIPhone);
}
