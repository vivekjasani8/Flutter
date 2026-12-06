import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets/game_dialog.dart';
import '../../core/theme/tokens.dart';
import '../../data/account/account_service.dart';

/// Settings → Account: guests can link Google (and Apple on iOS) to keep
/// their progress and play on another phone.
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

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(accountServiceProvider);
    final account = ref.watch(accountProvider).value;
    const text = TextStyle(color: AppColors.ink);
    const small = TextStyle(color: AppColors.inkSoft, fontSize: AppText.label);

    final List<Widget> body;
    if (service == null || account == null) {
      body = const [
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
            const Icon(Icons.verified_rounded, color: AppColors.primary),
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
        const Text(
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
        const Row(
          children: [
            Icon(Icons.account_circle_rounded, color: AppColors.secondaryText),
            SizedBox(width: 16),
            Text(
              'Account',
              style: TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ...body,
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(color: AppColors.primary),
          ),
        if (_note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(note, key: const Key('account-note'), style: small),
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
      edge: AppColors.panelBorder,
      foreground: AppColors.ink,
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
      style: const TextStyle(color: AppColors.ink),
      textAlign: TextAlign.center,
    ),
  );
}
