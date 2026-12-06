import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/player_data.dart';

/// Where cloud saves live (Firestore in the app, memory in tests).
abstract class CloudSaveStore {
  /// The player's cloud save, or null if there is none yet.
  Future<PlayerData?> load(String uid);

  /// Writes the player's save. Completes when the server has it; while
  /// offline the write waits in the queue (Firestore keeps it on the phone).
  Future<void> save(String uid, PlayerData player);
}

enum SaveChoice { keepLocal, useCloud, same }

/// Picks between this phone's save and the cloud save after sign-in.
///
/// - No cloud save: keep local (and upload it).
/// - This phone has nothing yet (fresh install, or a new phone after
///   signing in with the same account): take the cloud save.
/// - Both have progress: more finished levels wins, then the newer save.
SaveChoice chooseSave(PlayerData local, PlayerData? cloud) {
  if (cloud == null) return SaveChoice.keepLocal;
  if (cloud.updatedAt == local.updatedAt) return SaveChoice.same;
  final localIsFresh =
      local.levelsDone == 0 && !local.tutorialDone && local.dailiesDone == 0;
  if (localIsFresh) return SaveChoice.useCloud;
  if (cloud.levelsDone != local.levelsDone) {
    return cloud.levelsDone > local.levelsDone
        ? SaveChoice.useCloud
        : SaveChoice.keepLocal;
  }
  return cloud.updatedAt > local.updatedAt
      ? SaveChoice.useCloud
      : SaveChoice.keepLocal;
}

/// Keeps the cloud save in step with the local one. The local save is the
/// source of truth (docs/PLAN.md → Offline-first); this only uploads it,
/// and brings a cloud save down when [chooseSave] says so.
///
/// Uploads are debounced: a burst of changes (coins, stars, a check-in)
/// becomes one write a few seconds later. [flush] uploads at once (the app
/// calls it when going to the background).
class SaveSync {
  SaveSync({
    required this.store,
    required this.readPlayer,
    required this.restore,
    this.debounce = const Duration(seconds: 3),
    this.loadTimeout = const Duration(seconds: 10),
  });

  final CloudSaveStore store;
  final PlayerData Function() readPlayer;
  final void Function(PlayerData cloud) restore;
  final Duration debounce;
  final Duration loadTimeout;

  String? _uid;
  bool _reconciled = false;
  bool _reconciling = false;
  int? _uploadedAt;
  Timer? _timer;

  String? get uid => _uid;

  /// True once local and cloud have been compared for this account.
  bool get reconciled => _reconciled;

  /// The player signed in (or out, with null). Compares the saves.
  Future<void> signedIn(String? uid) async {
    _timer?.cancel();
    _uid = uid;
    _reconciled = false;
    _uploadedAt = null;
    if (uid != null) await _reconcile();
  }

  Future<void> _reconcile() async {
    final uid = _uid;
    if (uid == null || _reconciling) return;
    _reconciling = true;
    try {
      // If the cloud can't be reached, don't upload: on a new phone that
      // could overwrite a better cloud save. Try again on the next change.
      final cloud = await store.load(uid).timeout(loadTimeout);
      if (uid != _uid) return; // signed out meanwhile
      switch (chooseSave(readPlayer(), cloud)) {
        case SaveChoice.useCloud:
          _uploadedAt = cloud!.updatedAt;
          restore(cloud);
        case SaveChoice.same:
          _uploadedAt = cloud!.updatedAt;
        case SaveChoice.keepLocal:
          _upload();
      }
      _reconciled = true;
    } on Object catch (e) {
      debugPrint('Cloud save not reachable yet: $e');
    } finally {
      _reconciling = false;
    }
  }

  /// The local save changed: upload it soon.
  void playerChanged() {
    if (_uid == null) return;
    if (!_reconciled) {
      unawaited(_reconcile());
      return;
    }
    _timer?.cancel();
    _timer = Timer(debounce, _upload);
  }

  /// Uploads any pending change now.
  void flush() {
    _timer?.cancel();
    if (_reconciled) _upload();
  }

  void _upload() {
    final uid = _uid;
    if (uid == null) return;
    final player = readPlayer();
    if (player.updatedAt == _uploadedAt) return; // nothing new
    _uploadedAt = player.updatedAt;
    // Not awaited: offline, Firestore keeps the write queued on the phone.
    unawaited(
      store
          .save(uid, player)
          .then(
            (_) {},
            onError: (Object e) => debugPrint('Cloud save failed: $e'),
          ),
    );
  }

  void dispose() => _timer?.cancel();
}
