import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../local/key_value_store.dart';

/// A finished Journey level, waiting to be sent to the server.
class PendingCompletion {
  const PendingCompletion({
    required this.levelId,
    required this.taps,
    required this.toolsUsed,
    required this.durationMs,
  });

  factory PendingCompletion.fromJson(Map<String, Object?> j) =>
      PendingCompletion(
        levelId: j['levelId']! as String,
        taps: j['taps']! as int,
        toolsUsed: j['toolsUsed']! as int,
        durationMs: j['durationMs']! as int,
      );

  final String levelId;
  final int taps;
  final int toolsUsed;
  final int durationMs;

  Map<String, Object?> toJson() => {
    'levelId': levelId,
    'taps': taps,
    'toolsUsed': toolsUsed,
    'durationMs': durationMs,
  };
}

/// Completions not yet accepted by the server, oldest first. Saved on the
/// phone, so nothing is lost offline or when the app is closed.
class CompletionQueue {
  CompletionQueue(this._store);

  static const _key = 'pending.completions';
  final KeyValueStore _store;

  List<PendingCompletion> get items {
    final raw = _store.read(_key);
    if (raw == null) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List<Object?>)
          PendingCompletion.fromJson(e! as Map<String, Object?>),
      ];
    } on Object {
      return const [];
    }
  }

  Future<void> _write(List<PendingCompletion> items) => items.isEmpty
      ? _store.delete(_key)
      : _store.write(_key, jsonEncode([for (final c in items) c.toJson()]));

  Future<void> add(PendingCompletion c) => _write([...items, c]);

  /// Drops the first item (sent, or refused by the server).
  Future<void> removeFirst() {
    final list = items;
    return _write(list.isEmpty ? list : list.sublist(1));
  }
}

/// The server refused a request for good (bad or unbelievable data):
/// retrying won't help.
class RefusedError implements Exception {
  RefusedError(this.message);
  final String message;
  @override
  String toString() => 'Refused: $message';
}

/// A prize handed out by the server.
class Prize {
  const Prize({required this.coins, this.week, this.rank});
  final int coins;
  final String? week;
  final int? rank;
}

/// The Cloud Functions the app calls. Anything other than [RefusedError]
/// means "try again later" (offline, server busy).
abstract class OnlineApi {
  /// The server clock, in ms since epoch.
  Future<int> serverTime();

  /// Records a finished level for the leaderboards.
  Future<void> completeLevel(PendingCompletion c);

  /// Claims every unclaimed prize; empty when there are none.
  Future<List<Prize>> claimInbox();
}

/// Talks to the server once signed in: corrects the phone's clock, sends
/// queued level completions in order, and claims weekly prizes.
class OnlineSync {
  OnlineSync({
    required this.api,
    required this.queue,
    required this.onClockOffset,
    required this.onPrizes,
    DateTime Function()? deviceNow,
  }) : _deviceNow = deviceNow ?? DateTime.now;

  /// Differences smaller than this are ordinary clock drift: ignored.
  static const clockTolerance = Duration(minutes: 2);

  final OnlineApi api;
  final CompletionQueue queue;
  final void Function(Duration offset) onClockOffset;
  final void Function(List<Prize> prizes) onPrizes;
  final DateTime Function() _deviceNow;

  String? _uid;
  bool _flushing = false;

  String? get uid => _uid;

  Future<void> signedIn(String? uid) async {
    _uid = uid;
    if (uid == null) return;
    await syncClock();
    await flush();
    await claimPrizes();
  }

  /// Measures how far the phone's clock is from the server's.
  Future<void> syncClock() async {
    try {
      final sent = _deviceNow();
      final server = await api.serverTime();
      final received = _deviceNow();
      // The server read its clock about halfway through the round trip.
      final mid = sent.add(received.difference(sent) ~/ 2);
      final offset = DateTime.fromMillisecondsSinceEpoch(
        server,
      ).difference(mid);
      onClockOffset(offset.abs() < clockTolerance ? Duration.zero : offset);
    } on Object catch (e) {
      debugPrint('Server time unavailable: $e');
    }
  }

  /// Sends queued completions, oldest first. Stops at the first one that
  /// can't be sent now (keeps it for later); drops ones the server refuses.
  Future<void> flush() async {
    if (_uid == null || _flushing) return;
    _flushing = true;
    try {
      while (_uid != null) {
        final next = queue.items.firstOrNull;
        if (next == null) break;
        try {
          await api.completeLevel(next);
          await queue.removeFirst();
        } on RefusedError catch (e) {
          debugPrint('Completion of ${next.levelId} refused: ${e.message}');
          await queue.removeFirst();
        }
      }
    } on Object catch (e) {
      debugPrint('Completions not sent yet: $e');
    } finally {
      _flushing = false;
    }
  }

  /// Claims weekly prizes waiting in the inbox.
  Future<void> claimPrizes() async {
    if (_uid == null) return;
    try {
      final prizes = await api.claimInbox();
      if (prizes.isNotEmpty) onPrizes(prizes);
    } on Object catch (e) {
      debugPrint('Prizes not claimed yet: $e');
    }
  }
}
