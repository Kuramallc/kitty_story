import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitty_story/src/features/subscription/data/subscription_repository.dart';
import 'package:kitty_story/src/features/subscription/presentation/paywall_screen.dart';
import 'package:kitty_story/src/theme/app_theme.dart';

/// The real repository, in a build that has a RevenueCat key.
class _Configured extends SubscriptionRepository {
  @override
  bool get isConfigured => true;
}

/// The plan, as the RevenueCat plugin sends it.
const _offerings = {
  'all': <String, Object>{},
  'current': {
    'identifier': 'kitty-story',
    'serverDescription': '',
    'metadata': <String, Object>{},
    'availablePackages': [
      {
        'identifier': r'$rc_monthly',
        'packageType': 'MONTHLY',
        'product': {
          'identifier': 'kitty_story_pu1',
          'description': '',
          'title': '',
          'price': 1.99,
          'priceString': r'$1.99',
          'currencyCode': 'USD',
        },
        'presentedOfferingContext': {'offeringIdentifier': 'kitty-story'},
      },
    ],
  },
};

void main() {
  const unreachable =
      "Couldn't reach the store.\nCheck your connection and try again.";
  const unavailable =
      "The subscription isn't available in your region yet — "
      'enjoy the free plan!';
  final offline = PlatformException(code: '35');

  Future<void> openPaywall(
    WidgetTester tester,
    Future<Object?> Function() getOfferings,
  ) async {
    const channel = MethodChannel('purchases_flutter');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) => getOfferings());
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          subscriptionRepositoryProvider.overrideWithValue(_Configured()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPaywall(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  // Being offline used to read as "not available in your region", which tells
  // someone ready to subscribe that they can't.
  //
  // Code 23 is the awkward one: iOS sends it both for a store with no product
  // here and for an App Store it couldn't reach.
  for (final (name, error, message) in [
    ('no connection', offline, unreachable),
    (
      'the App Store is down',
      PlatformException(
        code: '23',
        details: {
          'underlyingErrorMessage': 'There was a problem with the App Store.',
          'storeError': {'code': 1, 'domain': 'StoreKit.StoreKitError'},
        },
      ),
      unreachable,
    ),
    (
      'Google Play is down',
      PlatformException(
        code: '2',
        details: {'underlyingErrorMessage': 'SERVICE_UNAVAILABLE'},
      ),
      unreachable,
    ),
    (
      'the App Store has no product here',
      PlatformException(code: '23', details: {'underlyingErrorMessage': ''}),
      unavailable,
    ),
    (
      'Google Play has no product here',
      PlatformException(
        code: '23',
        details: {'underlyingErrorMessage': 'No products could be fetched.'},
      ),
      unavailable,
    ),
  ]) {
    testWidgets('the upgrade sheet says why it has no price: $name', (
      tester,
    ) async {
      await openPaywall(tester, () => throw error);

      expect(find.text(message), findsOneWidget);
      expect(
        find.text('Try again'),
        message == unreachable ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('trying again shows the price once the store answers', (
    tester,
  ) async {
    var online = false;
    await openPaywall(tester, () async => online ? _offerings : throw offline);

    // Still offline, so this fails before the sheet has had a frame to listen.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text(unreachable), findsOneWidget);

    online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text(r'Subscribe · $1.99 / month'), findsOneWidget);
    expect(find.text(unreachable), findsNothing);
  });

  testWidgets('trying again keeps the sheet still while it waits', (
    tester,
  ) async {
    var answer = Future<Object?>.error(offline)..ignore();
    await openPaywall(tester, () => answer);
    final before = tester.getRect(find.byType(BottomSheet));

    final waiting = Completer<Object?>();
    answer = waiting.future;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text(unreachable), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(tester.getRect(find.byType(BottomSheet)), before);

    waiting.completeError(offline);
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.getRect(find.byType(BottomSheet)), before);
  });
}
