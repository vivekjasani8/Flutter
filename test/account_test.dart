import 'dart:async';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/data/account/account_service.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/features/settings/settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';
import 'widget_test.dart' show FakeAnalytics;

class FakeAccounts implements AccountService {
  FakeAccounts({this.methods = const [SignInMethod.google]});

  @override
  Account? current = const Account(uid: 'guest');

  @override
  final List<SignInMethod> methods;

  final _changes = StreamController<Account?>.broadcast();
  final asked = <SignInMethod>[];

  /// What the next sign-in returns.
  LinkResult next = const Linked();

  @override
  Stream<Account?> get changes async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Future<LinkResult> link(SignInMethod method) async {
    asked.add(method);
    if (next is Linked) {
      current = Account(uid: 'guest', linked: {method}, email: 'me@mail.com');
      _changes.add(current);
    }
    return next;
  }
}

Future<void> pumpSettings(
  WidgetTester tester, {
  AccountService? accounts,
  FakeAnalytics? analytics,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(MemoryStore()),
        levelsProvider.overrideWithValue(sampleLevels()),
        accountServiceProvider.overrideWithValue(accounts),
        if (analytics != null) analyticsProvider.overrideWithValue(analytics),
      ],
      child: const MaterialApp(home: Scaffold(body: SettingsDialog())),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

String note(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('account-note'))).data!;

void main() {
  testWidgets('a guest links Google and keeps playing', (tester) async {
    final accounts = FakeAccounts();
    final analytics = FakeAnalytics();
    await pumpSettings(tester, accounts: accounts, analytics: analytics);
    expect(find.textContaining('Playing as a guest'), findsOneWidget);
    expect(find.byKey(const Key('sign-in-apple')), findsNothing);

    await tapKey(tester, 'sign-in-google');
    expect(accounts.asked, [SignInMethod.google]);
    expect(
      tester.widget<Text>(find.byKey(const Key('account-linked'))).data,
      'Progress saved to your Google account.',
    );
    expect(find.text('me@mail.com'), findsOneWidget);
    expect(note(tester), 'Your progress is saved to your Google account.');
    expect(find.byKey(const Key('sign-in-google')), findsNothing);
    expect(analytics.names, ['account_link']);
  });

  testWidgets('an account with a game: load it, or not now', (tester) async {
    var switched = 0;
    final accounts = FakeAccounts(
      methods: const [SignInMethod.google, SignInMethod.apple],
    )..next = AccountInUse(() async => switched++);
    await pumpSettings(tester, accounts: accounts);
    expect(find.byKey(const Key('sign-in-apple')), findsOneWidget);

    await tapKey(tester, 'sign-in-apple');
    expect(find.text('Saved game found'), findsOneWidget);
    expect(find.textContaining('This Apple account already'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(switched, 0);
    expect(find.byKey(const Key('account-note')), findsNothing);

    await tapKey(tester, 'sign-in-google');
    await tester.tap(find.byKey(const Key('load-saved-game')));
    await tester.pumpAndSettle();
    expect(switched, 1);
    expect(note(tester), 'Welcome back! Loading your saved game.');
  });

  testWidgets('problems are explained; closing the picker is fine', (
    tester,
  ) async {
    final accounts = FakeAccounts()
      ..next = const LinkFailed('No internet connection. Try again later.');
    await pumpSettings(tester, accounts: accounts);
    await tapKey(tester, 'sign-in-google');
    expect(note(tester), 'No internet connection. Try again later.');

    accounts.next = const LinkCancelled();
    await tapKey(tester, 'sign-in-google');
    expect(find.byKey(const Key('account-note')), findsNothing);
    expect(find.textContaining('Playing as a guest'), findsOneWidget);
  });

  testWidgets('offline: sign-in waits for the internet', (tester) async {
    await pumpSettings(tester);
    expect(
      find.text('Connect to the internet to save your progress to an account.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sign-in-google')), findsNothing);
  });
}
