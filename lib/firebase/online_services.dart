import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

import 'firebase_options_dev.dart' as dev;
import 'firebase_options_prod.dart' as prod;

/// The Firebase project this build talks to. `--flavor prod` builds use
/// beadbloom-prod; everything else (`--flavor dev`, local runs) uses
/// beadbloom-dev, so testing never touches real players' data.
FirebaseOptions get firebaseOptions => appFlavor == 'prod'
    ? prod.DefaultFirebaseOptions.currentPlatform
    : dev.DefaultFirebaseOptions.currentPlatform;

String get firebaseProjectId => firebaseOptions.projectId;

/// Starts Firebase and signs the player in anonymously.
///
/// The game never waits on the network (docs/PLAN.md → Firebase backend):
/// starting is capped at a few seconds, sign-in runs in the background, and
/// any failure (no network, an unsupported platform such as the web
/// preview, Anonymous sign-in not enabled yet) just leaves the game
/// offline.
abstract final class OnlineServices {
  static bool _started = false;

  /// True once Firebase has started on this run.
  static bool get started => _started;

  static Future<bool> start() async {
    try {
      await Firebase.initializeApp(
        options: firebaseOptions,
      ).timeout(const Duration(seconds: 5));
      _started = true;
      await _startCrashReports();
      unawaited(_signInAnonymously());
    } on Object catch (e) {
      debugPrint('Firebase not started, playing offline: $e');
    }
    return _started;
  }

  /// Sends crashes to Crashlytics: Flutter errors and uncaught async ones.
  /// Off in debug builds, so development doesn't fill the crash list.
  static Future<void> _startCrashReports() async {
    final crashlytics = FirebaseCrashlytics.instance;
    await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
    FlutterError.onError = crashlytics.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(crashlytics.recordError(error, stack, fatal: true));
      return true;
    };
  }

  static Future<void> _signInAnonymously() async {
    try {
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) await auth.signInAnonymously();
      debugPrint('Signed in to $firebaseProjectId as ${auth.currentUser?.uid}');
    } on Object catch (e) {
      debugPrint('Anonymous sign-in failed, playing offline: $e');
    }
  }
}
