import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/player_data.dart';
import '../sync/save_sync.dart';

/// Cloud saves in Firestore:
///
/// - `users/{uid}`: a summary (coins, tools, totals, platform, last seen).
///   `levelReached` and `totalLevels` are written by Cloud Functions only.
/// - `users/{uid}/save/main`: the whole save, `{player, updatedAt, savedAt}`.
///
/// The security rules let each player read and write only their own.
class FirestoreCloudSaveStore implements CloudSaveStore {
  FirestoreCloudSaveStore(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> _save(String uid) =>
      _user(uid).collection('save').doc('main');

  @override
  Future<PlayerData?> load(String uid) async {
    // From the server, not the phone's cache: this decides which save wins.
    final snap = await _save(uid).get(const GetOptions(source: Source.server));
    final player = snap.data()?['player'];
    if (player is! Map) return null;
    return PlayerData.fromJson(Map<String, Object?>.from(player));
  }

  @override
  Future<void> save(String uid, PlayerData player) {
    final batch = _db.batch()
      ..set(_user(uid), {
        'coins': player.coins,
        'tools': {for (final e in player.tools.entries) e.key.key: e.value},
        'totalStars': player.totalStars,
        'levelsDone': player.levelsDone,
        'platform': defaultTargetPlatform.name,
        'saveVersion': 1,
        'lastSeenAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true))
      ..set(_save(uid), {
        'player': player.toJson(),
        'updatedAt': player.updatedAt,
        'savedAt': FieldValue.serverTimestamp(),
      });
    return batch.commit();
  }
}
