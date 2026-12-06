import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../firebase/online_services.dart' show firebaseOptions;
import '../account/account_service.dart';
import 'firebase_online_api.dart';

/// Account linking with Firebase Auth.
///
/// - Google: the system account picker (google_sign_in), then the ID token
///   is linked to the guest account. Android needs the app's SHA-1 in the
///   Firebase project and Google sign-in turned on (docs/FIREBASE_SETUP.md).
/// - Apple: iOS only, through Firebase's Sign in with Apple.
/// - iOS Google sign-in also needs the `REVERSED_CLIENT_ID` URL scheme in
///   Info.plist (a Mac step, docs/FIREBASE_SETUP.md).
///
/// Deleting goes through the `deleteAccount` Cloud Function, which removes
/// the data and the sign-in account on the server (no recent sign-in
/// needed, unlike deleting from the phone).
class FirebaseAccountService implements AccountService {
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<void>? _googleReady;

  @override
  Account? get current => _toAccount(_auth.currentUser);

  @override
  Stream<Account?> get changes => _auth.userChanges().map(_toAccount);

  @override
  List<SignInMethod> get methods => [
    SignInMethod.google,
    if (defaultTargetPlatform == TargetPlatform.iOS) SignInMethod.apple,
  ];

  static Account? _toAccount(User? user) {
    if (user == null) return null;
    final linked = <SignInMethod>{};
    String? email;
    for (final p in user.providerData) {
      final method = switch (p.providerId) {
        'google.com' => SignInMethod.google,
        'apple.com' => SignInMethod.apple,
        _ => null,
      };
      if (method == null) continue;
      linked.add(method);
      email ??= p.email;
    }
    return Account(uid: user.uid, linked: linked, email: email ?? user.email);
  }

  @override
  Future<LinkResult> link(SignInMethod method) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const LinkFailed('Not connected yet. Try again in a moment.');
    }
    try {
      switch (method) {
        case SignInMethod.google:
          final credential = await _googleCredential();
          if (credential == null) return const LinkCancelled();
          try {
            await user.linkWithCredential(credential);
          } on FirebaseAuthException catch (e) {
            if (e.code != 'credential-already-in-use') rethrow;
            return AccountInUse(
              () => _auth.signInWithCredential(e.credential ?? credential),
            );
          }
        case SignInMethod.apple:
          try {
            await user.linkWithProvider(AppleAuthProvider());
          } on FirebaseAuthException catch (e) {
            final credential = e.credential;
            if (e.code != 'credential-already-in-use' || credential == null) {
              rethrow;
            }
            return AccountInUse(() => _auth.signInWithCredential(credential));
          }
      }
      await user.reload(); // userChanges() then reports the linked account
      return const Linked();
    } on FirebaseAuthException catch (e) {
      debugPrint('Linking ${method.label} failed: ${e.code} ${e.message}');
      return switch (e.code) {
        'provider-already-linked' => const Linked(),
        'canceled' || 'web-context-canceled' => const LinkCancelled(),
        'network-request-failed' => const LinkFailed(
          'No internet connection. Try again later.',
        ),
        'account-exists-with-different-credential' ||
        'email-already-in-use' => const LinkFailed(
          'That email already uses another sign-in method. Try that one.',
        ),
        _ => LinkFailed('${method.label} sign-in didn\'t work. Try again.'),
      };
    } on GoogleSignInException catch (e) {
      debugPrint('Google sign-in failed: ${e.code} ${e.description}');
      return const LinkFailed('Google sign-in didn\'t work. Try again.');
    }
  }

  static const _offline = 'No internet connection. Try again later.';
  static const _failed = 'That didn’t work. Try again later.';

  @override
  Future<DeleteResult> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const DeleteFailed('Not connected yet. Try again in a moment.');
    }
    final linked = _toAccount(user)!.linked;
    try {
      // Apple: the App Store wants this app's access revoked too, which
      // needs a fresh Sign in with Apple (it confirms the deletion).
      if (linked.contains(SignInMethod.apple)) {
        final again = await user.reauthenticateWithProvider(
          AppleAuthProvider(),
        );
        final code = again.additionalUserInfo?.authorizationCode;
        if (code != null) await _auth.revokeTokenWithAuthorizationCode(code);
      }
      // A save still on its way would bring the data back after the
      // server deleted it: let it land first. Offline it never does.
      await FirebaseFirestore.instance.waitForPendingWrites().timeout(
        const Duration(seconds: 10),
      );
      await FirebaseFunctions.instanceFor(region: FirebaseOnlineApi.region)
          .httpsCallable(
            'deleteAccount',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
          )
          .call<Object?>();
    } on TimeoutException {
      return const DeleteFailed(_offline);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Deleting the account failed: ${e.code} ${e.message}');
      return DeleteFailed(switch (e.code) {
        'unavailable' || 'deadline-exceeded' => _offline,
        _ => _failed,
      });
    } on FirebaseAuthException catch (e) {
      debugPrint('Deleting the account failed: ${e.code} ${e.message}');
      return switch (e.code) {
        'canceled' || 'web-context-canceled' => const DeleteCancelled(),
        'network-request-failed' => const DeleteFailed(_offline),
        _ => const DeleteFailed(_failed),
      };
    }
    // Gone on the server. Let go of Google too, then sign out.
    if (linked.contains(SignInMethod.google)) {
      try {
        await _startGoogle();
        await GoogleSignIn.instance.disconnect();
      } on Object catch (e) {
        debugPrint('Google sign-out: $e');
      }
    }
    await _auth.signOut();
    return const AccountDeleted();
  }

  @override
  Future<void> startAsGuest() async {
    try {
      if (_auth.currentUser == null) await _auth.signInAnonymously();
    } on Object catch (e) {
      debugPrint('New guest not signed in yet: $e');
    }
  }

  /// Shows the Google account picker; null if the player closed it.
  Future<AuthCredential?> _googleCredential() async {
    final google = GoogleSignIn.instance;
    await _startGoogle();
    try {
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No ID token',
        );
      }
      return GoogleAuthProvider.credential(idToken: idToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// google_sign_in must be set up once before use.
  Future<void> _startGoogle() async {
    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize(
        // Android reads its client ID from google-services.json.
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? firebaseOptions.iosClientId
            : null,
      ));
    } on Object {
      _googleReady = null; // try again next time
      rethrow;
    }
  }
}
