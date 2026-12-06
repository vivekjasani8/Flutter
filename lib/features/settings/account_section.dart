import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_root.dart';
import '../../app/providers.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/theme/tokens.dart';
import '../../data/account/account_service.dart';
import '../../data/local/key_value_store.dart';

/// Settings → Account: guests can link Google (and Apple on iOS) to keep
/// their progress and play on another phone. Anyone can delete their
/// account and its data (both app stores require it): the game then
/// starts over as on a new phone.
class AccountSection extends ConsumerStatefulWidget {
  const AccountSection({super.key});

  @override
  ConsumerState<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends ConsumerState<AccountSection> {
  bool _busy = false;
  String? _note;

  Future<void> _link(AccountService service, SignInMethod method) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    final analytics = ref.read(analyticsProvider);
    final result = await service.link(method);
    if (!mounted) return;
    String? note;
    switch (result) {
      case Linked():
        note = 'Your progress is saved to your ${method.label} account.';
        analytics.log('account_link', {'method': method.name});
      case LinkCancelled():
        break;
      case LinkFailed(:final message):
        note = message;
      case AccountInUse(:final switchTo):
        setState(() => _busy = false);
        final load = await showDialog<bool>(
          context: context,
          builder: (_) => _LoadGameDialog(method: method),
        );
        if (load == true && mounted) {
          setState(() => _busy = true);
          try {
            await switchTo();
            note = 'Welcome back! Loading your saved game.';
            analytics.log('account_switch', {'method': method.name});
          } on Object {
            note = 'That didn\'t work. Check your internet and try again.';
          }
        }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = note;
    });
  }

  Future<void> _delete(AccountService? service) async {
    final account = ref.read(accountProvider).value;
    if (service == null || account == null) {
      setState(() => _note = 'Connect to the internet to delete your account.');
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteAccountDialog(account: account),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    // Read now: this screen closes when the app starts over.
    final root = AppRoot.maybeOf(context);
    final store = ref.read(storeProvider);
    final analytics = ref.read(analyticsProvider);
    // No save upload may start while the server deletes.
    ref.read(saveSyncProvider)?.flush();

    final result = await service.deleteAccount();
    switch (result) {
      case AccountDeleted():
        analytics
          ..log('account_delete')
          ..reset();
        Future<void> erase() => eraseAll(
          store,
          // Purchases belong to the store account, not the game.
          keep: const {SettingsNotifier.storeKey, OwnedProducts.storeKey},
        );
        await erase();
        if (mounted) {
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const _AccountDeletedDialog(),
          );
        }
        // Again with the app closed, in case a screen saved on its way out.
        await root?.restart(whileStopped: erase);
        unawaited(service.startAsGuest());
        return;
      case DeleteCancelled():
        break;
      case DeleteFailed(:final message):
        if (mounted) setState(() => _note = message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(accountServiceProvider);
    final account = ref.watch(accountProvider).value;
    final text = TextStyle(color: context.colors.ink);
    final small = TextStyle(
      color: context.colors.inkSoft,
      fontSize: AppText.label,
    );

    final List<Widget> body;
    if (service == null || account == null) {
      body = [
        Text(
          'Connect to the internet to save your progress to an account.',
          style: small,
        ),
      ];
    } else if (!account.isGuest) {
      final names = account.linked.map((m) => m.label).join(' and ');
      body = [
        Row(
          children: [
            Icon(Icons.verified_rounded, color: context.colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Progress saved to your $names account.',
                key: const Key('account-linked'),
                style: text,
              ),
            ),
          ],
        ),
        if (account.email case final email?) Text(email, style: small),
      ];
    } else {
      body = [
        Text(
          'Playing as a guest. Sign in to keep your progress safe and play '
          'on another phone.',
          style: text,
        ),
        for (final method in service.methods)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _SignInButton(
              method: method,
              onPressed: _busy ? null : () => _link(service, method),
            ),
          ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 20),
        Row(
          children: [
            Icon(Icons.account_circle_rounded, color: context.colors.accent),
            const SizedBox(width: 16),
            Text(
              'Account',
              style: TextStyle(
                color: context.colors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ...body,
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(color: context.colors.primary),
          ),
        if (_note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(note, key: const Key('account-note'), style: small),
          ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const Key('delete-account'),
          onPressed: _busy ? null : () => _delete(service),
          icon: const Icon(Icons.delete_forever_rounded),
          label: const Text('Delete account'),
          style: TextButton.styleFrom(
            foregroundColor: context.colors.dangerText,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
        ),
      ],
    );
  }
}

class _SignInButton extends StatelessWidget {
  const _SignInButton({required this.method, required this.onPressed});

  final SignInMethod method;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => switch (method) {
    SignInMethod.google => PrimaryButton(
      key: const Key('sign-in-google'),
      label: 'Continue with Google',
      color: Colors.white,
      edge: context.colors.border,
      foreground: context.colors.ink,
      leading: const Text(
        'G',
        style: TextStyle(
          color: Color(0xFF4285F4),
          fontWeight: FontWeight.w900,
          fontSize: 18,
        ),
      ),
      onPressed: onPressed,
    ),
    SignInMethod.apple => PrimaryButton(
      key: const Key('sign-in-apple'),
      label: 'Sign in with Apple',
      color: Colors.black,
      edge: const Color(0xFF333333),
      leading: const Icon(Icons.apple, color: Colors.white),
      onPressed: onPressed,
    ),
  };
}

/// The account already has a game from another phone: load it here?
class _LoadGameDialog extends StatelessWidget {
  const _LoadGameDialog({required this.method});

  final SignInMethod method;

  @override
  Widget build(BuildContext context) => GameDialog(
    title: 'Saved game found',
    actions: [
      PrimaryButton(
        key: const Key('load-saved-game'),
        label: 'Load my game',
        onPressed: () => Navigator.pop(context, true),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Not now'),
      ),
    ],
    child: Text(
      'This ${method.label} account already has a game. Load it on this '
      'phone? The game with more finished levels is kept.',
      style: TextStyle(color: context.colors.ink),
      textAlign: TextAlign.center,
    ),
  );
}

/// Are you sure? Lists what goes, and that it can't be undone.
class _DeleteAccountDialog extends StatelessWidget {
  const _DeleteAccountDialog({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final text = TextStyle(color: context.colors.ink);
    final names = account.linked.map((m) => m.label).join(' and ');
    return GameDialog(
      title: 'Delete account?',
      actions: [
        PrimaryButton(
          key: const Key('confirm-delete-account'),
          label: 'Delete everything',
          color: context.colors.danger,
          edge: AppColors.dangerEdge,
          onPressed: () => Navigator.pop(context, true),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep my game'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This deletes your game for good, on this phone and online:',
            style: text,
          ),
          const SizedBox(height: 8),
          for (final line in const [
            'Progress, stars and coins',
            'Tools, trophies and rewards',
            'Your cloud save and ranking places',
          ])
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Text('•  $line', style: text),
            ),
          const SizedBox(height: 8),
          Text(
            'It can’t be undone. The game then starts again from the first '
            'picture.',
            style: TextStyle(
              color: context.colors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (!account.isGuest) ...[
            const SizedBox(height: 8),
            Text(
              'Your $names account itself is not affected.',
              style: TextStyle(
                color: context.colors.inkSoft,
                fontSize: AppText.label,
              ),
            ),
          ],
          if (account.linked.contains(SignInMethod.apple)) ...[
            const SizedBox(height: 4),
            Text(
              'Apple asks you to sign in once more to confirm.',
              style: TextStyle(
                color: context.colors.inkSoft,
                fontSize: AppText.label,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Done: the game starts over when the player taps the button.
class _AccountDeletedDialog extends StatelessWidget {
  const _AccountDeletedDialog();

  @override
  Widget build(BuildContext context) => GameDialog(
    title: 'Account deleted',
    closable: false,
    actions: [
      PrimaryButton(
        key: const Key('start-again'),
        label: 'Start again',
        onPressed: () => Navigator.pop(context),
      ),
    ],
    child: Text(
      'Your account and all its data are gone. The game starts fresh now.',
      style: TextStyle(color: context.colors.ink),
      textAlign: TextAlign.center,
    ),
  );
}
