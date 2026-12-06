import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/meta/meta_rules.dart' show dayKey;
import '../local/key_value_store.dart';

/// Push notifications on this phone (Firebase Messaging; tests fake it).
abstract class PushService {
  /// Whether notifications may be shown. Shows the system prompt only if
  /// [ask] is true (and the system still allows asking).
  Future<bool> allowed({required bool ask});

  /// Registers this install for pushes and returns its Firebase
  /// installation ID (FID), where FCM sends; null if there is none (yet).
  Future<String?> installationId();

  /// A new installation ID, when the old one is replaced.
  Stream<String> get idChanges;

  /// Screens to open: from tapped notifications (the `route` they carry).
  Stream<String> get openedRoutes;
}

/// The online copy of [ReminderInfo]: Firestore `reminders/{uid}`.
abstract class ReminderStore {
  Future<void> save(String uid, ReminderInfo info);
  Future<void> remove(String uid);
}

/// What the dailyReminder Cloud Function needs to reach this phone at
/// 18:00 local time on days the game wasn't opened.
@immutable
class ReminderInfo {
  const ReminderInfo({
    required this.fid,
    required this.tzOffset,
    required this.playedDay,
  });

  factory ReminderInfo.fromJson(Map<String, Object?> json) => ReminderInfo(
    fid: json['fid']! as String,
    tzOffset: json['tzOffset']! as int,
    playedDay: json['playedDay']! as String,
  );

  /// This install's Firebase installation ID.
  final String fid;

  /// Minutes east of UTC.
  final int tzOffset;

  /// The last local day ("yyyy-MM-dd") the game was opened.
  final String playedDay;

  Map<String, Object?> toJson() => {
    'fid': fid,
    'tzOffset': tzOffset,
    'playedDay': playedDay,
  };

  @override
  bool operator ==(Object other) =>
      other is ReminderInfo &&
      other.fid == fid &&
      other.tzOffset == tzOffset &&
      other.playedDay == playedDay;

  @override
  int get hashCode => Object.hash(fid, tzOffset, playedDay);
}

/// Keeps `reminders/{uid}` up to date for the daily reminder.
///
/// - Only while [wanted] (Settings → Notifications is on, and the player
///   has finished a level: asking on the very first launch puts players
///   off). Otherwise the online copy is removed.
/// - The system permission prompt is shown once; turning Notifications on
///   in Settings asks again.
/// - Writes only when something changed (a new day, ID or time zone),
///   so opening the game costs at most about one write a day.
class ReminderSync {
  ReminderSync({
    required this.push,
    required this.store,
    required this.local,
    required this.wanted,
    required this.now,
  }) {
    _idSub = push.idChanges.listen((_) => unawaited(refresh()));
  }

  final PushService push;
  final ReminderStore store;
  final KeyValueStore local;
  final bool Function() wanted;
  final DateTime Function() now;

  /// Local record: whether the prompt was shown, and what was sent online.
  static const storeKey = 'reminder';

  late final StreamSubscription<String> _idSub;
  String? _uid;
  Future<void> _running = Future.value();

  String? get uid => _uid;

  Future<void> signedIn(String? uid) {
    _uid = uid;
    return refresh();
  }

  /// Brings the online copy up to date (at start, on return to the app,
  /// and when the setting changes). [ask] shows the permission prompt
  /// even if it was shown before: the player just turned Notifications on.
  Future<void> refresh({bool ask = false}) =>
      _running = _running.then((_) => _refresh(ask)).catchError((Object e) {
        debugPrint('Reminder sync failed: $e');
      });

  Future<void> _refresh(bool ask) async {
    final uid = _uid;
    if (uid == null) return;
    if (!wanted()) return _remove();
    final record = _record;
    final firstTime = record['asked'] != true;
    if (firstTime) _save({...record, 'asked': true});
    if (!await push.allowed(ask: ask || firstTime)) return _remove();
    final fid = await push.installationId();
    if (fid == null) return;
    final t = now();
    final info = ReminderInfo(
      fid: fid,
      tzOffset: t.timeZoneOffset.inMinutes.clamp(-720, 840),
      playedDay: dayKey(t),
    );
    if (_sent?.$1 == uid && _sent?.$2 == info) return;
    // Recorded first: Firestore keeps the write until it's back online.
    _save({..._record, 'uid': uid, 'info': info.toJson()});
    unawaited(
      store.save(uid, info).catchError((Object e) {
        debugPrint('Reminder not saved: $e');
        // Try again next time (unless a newer one was sent meanwhile).
        if (_sent?.$2 == info) _save({..._record}..remove('info'));
      }),
    );
  }

  Future<void> _remove() async {
    final sent = _sent;
    if (sent == null) return;
    _save({..._record}..remove('info'));
    // Only the owner may remove it; a different account's copy is left
    // for the server, which keeps only the newest copy per phone.
    if (sent.$1 == _uid) {
      unawaited(
        store
            .remove(sent.$1)
            .catchError((Object e) => debugPrint('Reminder not removed: $e')),
      );
    }
  }

  /// The account and info last sent online, if any.
  (String, ReminderInfo)? get _sent {
    final r = _record;
    final uid = r['uid'];
    final info = r['info'];
    if (uid is! String || info is! Map) return null;
    try {
      return (uid, ReminderInfo.fromJson(Map<String, Object?>.from(info)));
    } on Object {
      return null;
    }
  }

  Map<String, Object?> get _record {
    final raw = local.read(storeKey);
    if (raw == null) return {};
    try {
      return Map<String, Object?>.from(jsonDecode(raw) as Map);
    } on Object {
      return {};
    }
  }

  void _save(Map<String, Object?> record) =>
      unawaited(local.write(storeKey, jsonEncode(record)));

  void dispose() => unawaited(_idSub.cancel());
}
