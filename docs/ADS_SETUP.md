# Ads and purchases

Bead Bloom earns from AdMob ads and one purchase, **Remove ads**. This page has the rules the game follows, then what the owner has to set up in AdMob, Google Play and App Store Connect before the store build earns anything.

Until then everything works with stand-ins: every build shows **Google's test ads**, which fill reliably and are safe to click, and Remove ads shows "Not available in this version yet" because no store sells it.

## Rules

| Ad | When | Limit |
|---|---|---|
| Rewarded: double coins | Level complete, **Watch an ad: +N more** | Once per finished picture |
| Rewarded: free Expand | Storage full or Expand tapped, **Watch an ad: free** | Expand is once per level anyway |
| Rewarded: free tool | Tool popup, **Watch an ad: 1 free** | 5 a day (`free_tool_ads_per_day`) |
| Between levels (interstitial) | After Level complete, when the player moves on from a Journey level | Not in chapter 1 (`interstitial_from_level` 10), at most one every 3 levels (`interstitial_every_levels`) and 3 minutes (`interstitial_gap_seconds`); a rewarded ad counts too. Never mid-level, never after a daily puzzle, never with Remove ads |

- No banners: the board needs the room, and stray taps on banners break AdMob's rules.
- A rewarded ad pays only if it was watched through. If it didn't finish, the game says so and nothing changes.
- The counts for spacing start again each time the app opens. The free-tool count is saved on the phone and starts again only when the date moves forward, so setting the clock back gives nothing.
- `feature_ads` turns everything off. All of these are `GameConfig` values (`lib/core/economy.dart`) under Remote Config keys, so they can be tuned without an update.
- Remove ads stops the ads between levels. Rewarded ads stay, because the player chooses them.

Code: `lib/data/ads/` (`AdService`, `AdUnits`, `Ads` with the rules), `lib/data/remote/admob_ad_service.dart`, `lib/data/purchases/purchase_service.dart` (`Products.removeAds`), `lib/data/remote/store_purchase_service.dart`, `lib/features/settings/ads_section.dart`. Tests: `test/ads_test.dart`.

## 1. AdMob account and apps

1. Sign in at [admob.google.com](https://admob.google.com) with the Google account that owns the Play Console, and finish the payment and tax details.
2. **Apps → Add app**: Android, "Bead Bloom", published on Google Play (`com.vivekjasani.bead_bloom`); then the same for iOS.
3. Copy each **App ID** (`ca-app-pub-…~…`):
   - Android: `android/app/build.gradle.kts`, the `prod` flavor's `admobAppId` (dev keeps the test ID).
   - iOS: `ios/Runner/Info.plist`, `GADApplicationIdentifier`.

## 2. Ad units

For each app, **Ad units → Add**: one **Rewarded** ("Rewarded") and one **Interstitial** ("Between levels"). Put the four IDs (`ca-app-pub-…/…`) into `AdUnits` in `lib/data/ads/ad_service.dart`. Only the prod release build uses them; dev and debug builds always show test ads.

Never tap your own real ads; use the dev flavor, or add your phone as a test device (AdMob → Settings → Test devices).

## 3. Consent (EU, UK, Switzerland) and iPhone tracking

**Privacy & messaging** in AdMob:

1. **European regulations → Create message** for both apps. Publish it. The game shows it at start-up through Google's consent form (UMP), and Settings → **Ad privacy choices** appears for players who must be able to change their answer.
2. iOS: **IDFA explainer → Create message**. It shows before Apple's "Allow tracking?" prompt; the prompt's text is `NSUserTrackingUsageDescription` in `Info.plist`.
3. Optional: **US state regulations** message, if the CHECK note in `site/privacy.html` says it's needed.

iOS also wants Google's full list of `SKAdNetworkItems` in `Info.plist` (only Google's own ID is there now); copy it from the AdMob iOS quick-start page.

## 4. app-ads.txt

1. Put the publisher ID (AdMob → Settings → Account information, `pub-…`) into `site/app-ads.txt`.
2. Publish the site: `firebase deploy --only hosting --project prod`.
3. In the Play Console store listing and App Store Connect, set the developer website to `https://beadbloom-prod.web.app`. AdMob checks `/app-ads.txt` there, and unverified apps earn less.

## 5. Google Play

1. **Monetize → Products → In-app products → Create**: product ID `remove_ads`, name "Remove ads", description "No more ads between levels". Price about USD 3.99 (let Play fill in local prices; around ₹299 in India). **Activate**.
2. **Policy → App content**:
   - **Ads**: "Yes, my app contains ads".
   - **Data safety**: add Device or other IDs (advertising ID, collected and shared, for advertising and fraud prevention), approximate location and app interactions (shared with AdMob), purchase history (collected, for app functionality). Keep the Firebase answers from `FIREBASE_SETUP.md`.
   - **Target audience**: 13 and over. Younger players would bring the Families policy, which needs certified ad settings.
3. Testing a purchase needs a build from Play: upload the **prod** release to **Internal testing**, add your Google account under **License testing**, and install from the testing link. A sideloaded APK, or the dev flavor (a different package), can't find `remove_ads`.

## 6. App Store

1. **App Store Connect → In-App Purchases → +**: Non-Consumable, product ID `remove_ads`, same name and price tier.
2. **App Privacy**: Identifiers (device ID) and Usage Data (advertising data) used for third-party advertising, linked to tracking only if the player allows it; Purchases (purchase history) for app functionality.
3. iOS has no automatic restore at start-up (it can ask for the Apple ID password), so **Restore purchases** in Settings is the way back on a new iPhone. App Review checks that the button is there.

## 7. Before the store build ships

- [ ] Real app IDs and ad unit IDs in place (sections 1 and 2).
- [ ] Consent messages published (section 3).
- [ ] `app-ads.txt` published and the developer website set (section 4).
- [ ] `remove_ads` active in both stores and bought once with a test account.
- [ ] Privacy policy published with its Ads and Purchases sections, store data forms updated.
