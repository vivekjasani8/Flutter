import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../sync/reminder_sync.dart';

/// Push notifications through Firebase Cloud Messaging, sent to this
/// install's Firebase installation ID (FID).
///
/// Reminders are notification messages: the system shows them while the
/// app is closed or in the background. In the foreground they are skipped
/// (the player is already playing).
class FirebasePushService implements PushService {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// Registering once per run is enough; the FID stays the same.
  Future<void>? _registered;

  @override
  Future<bool> allowed({required bool ask}) async {
    final settings = ask
        ? await _messaging.requestPermission()
        : await _messaging.getNotificationSettings();
    return switch (settings.authorizationStatus) {
      AuthorizationStatus.authorized || AuthorizationStatus.provisional => true,
      _ => false,
    };
  }

  @override
  Future<String?> installationId() async {
    try {
      await (_registered ??= _messaging.register());
      return await FirebaseInstallations.instance.getId();
    } on Object catch (e) {
      // iOS can't register until push is set up for the app (APNs).
      _registered = null;
      debugPrint('Push registration failed: $e');
      return null;
    }
  }

  @override
  Stream<String> get idChanges => FirebaseInstallations.instance.onIdChange;

  @override
  Stream<String> get openedRoutes async* {
    // The notification that started the app, then ones tapped later.
    final first = await _messaging.getInitialMessage();
    final route = first?.data['route'];
    if (route is String) yield route;
    yield* FirebaseMessaging.onMessageOpenedApp
        .map((m) => m.data['route'])
        .where((r) => r is String)
        .cast<String>();
  }
}

/// `reminders/{uid}` in Firestore, read by the dailyReminder function.
class FirestoreReminderStore implements ReminderStore {
  FirestoreReminderStore(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('reminders').doc(uid);

  @override
  Future<void> save(String uid, ReminderInfo info) => _doc(
    uid,
  ).set({...info.toJson(), 'updatedAt': FieldValue.serverTimestamp()});

  @override
  Future<void> remove(String uid) => _doc(uid).delete();
}
