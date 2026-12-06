import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Analytics events (docs/PLAN.md → Analytics events). Parameter values
/// must be strings or numbers.
abstract class GameAnalytics {
  void log(String event, [Map<String, Object> params = const {}]);

  /// Forgets this phone's analytics ID (the account was deleted), so later
  /// events can't be tied to the old player.
  void reset();
}

/// Logs nothing: offline, the web preview, tests.
class NoAnalytics implements GameAnalytics {
  const NoAnalytics();

  @override
  void log(String event, [Map<String, Object> params = const {}]) {}

  @override
  void reset() {}
}

/// Firebase Analytics. Collection is on in release builds only, so
/// development doesn't skew the funnels.
class FirebaseGameAnalytics implements GameAnalytics {
  FirebaseGameAnalytics() {
    unawaited(
      FirebaseAnalytics.instance
          .setAnalyticsCollectionEnabled(!kDebugMode)
          .then((_) {}, onError: (Object _) {}),
    );
  }

  @override
  void log(String event, [Map<String, Object> params = const {}]) {
    unawaited(
      FirebaseAnalytics.instance
          .logEvent(name: event, parameters: params)
          .then((_) {}, onError: (Object e) => debugPrint('Analytics: $e')),
    );
  }

  @override
  void reset() => unawaited(
    FirebaseAnalytics.instance.resetAnalyticsData().then(
      (_) {},
      onError: (Object e) => debugPrint('Analytics: $e'),
    ),
  );
}
