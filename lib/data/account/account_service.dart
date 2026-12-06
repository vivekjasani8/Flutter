import 'package:flutter/foundation.dart';

/// Ways to sign in besides playing as a guest (anonymous).
enum SignInMethod {
  google('Google'),
  apple('Apple');

  const SignInMethod(this.label);

  final String label;
}

/// The signed-in player. A guest has no sign-in method linked yet.
@immutable
class Account {
  const Account({required this.uid, this.linked = const {}, this.email});

  final String uid;
  final Set<SignInMethod> linked;
  final String? email;

  bool get isGuest => linked.isEmpty;
}

/// What happened when the player tried to link a sign-in method.
sealed class LinkResult {
  const LinkResult();
}

/// The guest account is now linked: same player, progress kept.
final class Linked extends LinkResult {
  const Linked();
}

/// The player closed the sign-in screen.
final class LinkCancelled extends LinkResult {
  const LinkCancelled();
}

/// That account already has a game (from another phone). [switchTo] signs
/// in to it; the cloud save then decides which game is kept (the one with
/// more finished levels, see `chooseSave`).
final class AccountInUse extends LinkResult {
  const AccountInUse(this.switchTo);

  final Future<void> Function() switchTo;
}

/// Something went wrong; [message] is shown to the player.
final class LinkFailed extends LinkResult {
  const LinkFailed(this.message);

  final String message;
}

/// What happened when the player asked to delete their account.
sealed class DeleteResult {
  const DeleteResult();
}

/// The account and everything stored online for it are gone, and this
/// phone is signed out.
final class AccountDeleted extends DeleteResult {
  const AccountDeleted();
}

/// The player closed the sign-in screen that confirms it (Apple).
final class DeleteCancelled extends DeleteResult {
  const DeleteCancelled();
}

/// Nothing was deleted; [message] is shown to the player.
final class DeleteFailed extends DeleteResult {
  const DeleteFailed(this.message);

  final String message;
}

/// Account linking (Firebase Auth; tests fake it). Players start as
/// guests and can link Google (and Apple on iOS) to keep their progress
/// and play on another phone.
abstract class AccountService {
  Account? get current;

  /// The current account, now and after every change.
  Stream<Account?> get changes;

  /// The sign-in methods this phone offers.
  List<SignInMethod> get methods;

  Future<LinkResult> link(SignInMethod method);

  /// Deletes the account and everything stored online for it (progress,
  /// cloud save, prizes, ranking places, reminder), then signs out. Both
  /// app stores require this. The caller erases what's on the phone.
  Future<DeleteResult> deleteAccount();

  /// Starts a new guest account (after a deletion). Offline, the app tries
  /// again on its next start.
  Future<void> startAsGuest();
}
