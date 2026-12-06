import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/analytics.dart';
import 'core/feedback.dart';
import 'core/music.dart';
import 'data/local/key_value_store.dart';
import 'data/remote/firebase_account_service.dart';
import 'data/remote/firebase_online_api.dart';
import 'data/remote/firebase_push.dart';
import 'data/remote/firestore_cloud_save.dart';
import 'data/remote/leaderboard_repository.dart';
import 'data/repositories/level_repository.dart';
import 'firebase/online_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only (also set in AndroidManifest.xml and Info.plist).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Side by side, not one after another, so a low-end phone starts sooner;
  // the native splash shows meanwhile. Online features are extras: the
  // game plays fully offline without them.
  final (store, levels, _, _, online) = await (
    HiveStore.open(),
    LevelRepository().loadAll(),
    AppFeedback.preload(),
    AppMusic.initialize(),
    OnlineServices.start(),
  ).wait;

  runApp(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        levelsProvider.overrideWithValue(levels),
        musicProvider.overrideWithValue(AppMusic()),
        if (online) ...[
          cloudSaveStoreProvider.overrideWithValue(
            FirestoreCloudSaveStore(FirebaseFirestore.instance),
          ),
          analyticsProvider.overrideWithValue(FirebaseGameAnalytics()),
          onlineApiProvider.overrideWithValue(FirebaseOnlineApi()),
          leaderboardRepoProvider.overrideWithValue(
            FirestoreLeaderboardRepository(FirebaseFirestore.instance),
          ),
          pushServiceProvider.overrideWithValue(FirebasePushService()),
          accountServiceProvider.overrideWithValue(FirebaseAccountService()),
          reminderStoreProvider.overrideWithValue(
            FirestoreReminderStore(FirebaseFirestore.instance),
          ),
          authUidProvider.overrideWith(
            (ref) =>
                FirebaseAuth.instance.authStateChanges().map((u) => u?.uid),
          ),
        ],
      ],
      child: const BeadBloomApp(),
    ),
  );
}
