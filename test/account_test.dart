import 'dart:async';
import 'dart:convert';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/links.dart';
import 'package:bead_bloom/data/account/account_service.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/features/settings/settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';
import 'widget_test.dart';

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

  /// What the next deletion returns.
  DeleteResult nextDelete = const AccountDeleted();
  int deletes = 0;
  int guestStarts = 0;

  @override
  Future<DeleteResult> deleteAccount() async {
    deletes++;
    if (nextDelete is AccountDeleted) {
      current = null; // signed out
      _changes.add(current);
    }
    return nextDelete;
  }

  @override
  Future<void> startAsGuest() async {
    guestStarts++;
    current = const Account(uid: 'new-guest');
    _changes.add(current);
  }
}

Future<void> pumpSettings(
  WidgetTester tester, {
  AccountService? accounts,
  FakeAnalytics? analytics,
  MemoryStore? store,
  LinkOpener? links,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store ?? MemoryStore()),
        levelsProvider.overrideWithValue(sampleLevels()),
        accountServiceProvider.overrideWithValue(accounts),
        if (analytics != null) analyticsProvider.overrideWithValue(analytics),
        if (links != null) linkOpenerProvider.overrideWithValue(links),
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

  testWidgets('offline: sign-in and deleting wait for the internet', (
    tester,
  ) async {
    await pumpSettings(tester);
    expect(
      find.text('Connect to the internet to save your progress to an account.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sign-in-google')), findsNothing);

    await tapKey(tester, 'delete-account');
    expect(find.text('Delete account?'), findsNothing);
    expect(note(tester), 'Connect to the internet to delete your account.');
  });

  group('deleting the account', () {
    testWidgets('asks first; keeping the game changes nothing', (tester) async {
      final accounts = FakeAccounts();
      await pumpSettings(tester, accounts: accounts);
      await tapKey(tester, 'delete-account');
      expect(find.text('Delete account?'), findsOneWidget);
      expect(
        find.text('•  Your cloud save and ranking places'),
        findsOneWidget,
      );
      expect(find.textContaining('It can’t be undone.'), findsOneWidget);
      expect(find.textContaining('itself is not affected'), findsNothing);

      await tester.tap(find.text('Keep my game'));
      await tester.pumpAndSettle();
      expect(find.text('Delete account?'), findsNothing);
      expect(accounts.deletes, 0);
    });

    testWidgets('a failure deletes nothing here and says why', (tester) async {
      final store = returningPlayer();
      final before = Map.of(store.data);
      final accounts = FakeAccounts()
        ..nextDelete = const DeleteFailed(
          'No internet connection. Try again later.',
        );
      final analytics = FakeAnalytics();
      await pumpSettings(
        tester,
        accounts: accounts,
        analytics: analytics,
        store: store,
      );
      await tapKey(tester, 'delete-account');
      await tapKey(tester, 'confirm-delete-account');
      expect(accounts.deletes, 1);
      expect(note(tester), 'No internet connection. Try again later.');
      expect(find.text('Account deleted'), findsNothing);
      expect(store.data, before);
      expect(accounts.guestStarts, 0);
      expect(analytics.resets, 0);
      // The button works again.
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('delete-account')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('Apple confirms with a fresh sign-in; closing it is fine', (
      tester,
    ) async {
      final accounts =
          FakeAccounts(methods: const [SignInMethod.google, SignInMethod.apple])
            ..current = const Account(
              uid: 'me',
              linked: {SignInMethod.apple},
              email: 'me@icloud.com',
            )
            ..nextDelete = const DeleteCancelled();
      await pumpSettings(tester, accounts: accounts);
      await tapKey(tester, 'delete-account');
      expect(
        find.text('Your Apple account itself is not affected.'),
        findsOneWidget,
      );
      expect(
        find.text('Apple asks you to sign in once more to confirm.'),
        findsOneWidget,
      );
      await tapKey(tester, 'confirm-delete-account');
      expect(accounts.deletes, 1);
      expect(find.byKey(const Key('account-note')), findsNothing);
      expect(find.byKey(const Key('account-linked')), findsOneWidget);
    });

    testWidgets('the game starts over as a new player', (tester) async {
      final store = returningPlayer(coins: 900, checkedInToday: true)
        ..data['settings'] = jsonEncode({'music': false, 'colorBlind': true})
        ..data['time.c01_l02'] = '5000'
        ..data['pending.completions'] = '[]'
        ..data['reminder'] = jsonEncode({'asked': true, 'uid': 'guest'});
      final accounts = FakeAccounts();
      final analytics = FakeAnalytics();
      await pumpApp(tester, store, accounts: accounts, analytics: analytics);
      expectNode(tester, 1, 'Level 2, play');

      await tester.tap(find.byTooltip('Settings'));
      await settle(tester);
      await tester.ensureVisible(find.byKey(const Key('delete-account')));
      await tester.tap(find.byKey(const Key('delete-account')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('confirm-delete-account')));
      await settle(tester);
      expect(accounts.deletes, 1);
      expect(find.text('Account deleted'), findsOneWidget);
      // Already erased: closing the app now still starts over.
      expect(store.data.keys, ['settings']);
      expect(analytics.names, contains('account_delete'));
      expect(analytics.resets, 1);

      await tester.tap(find.byKey(const Key('start-again')));
      await settle(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settle(tester);

      // Level 1 with the tutorial, as on a first launch.
      expect(find.textContaining('Lv.1'), findsOneWidget);
      expect(
        find.text('Tap a bead to pick up its whole group.'),
        findsOneWidget,
      );
      final player = savedPlayer(store);
      expect(player['coins'], PlayerData.newPlayer().coins);
      expect(player['stars'], isEmpty);
      expect(player['tutorialDone'], isNot(true));
      // The phone's settings stay.
      expect(jsonDecode(store.data['settings']!), {
        'music': false,
        'colorBlind': true,
      });
      expect(store.data.keys.toSet(), {'settings', 'player'});
      expect(accounts.guestStarts, 1);
    });
  });

  group('privacy policy', () {
    testWidgets('opens in a browser tab, from Settings', (tester) async {
      final opened = <Uri>[];
      await pumpSettings(
        tester,
        links: (page) async {
          opened.add(page);
          return true;
        },
      );
      await tapKey(tester, 'privacy-policy');
      expect(opened, [Uri.parse('https://beadbloom-prod.web.app/privacy')]);
      expect(find.byKey(const Key('privacy-note')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const Key('privacy-policy'))),
        isSemantics(
          label: 'Privacy policy',
          isLink: true,
          isButton: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('if no browser opens, says where the page is', (tester) async {
      await pumpSettings(tester, links: (_) async => false);
      await tapKey(tester, 'privacy-policy');
      expect(
        tester.widget<Text>(find.byKey(const Key('privacy-note'))).data,
        'Couldn’t open it. It’s at beadbloom-prod.web.app/privacy',
      );
    });
  });
}
