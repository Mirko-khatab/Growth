# Release & operations

Everything needed to put Growth in users' hands: hosting the API, taking payments, and publishing the app.

---

## 1. Host the API

One Docker image (`server/Dockerfile`) runs everywhere. On every start it applies pending migrations
(`prisma migrate deploy`), syncs reference data (plans, features, presets — idempotent), then serves on port 4000.

### Option A: VPS (cheapest, full control, ~$5–6/month)

Any Ubuntu VPS with 1 GB RAM (Hetzner, DigitalOcean, Contabo…).

1. Point a domain at the server, e.g. an `A` record `api.yourdomain.com → <server IP>`.
2. Install Docker: `curl -fsSL https://get.docker.com | sh`
3. Copy the repo to the server (git clone or `scp`), then:
   ```bash
   cp deploy/.env.prod.example deploy/.env.prod
   nano deploy/.env.prod           # domain, passwords, JWT secret, payment details
   docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod up -d --build
   ```
4. Caddy gets the HTTPS certificate automatically. Check `https://api.yourdomain.com/health`.

The stack runs MySQL (private, not exposed), the API, and Caddy (HTTPS).
- **Update**: `git pull && docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod up -d --build`
- **Back up the database** (daily cron recommended):
  ```bash
  docker compose -f deploy/docker-compose.prod.yml exec -T mysql \
    sh -c 'mysqldump -u root -p"$MYSQL_ROOT_PASSWORD" growth' | gzip > backup-$(date +%F).sql.gz
  ```

### Option B: Managed host (no server to maintain)

Railway, Render or Fly.io build `server/Dockerfile` directly.

1. Create a **MySQL** database on the host (or use a managed one such as Aiven / PlanetScale-compatible MySQL).
2. Create a service from this repo with **root directory `server`** (it detects the Dockerfile).
3. Set environment variables:
   | Variable | Value |
   |---|---|
   | `DATABASE_URL` | `mysql://user:pass@host:3306/growth` (from step 1) |
   | `JWT_ACCESS_SECRET` | 32+ random characters |
   | `NODE_ENV` | `production` |
   | `PORT` | whatever the host requires (Railway/Render inject it) |
   | payment variables | see section 2 |
4. Health check path: `/health`. Attach a custom domain; the host provides HTTPS.

### Point the app at production

```bash
flutter build appbundle --release --dart-define=API_URL=https://api.yourdomain.com \
  --dart-define=REVENUECAT_ANDROID_KEY=goog_xxx
```

Release builds must use `https://`; plain HTTP is only allowed in debug builds.

---

## 2. Payments

Both methods create a subscription row on the server, and the server is the only thing that decides who has Pro.

### Owner account

```bash
cd server
npm run user:grant -- --email you@example.com --admin        # can approve local payments
npm run user:grant -- --email you@example.com --lifetime     # Pro forever, no payment
```

(In Docker: `docker compose ... exec api node dist/scripts/grant.js --email you@example.com --admin`)

### Local Iraqi payments (FIB, ZainCash, FastPay, cash)

1. Set where users should send money (a method is shown only when its variable is set):
   `PAY_FIB_ACCOUNT`, `PAY_ZAINCASH_NUMBER`, `PAY_FASTPAY_NUMBER`, `PAY_CASH_NOTE`
2. The user picks a plan, sends the money in their wallet app, and submits the transaction number.
3. You open **More → Payment approvals** in the app, check the payment arrived, and tap **Approve**.
   Pro unlocks immediately, stacked on top of any remaining time.

Prices live in `server/src/modules/billing/billing.domain.ts` (`PRODUCTS`). Changing them needs no app update.

> Wiring a merchant API (automatic confirmation from FIB / ZainCash) later needs only a new route that
> calls the same `grant` logic. The approval flow stays as a fallback.

### App Store & Google Play (via RevenueCat)

RevenueCat handles both stores, receipts and renewals; it's free up to $2.5k/month in revenue.

1. **Play Console**: create subscriptions `growth_pro_monthly` and `growth_pro_yearly`.
   **App Store Connect**: same product ids, in one subscription group.
2. **RevenueCat**: create a project, add both apps, import the products, and put them in the
   **current Offering** as the monthly and annual packages.
3. **Webhook**: RevenueCat → Integrations → Webhooks:
   - URL: `https://api.yourdomain.com/v1/billing/revenuecat/webhook`
   - Authorization header: a long random string, also set as `REVENUECAT_WEBHOOK_AUTH` on the server.
4. Build the app with the public SDK keys: `--dart-define=REVENUECAT_ANDROID_KEY=goog_…` /
   `--dart-define=REVENUECAT_IOS_KEY=appl_…`. Without keys the store button is hidden.

> Store policy: Google Play and Apple require their own billing for digital subscriptions sold **inside**
> the app. Offering local payment inside the store builds can get an update rejected. Safe options:
> keep local payment for a direct-download APK / website build, or have users pay locally on a web page.
> Check current Play / App Store rules for your region before release.

---

## 3. Publish the app

### Android (Google Play)

1. Create the upload key once (keep the file and passwords backed up, since every future update needs them):
   ```bash
   keytool -genkey -v -keystore app/android/growth-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias growth
   cp app/android/key.properties.example app/android/key.properties   # fill in the passwords
   ```
2. Bump `version:` in `app/pubspec.yaml` (e.g. `1.0.1+2`; the number after `+` must always increase).
3. `flutter build appbundle --release --dart-define=API_URL=…` produces `build/app/outputs/bundle/release/app-release.aab`.
4. Play Console: upload to Internal testing, then fill in the store listing, content rating, data-safety form and
   **privacy policy URL**, then roll out to production.

### iOS (App Store)

Needs a Mac with Xcode and an Apple Developer account ($99/year).
1. Open `app/ios/Runner.xcworkspace`, set the bundle id `app.growth` and your team under *Signing & Capabilities*,
   and add the **In-App Purchase** capability.
2. `flutter build ipa --release --dart-define=API_URL=… --dart-define=REVENUECAT_IOS_KEY=…`
3. Upload with Xcode / Transporter → TestFlight → App Review.

### Store checklist

- [ ] App icon and screenshots (EN / AR / Kurdish)
- [ ] Privacy policy page: the data stored (account, habits, finance, health data), no selling, how to delete
- [ ] Account deletion path (both stores require one)
- [ ] Test the purchase with a sandbox / license-tester account before publishing
