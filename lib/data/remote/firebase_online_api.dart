import 'package:cloud_functions/cloud_functions.dart';

import '../sync/online_sync.dart';

/// [OnlineApi] over Firebase Cloud Functions (functions/src/index.ts).
class FirebaseOnlineApi implements OnlineApi {
  FirebaseOnlineApi([FirebaseFunctions? functions])
    : _fn = functions ?? FirebaseFunctions.instanceFor(region: region);

  /// Same region as the Functions and the database (Mumbai).
  static const region = 'asia-south1';

  final FirebaseFunctions _fn;

  Future<Map<String, Object?>> _call(String name, [Object? data]) async {
    try {
      final result = await _fn
          .httpsCallable(
            name,
            options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
          )
          .call<Object?>(data);
      final value = result.data;
      return value is Map ? Map<String, Object?>.from(value) : const {};
    } on FirebaseFunctionsException catch (e) {
      // Bad or unbelievable data: the server will never accept it.
      if (e.code == 'failed-precondition' || e.code == 'invalid-argument') {
        throw RefusedError(e.message ?? e.code);
      }
      rethrow; // offline, unavailable, ...: try again later
    }
  }

  @override
  Future<int> serverTime() async {
    final r = await _call('getServerTime');
    final now = r['now'];
    if (now is! num) throw StateError('No server time');
    return now.toInt();
  }

  @override
  Future<void> completeLevel(PendingCompletion c) =>
      _call('completeLevel', c.toJson());

  @override
  Future<List<Prize>> claimInbox() async {
    final r = await _call('claimInbox');
    final items = r['items'];
    if (items is! List) return const [];
    return [
      for (final i in items)
        if (i is Map && i['coins'] is num && (i['coins'] as num) > 0)
          Prize(
            coins: (i['coins'] as num).toInt(),
            week: i['week'] as String?,
            rank: (i['rank'] as num?)?.toInt(),
          ),
    ];
  }
}
