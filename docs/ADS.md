# Ads (AdMob) — how money comes in

**Model:** every feature is free. Reports (Planner, Medication, Relapse, Review) and data export
need one short **rewarded video**, which unlocks them for **24 hours**. **Premium** removes all ads.
Premium users never load the ads SDK. If no video is available (offline, no ad to show), the user is
let through: it costs nothing and avoids bad reviews.

The app currently uses **Google's official test ads**. Real ads need the steps below.

## 1. Create the AdMob apps (you, ~15 min)

1. Sign in at <https://admob.google.com> with your Google account and fill in payment details
   (Payments → add a bank account; Google pays monthly once you pass $100).
2. **Apps → Add app** twice: iOS *Growth* (`app.growth`) and Android *Growth* (`app.growth`).
   If the app isn't in the stores yet, choose "No" for "Is the app listed?" and link it later.
3. In each app: **Ad units → Add ad unit → Rewarded**, named `reports_unlock`.
   Reward: amount 1, item `unlock`.
4. **Privacy & messaging**:
   - **GDPR / European regulations message**: create and publish it, for both apps. The app shows it
     to users in Europe, the UK and Switzerland. Without it, ads there won't run.
   - **IDFA explainer** (iOS): optional, it raises the share of iPhone users who allow tracking.
   - **US state regulations**: publish it as well.
5. Send me these four ids. They are **not secrets**, so it's fine to paste them in the chat:
   - iOS **App ID** `ca-app-pub-…~…` and iOS rewarded **unit ID** `ca-app-pub-…/…`
   - Android **App ID** and Android rewarded **unit ID**

## 2. What I change when you send the ids

- `ios/Runner/Info.plist` → `GADApplicationIdentifier`
- `android/app/src/main/AndroidManifest.xml` → `com.google.android.gms.ads.APPLICATION_ID`
- `.github/workflows/ios.yml` → `--dart-define=ADMOB_REWARDED_IOS=…` (and Android later)

## 3. app-ads.txt (needed for full payouts)

AdMob shows you a line like `google.com, pub-1234567890123456, DIRECT, f08c47fec0942fa0`.
It must be served at the root of the developer website listed in the App Store / Play Store
(e.g. `https://mirkokawa.dev/app-ads.txt`). I can add it to the server once you have it.

## 4. Earning more (later)

- **Mediation** (AdMob → Mediation): add Meta Audience Network, AppLovin, Unity and Mintegral.
  More networks compete for each video, so more countries get filled at higher prices.
- Keep "one video = 24 hours". Asking for an ad on every tap makes people uninstall.
- Watch **eCPM** per country in AdMob. If it drops a lot for a region, its mediation needs work.

## Store review notes

- iOS: the tracking prompt text is in `Info.plist` (`NSUserTrackingUsageDescription`). In App
  Store Connect → App Privacy, declare **Identifiers (Device ID)** and **Usage Data**, used for
  third-party advertising.
- Google Play: Data safety → "Advertising ID collected, shared with Google for ads"; set
  **Contains ads: Yes**.
