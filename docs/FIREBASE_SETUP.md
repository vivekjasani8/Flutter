# Firebase setup (before Phase 6)

Bead Bloom uses two Firebase projects: **dev** for building and testing, and
**prod** for the store release. Keeping them apart means test data never
mixes with real players.

Steps marked **(you)** need your Google account. Steps marked **(Claude)** can
be done from the project once yours are finished.

## 1. Create the two projects — done Dec 6, 2026

Created with the Firebase CLI on the account that owns `idle-miner-sim`:

- **`beadbloom-dev`**, "Bead Bloom Dev":
  [console](https://console.firebase.google.com/project/beadbloom-dev/overview)
- **`beadbloom-prod`**, "Bead Bloom":
  [console](https://console.firebase.google.com/project/beadbloom-prod/overview)

Google Analytics is not linked yet. For prod, link it under **Project
settings → Integrations → Google Analytics** before Phase 6 adds the
analytics events.

For reference, the console way (not needed again):

In the [Firebase console](https://console.firebase.google.com), choose
**Add project** twice:

| | Dev | Prod |
| --- | --- | --- |
| Project name | Bead Bloom Dev | Bead Bloom |
| Project ID (asked for, or shown under the name) | `beadbloom-dev` | `beadbloom-prod` |
| Google Analytics | Off (optional) | **On** (needed for the level funnels and Crashlytics) |

If an ID is taken, Firebase offers one with a suffix such as `beadbloom-dev-3f2a1`.
That's fine: just note the exact IDs.

Use the same Google account the Firebase CLI on this computer is signed in to
(the one that owns `idle-miner-sim`). Otherwise, run `firebase login --reauth`
in a terminal and sign in with the account that should own the game.

## 2. Turn on the services

**Firestore: done Dec 6, 2026** with the Firebase CLI, in both projects:
`(default)` database, Native mode, location **asia-south1 (Mumbai)**, chosen
"for right now". It is locked with deny-all rules (`firestore.rules`) until
Phase 6 writes the real ones. `firebase.json` pins the location, because
`firebase deploy` would otherwise create a missing database in `nam5` (US).

- A region can't be changed. While the databases are empty they can be
  deleted and recreated elsewhere; once prod holds players' data, the region
  stays. Turn on delete protection for prod before launch:
  `firebase firestore:databases:update "(default)" --delete-protection ENABLED --project prod`.

**Rules:** the player-save rules in `firestore.rules` are deployed to **dev** (Dec 6, 2026) and were checked live: own save read and write work; leaderboard fields, other players' documents, leaderboards, negative coins and deletes are refused. Since then the rules also cover leaderboards (read when signed in) and prize inboxes (owner read), and have emulator tests (`cd functions; npm run test:emulator`); they and the leaderboard index (`firestore.indexes.json`) are deployed to dev. **Prod still runs deny-all**: deploy to it with `firebase deploy --only firestore --project prod` when ready. Deploy rules to one project at a time: `firebase deploy --only firestore:rules --project dev`.

**Daily reminder rules:** `reminders/{uid}` (installation ID, time zone, last day played; owner only) is deployed to **dev** (Dec 6, 2026) and was checked live: own write, read and delete work; an out-of-range time zone, extra fields, and other players' documents are refused.

**Still to do in the console (you):**

- Both projects: Anonymous sign-in. **Done Dec 6, 2026** (Authentication →
  Sign-in method → Anonymous →
  [dev](https://console.firebase.google.com/project/beadbloom-dev/authentication/providers),
  [prod](https://console.firebase.google.com/project/beadbloom-prod/authentication/providers)).
- Prod: link **Google Analytics** under *Project settings → Integrations*
  ([prod](https://console.firebase.google.com/project/beadbloom-prod/settings/integrations)).
- Remote Config needs nothing: its defaults are uploaded from the project
  in Phase 6.

Original instructions, for reference:

1. **Build → Authentication → Get started → Sign-in method → Anonymous →
   Enable.** (Google and Apple sign-in come later in Phase 6.)
2. **Build → Firestore Database → Create database.**
   - Choose **production mode** (Phase 6 writes the security rules).
   - Location: choose the region closest to most of your players. **It can't
     be changed later.** For example `asia-south1` (Mumbai) for India, or the
     multi-region `nam5` (US) or `eur3` (Europe) for a worldwide audience. Use
     the same location for both projects.
3. **Run → Remote Config → Create configuration.** You can leave it empty; the
   app has built-in defaults.

## 3. Decide on the Blaze plan (you)

Cloud Functions (scoring, check-in by server date, the weekly leaderboard reset
and prizes) can only be **deployed** on the Blaze (pay-as-you-go) plan.

- **Dev** can stay on the free Spark plan: Functions run in the local emulator.
- **Prod** needs Blaze before launch. Small games usually stay inside the free
  allowance, but add a **budget alert** (for example $5) under
  *Usage and billing* when you switch.

You can do this later; Phase 6 can be built and tested without it.

## 4. Connect the app — done Dec 6, 2026

- Registered apps (both projects): Android `com.vivekjasani.bead_bloom` (prod) and
  `com.vivekjasani.bead_bloom.dev` (dev); iOS `com.vivekjasani.beadBloom` (prod) and
  `com.vivekjasani.beadBloom.dev` (dev).
- Config files: `lib/firebase/firebase_options_{dev,prod}.dart`,
  `android/app/src/{dev,prod}/google-services.json`,
  `ios/flavors/{dev,prod}/GoogleService-Info.plist`. These Firebase client
  configs are meant to ship inside the app; they are not secrets. Access is
  controlled by the security rules (and App Check in Phase 6).
- Android builds: `flutter run --flavor dev` and `flutter build appbundle --flavor prod`.
  A run without `--flavor` fails on Android; always pass one.
- iOS (on a Mac): create `dev` and `prod` schemes and build configurations,
  and copy the matching `ios/flavors/<flavor>/GoogleService-Info.plist` into
  the app in a build phase. The app already starts Firebase from the Dart
  options without the plist; the plist matters for Crashlytics, Analytics
  and push.
- `.firebaserc` has the aliases `dev` (default) and `prod`, for
  `firebase deploy --project prod` later.

Plan before this was done:

Then Claude will:

1. Install the FlutterFire CLI (`dart pub global activate flutterfire_cli`).
2. Set up **dev** and **prod** builds. Dev installs as
   `com.vivekjasani.bead_bloom.dev` so both versions fit on one phone.
3. Run `flutterfire configure` for each project. This registers the Android
   and iOS apps in Firebase and writes the config files.
4. Initialise Firebase in the app and add anonymous sign-in on launch. The
   game still plays fully offline.

iOS needs a Mac with Xcode to build. The config files are written from here,
but the first iOS build and the Apple sign-in setup happen on a Mac.

## 5. Push notifications (the daily reminder)

- **Android:** nothing to set up. The `dailyReminder` Cloud Function sends
  through FCM once it's deployed (Blaze). Phones see the "Daily reminder"
  channel in Android's notification settings.
- **iOS (on a Mac, with the Apple developer account):**
  1. Apple Developer → Keys → create a key with **Apple Push Notifications
     service (APNs)**; download the `.p8` file once.
  2. Firebase console → Project settings → Cloud Messaging → Apple app
     configuration → upload the key (Key ID and Team ID) for **each** iOS app
     (dev and prod).
  3. Xcode → Runner → Signing & Capabilities → add **Push Notifications**.
  Until then iOS has no installation registered for push and simply gets
  no reminder.
- Testing: who gets a reminder and when is covered by the emulator tests
  (`npm run test:emulator`); a real push on a phone needs the function
  deployed (Blaze).

## 6. Google / Apple sign-in and App Check

The app code is done (Dec 6, 2026): Settings → Account lets a guest link
Google (and Apple on iOS); if that account already has a game from another
phone, the player is asked before loading it (the game with more finished
levels is kept). App Check runs in the app; `completeLevel` and
`claimInbox` refuse calls without it once deployed.

**Done from here:** the debug key's SHA-1 and SHA-256 are on the **dev**
Android app (needed by Google sign-in and Play Integrity). Prod gets the
release key's fingerprints in Phase 8 (from Play App Signing).

**Console steps (you), dev first:**

1. **Google sign-in:** Authentication → Sign-in method → Add new provider →
   **Google** → Enable → choose the support email → Save
   ([dev](https://console.firebase.google.com/project/beadbloom-dev/authentication/providers),
   [prod](https://console.firebase.google.com/project/beadbloom-prod/authentication/providers)).
   **Done Dec 6, 2026** in both projects. The config files were downloaded
   again (`google-services.json` and `GoogleService-Info.plist`, both
   flavors) and now carry the Google client IDs; the iOS client IDs are also
   in `firebase_options_{dev,prod}.dart`. Dev Android has its Android OAuth
   client (from the debug SHA-1); prod gets one after the release SHA-1 is
   added (Phase 8), then download prod's `google-services.json` again.
2. **App Check, dev:** App Check → Apps → the dev Android app
   (`com.vivekjasani.bead_bloom.dev`) → **Play Integrity** → accept and
   save. Then its menu (⋮) → **Manage debug tokens** → **Add debug token** →
   Generate → name it (e.g. "Vivek's phone") → save, and keep the value.
   **Done Dec 6, 2026.** Dev builds use the debug provider: put the token in
   the git-ignored `dart_defines/dev.json` (see `dart_defines/README.md`)
   and run `flutter run --flavor dev --dart-define-from-file=dart_defines/dev.json`
   (or register the token the app prints on its first run in logcat).
3. **Don't enforce yet.** App Check → APIs → Cloud Firestore stays on
   *Monitoring*. Turn on enforcement only when the metrics show almost all
   requests as verified (after the store release), or players on old
   versions are locked out.

**Later / on a Mac:**

- Prod App Check: Play Integrity needs the app on Google Play (and the
  release SHA-256); iOS App Attest needs the Team ID (App Check → Apps →
  iOS app → App Attest).
- Sign in with Apple: Authentication → Apple → Enable; Apple Developer →
  the App ID gets **Sign in with Apple**; Xcode → Signing & Capabilities →
  **Sign in with Apple**.
- Google sign-in on iOS: add each flavor's `REVERSED_CLIENT_ID` (from its
  `GoogleService-Info.plist`) as a URL scheme in `Info.plist` (per flavor,
  e.g. through a build setting). The client ID itself comes from the
  Firebase options.

## 7. Deleting an account (Phase 8)

Both stores require it, and the app code is done (Dec 6, 2026): Settings →
Account → **Delete account** calls the `deleteAccount` Cloud Function, which
deletes `users/{uid}` (with the cloud save and prize inbox), the player's
entry on every leaderboard, `reminders/{uid}`, and then the Auth user. The
phone erases its own save and starts over as a new guest.

- **Nothing to set up in the console**: it works once the Functions are
  deployed (Blaze). Like the others, it can be checked locally:
  `firebase emulators:exec --only auth,functions,firestore --project demo-beadbloom "<script>"`.
- **Google Play (you):** the data safety form also asks for a **web link**
  where people can request deletion without the app: `site/delete-account.html`
  (section 8).
- **Apple (on a Mac):** for players who linked Sign in with Apple, deleting
  asks them to sign in with Apple once more, then revokes the app's Apple
  token (an App Store rule). Try it on an iPhone once Apple sign-in is set
  up.

## 8. The website: privacy policy and account deletion

Drafted Dec 6, 2026 in `site/`, served by Firebase Hosting (free, no Blaze
needed): `/privacy`, `/delete-account` and a small home page. Both stores
need the privacy policy's address; Google Play's data safety form also
needs the deletion page's.

**Before publishing (you):**

1. Fill in the yellow placeholders in `site/*.html`: `DEVELOPER_NAME` (as
   on the store listing), `SUPPORT_EMAIL`, `EFFECTIVE_DATE`, and
   `ANALYTICS_MONTHS` (set Analytics → Admin → Data collection and
   modification → Data retention first, to 2 or 14 months). Check nothing is
   left: `Select-String -Path site\*.html -Pattern 'DEVELOPER_NAME|SUPPORT_EMAIL|EFFECTIVE_DATE|ANALYTICS_MONTHS'`.
2. Decide the two `CHECK` notes in `privacy.html`: the target age (it must
   match Play Console and App Store Connect; under-13s bring Google Play's
   Families policy), and, if the game is offered in the EU or UK, whether
   Analytics needs a consent prompt there. The text is a plain-language
   draft, not legal advice: have it checked if you can.
3. Preview: `firebase emulators:start --only hosting --project demo-beadbloom`,
   then http://localhost:5000/privacy.
4. Publish: `firebase deploy --only hosting --project prod`. The pages are
   then at https://beadbloom-prod.web.app/privacy and
   https://beadbloom-prod.web.app/delete-account. Enter them in Play Console
   (App content → Privacy policy; Data safety → Data deletion) and App
   Store Connect (App Privacy → Privacy Policy URL).

**Keep it true.** The policy describes what the app does now. Ads, purchases,
a new SDK, or a name players choose themselves mean updating the policy and
the store forms before that release.

**Advertising ID:** the game shows AdMob ads (docs/ADS_SETUP.md), so the
Android app has the `AD_ID` permission and AdMob uses the ID. Analytics'
own ad ID collection stays off (`AndroidManifest.xml`). In Play Console →
App content → Advertising ID, answer **Yes**, for advertising and fraud
prevention.

**Data safety form:** the data the policy lists: email address (only if
Google or Apple is connected; optional; account management), app
interactions (analytics, level completions for the rankings), crash logs and
diagnostics, and device or other IDs (player ID, Firebase installation ID,
Analytics app instance ID). Encrypted in transit: yes. Deletion: yes, in the
app and by request. Firebase processes data for us; AdMob's data is shared
for advertising, and purchases add purchase history (docs/ADS_SETUP.md → 5). Check each Firebase SDK against Google's
[Play data disclosure](https://firebase.google.com/docs/android/play-data-disclosure)
page while filling it in.

**In the app:** Settings → **Privacy policy** opens
https://beadbloom-prod.web.app/privacy in a browser tab inside the app
(`AppLinks.privacy` in `lib/core/links.dart`; Apple requires a link in the
app). It shows "Site Not Found" until the pages are published, so publish
before the first store build.

**Still missing:** a way to act on emailed deletion requests (find the user
under Authentication by email, then delete their data the way the
`deleteAccount` Function does).

## Later, for the security-rules tests

The Firestore emulator needs Java. Install a JDK (for example Temurin 21) when
Phase 6 reaches the security rules.
