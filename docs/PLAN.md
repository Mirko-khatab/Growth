# Growth — Master Plan

> App name: **Growth**. Platforms: **Android + iOS**. Themes: **dark + light**.
> Package id: `app.growth`. Everything brand-related lives in one config file so renaming is a 5-minute job.

---

## 1. Product scope (modules)

| # | Module | Key features |
|---|--------|--------------|
| 1 | **Habits** (build & quit) | Build habits (daily / specific weekdays / N× per week), Quit habits (clean-time counter), 🔥 streaks with milestones (3, 7, 14, 30, 60, 90, 180, 365), calendar heatmap, relapse log with *reason + trigger + mood + time*, "value saved" (money / hours you didn't waste), motivational notifications |
| 2 | **Tasks & Growth** | Daily tasks & responsibilities, recurring tasks, priorities, categories, self-improvement goals with measurable progress, short daily journal / reflection |
| 3 | **Finance** | Wallets per currency (USD, IQD), income (salary) & expenses with categories, transfers & currency exchange between wallets, exchange-rate history, balances, budgets, charts |
| 4 | **Gym** | Coach's plan (program → days → exercises with target sets/reps), workout session logging, full set history, **progressive-overload suggestions**, PRs, estimated 1RM charts |
| 5 | **Nutrition & Activity** | Meal plan, food log, calories & macros, daily activity (steps, active kcal), body-weight log |
| 6 | **Reports & Dashboard** | Today screen, cross-module insights, relapse-reason reports, spending reports, strength progression, weekly/monthly summaries |
| 7 | **Account & Billing** | Auth, profile, language, currency preference, plan (Free / Pro), entitlements |

---

## 2. Tech stack

### Mobile — Flutter
| Concern | Choice | Why |
|---|---|---|
| State management | **Riverpod 2** (+ `riverpod_generator`) | Testable, compile-safe, scales well |
| Routing | **go_router** | Declarative, deep links, guards (auth / paywall) |
| HTTP | **dio** + interceptors | Auth refresh, error mapping, logging |
| Models | **freezed** + **json_serializable** | Immutable models, unions for states |
| Local cache / offline | **drift** (SQLite) | Log sets at the gym with no signal; sync later |
| Charts | **fl_chart** | Beautiful, fully customizable |
| Calendar | **table_calendar** + custom heatmap | Habit calendar |
| Notifications | **flutter_local_notifications** (scheduled, offline) + **FCM** (server-pushed) | Motivation reminders |
| Animations | **flutter_animate**, **lottie** (fire streak animation), **rive** optional | "Enjoyable to use" |
| i18n | Flutter **gen-l10n** (ARB files): `en`, `ar`, `ckb` | Built-in, type-safe; RTL for ar/ckb |
| Secure storage | **flutter_secure_storage** | Tokens |

### Backend — Node.js + Express + MySQL
| Concern | Choice | Why |
|---|---|---|
| Language | **TypeScript** | Safety for a large codebase |
| Framework | **Express 5** | As requested |
| DB | **MySQL 8** | As requested |
| ORM / migrations | **Prisma** | Typed queries, versioned migrations |
| Validation | **Zod** | One schema → validation + types (+ OpenAPI generation) |
| Auth | JWT access (15 min) + rotating refresh tokens (DB-stored, hashed), argon2 passwords | Secure, mobile friendly |
| Jobs | **BullMQ** + Redis (later) or `node-cron` (MVP) | Streak recalculation, push notifications, rate fetching |
| Logging | **pino** | Fast structured logs |
| Testing | **Vitest** + **supertest** | Unit + API tests |
| API docs | OpenAPI generated from Zod (`zod-to-openapi`) | Can auto-generate the Dart client later |
| Dev env | **Docker Compose** (MySQL + Redis + API) | One command setup |

---

## 3. Repository layout (monorepo)

```
newproject/
├─ app/                         # Flutter
│  ├─ assets/fonts/ArkanPeyda/  # the provided font (9 weights)
│  ├─ assets/lottie/            # fire, confetti
│  ├─ l10n/                     # app_en.arb, app_ar.arb, app_ckb.arb
│  └─ lib/
│     ├─ main.dart
│     ├─ app/                   # App widget, router, bootstrap, env
│     ├─ core/                  # cross-cutting, zero feature knowledge
│     │  ├─ design_system/      # tokens, theme, GlassCard, buttons, charts wrappers…
│     │  ├─ network/            # dio client, interceptors, ApiException
│     │  ├─ storage/            # drift db, secure storage
│     │  ├─ l10n/               # ckb delegates, locale controller
│     │  ├─ entitlements/       # Feature enum, EntitlementGate widget, paywall
│     │  ├─ notifications/
│     │  └─ utils/              # money, dates, result types
│     └─ features/
│        ├─ auth/ habits/ tasks/ finance/ gym/ nutrition/ reports/ settings/
│        └─ <feature>/
│           ├─ data/            # DTOs, remote + local data sources, repository impl
│           ├─ domain/          # entities, repository interfaces, use-cases
│           └─ presentation/    # screens, widgets, riverpod controllers
├─ server/                      # Express + TS
│  ├─ prisma/schema.prisma
│  └─ src/
│     ├─ app.ts / server.ts
│     ├─ config/                # env (zod-validated)
│     ├─ core/                  # errors, http helpers, auth middleware, pagination, money
│     ├─ entitlements/          # plans, features, requireFeature(), checkLimit()
│     └─ modules/
│        └─ <module>/           # habits, tasks, finance, gym, nutrition, reports, auth, billing
│           ├─ <m>.routes.ts
│           ├─ <m>.controller.ts   # thin: parse → call service → respond
│           ├─ <m>.service.ts      # business rules (streaks, overload, FX)
│           ├─ <m>.repository.ts   # Prisma only here
│           ├─ <m>.schemas.ts      # Zod request/response schemas
│           └─ <m>.test.ts
├─ docker-compose.yml
└─ docs/
```

### Reusability rules (both sides)
1. **Layers never skip**: route → controller → service → repository. UI → controller → use-case/repository.
2. **Business logic is pure functions** (`computeStreak`, `suggestNextWeight`, `convertMoney`) — no DB, no HTTP → trivially unit-tested and reused by reports.
3. **One generic pattern per CRUD module** (`BaseRepository`, `crudRouter()` factory on the server; `AsyncListController<T>` on the client) — new modules are mostly config.
4. **Errors are codes, not sentences** (`HABIT_NOT_FOUND`, `LIMIT_REACHED`) — the app translates them, so the API is language-agnostic.
5. **Design system first** — screens only compose `core/design_system` widgets; no raw colors/sizes in features.
6. **UUIDv7 primary keys generated on the client** → offline creation + painless sync, and safe to expose in URLs.
7. **Every row has `user_id`, `created_at`, `updated_at`, `deleted_at`** (soft delete → sync + undo).

---

## 4. Visual identity

### Colors (taken from the reference image — logo NOT used)
| Token | Hex | Use |
|---|---|---|
| `bgDeep` | `#141D20` | App background (dark, primary theme) |
| `bg` | `#1E2A2D` | Screen surfaces |
| `surfaceGlass` | `rgba(255,255,255,0.06)` + 20px blur + 1px `rgba(255,255,255,0.10)` border | **Translucent glass cards** |
| `tealGlass` | `rgba(69,193,190,0.14)` | Tinted glass, selected states |
| `primary` | `#45C1BE` | Teal accent (the "eyes") |
| `primaryMuted` | `#3E6B6A` | Secondary, the blurred streaks in the image |
| `onBg` | `#F4F6F6` | Text |
| `onBgMuted` | `#9AA9AB` | Secondary text |
| `fire` | gradient `#FFB547 → #FF6A3D` | 🔥 streaks only — warm contrast against the cool teal |
| `success` / `danger` | `#5BD69A` / `#FF6B6B` | Income/expense, done/relapse |

A light theme is derived from the same tokens later. The "transparent" feel = **glassmorphism**: frosted translucent cards over a subtly animated dark-teal gradient with soft blurred light bars (echoing the image's motion-blur strips).

### Typography
- **Arkan Peyda** (Thin → Black, 9 weights) as the app font for all three languages.
- Verified: the font covers Latin, Arabic, Kurdish (ڕ ڵ ۆ ێ ە …) and Eastern-Arabic digits — one font for all three languages.

### Motion & delight
- Fire icon grows / changes color by streak tier, flame Lottie on check-in, confetti at milestones.
- Haptics on check-in, swipe-to-complete tasks, animated counters for clean time & money saved.

---

## 5. Domain design — the hard parts

### 5.1 Habits & streaks
- `habits` (type: `build | quit`, schedule rule, target, `cost_per_occurrence`, `minutes_per_occurrence`, color, icon, reminder times)
- `habit_logs` (build: done/skipped per date) · `relapses` (quit: datetime, `reason_id`, trigger, mood 1–5, note)
- `relapse_reasons` (user-defined + localized presets: boredom, stress, loneliness, couldn't sleep, notifications, …)
- **Streak** = pure function over logs + schedule (skipped non-scheduled days don't break it). Cached on `habits.current_streak / best_streak` and recalculated on write.
- **Value saved** (quit habits) = clean days × cost/day and × minutes/day → "You saved 41 hours and $120".
- **Reports**: top reasons (bar/donut), relapses by weekday × hour (heatmap), streak history, success rate per month.

### 5.2 Finance with USD & IQD
- Money is stored as **integer minor units** (`BIGINT`) + `currency` — never floats. USD → cents; IQD → whole dinars.
- **Wallets** are per currency (e.g., "Cash IQD", "Cash USD", "Bank USD"). A wallet's balance is always in its own currency — fluctuations never corrupt it.
- **Exchange rates** table: `(base, quote, rate, effective_at, source: manual|api)`. Manual entry is first-class because the Iraqi market rate differs from the official one.
- Every transaction stores a **rate snapshot** to the user's reporting currency at the time it happened.
- **Exchanging money** = a transfer between two wallets recording the *actual* rate you got (100 USD → 148,500 IQD).
- Reports can show totals: *at historical rates* (what it cost then) or *at today's rate* (what it's worth now) — toggle.
- Categories, budgets per category/month, recurring income (salary), charts: spending by category, income vs. expense over time, balance trend, net worth in chosen currency.

### 5.3 Gym & progressive overload
- `programs → program_days → program_exercises (target sets, rep range, rest, increment)`
- `workout_sessions → session_exercises → sets (weight, reps, RPE, is_warmup)` — full immutable history.
- **Suggestion rule** (pure function, configurable per exercise): if all working sets hit the top of the rep range last session → +increment (default 2.5 kg upper / 5 kg lower body); if within range → same weight, aim +1 rep; if missed twice → deload 10%.
- When opening an exercise: previous session's sets shown inline, suggested target pre-filled.
- Charts: top set weight, estimated 1RM (Epley), volume per week; PR badges.

### 5.4 Nutrition & activity
- `foods` (user + seeded common Iraqi/Kurdish foods), `meal_plans`, `meal_logs`, `daily_activity` (steps, active kcal, water), `body_metrics`.
- Daily calorie target vs. eaten vs. burned ring.

### 5.5 Monetization-ready architecture
- `plans` (free, pro), `features` (`habits.unlimited`, `finance.multi_currency`, `reports.advanced`, `gym.progression`, `export`…), `plan_features` (with numeric limits like `habits.max = 3`), `subscriptions`.
- Server: `requireFeature('reports.advanced')` and `checkLimit('habits.max')` middleware — **the server is the source of truth**.
- App: `GET /me/entitlements` cached; `EntitlementGate(feature:, child:, fallback: PaywallTeaser)` widget.
- Billing provider is abstracted (`BillingProvider` interface) → plug in RevenueCat / Google Play / App Store, or local Iraqi gateways (FIB, ZainCash, FastPay) later.
- You (owner) get a lifetime Pro flag.

### 5.6 Internationalization
- Locales: `en`, `ar`, `ckb` (Central Kurdish / Sorani). `ar` & `ckb` are RTL — all layouts use `EdgeInsetsDirectional` / `AlignmentDirectional`.
- Flutter has no built-in Material/Cupertino localizations for `ckb` → we ship custom delegates (fallback to Arabic-script formatting).
- Numbers: user choice of Western (123) or Eastern Arabic (١٢٣) digits. Dates via `intl`.
- Server-side content that needs translation (motivational quotes, preset reasons, preset categories) is stored with a `translations` JSON column keyed by locale.

---

## 6. Delivery phases

| Phase | Deliverable |
|---|---|
| ✅ **0. Foundation** | Monorepo, Docker MySQL, Express skeleton (config, errors, auth, entitlements), Prisma schema v1, Flutter shell: theme + glass design system + font + i18n (3 langs, RTL) + router + auth screens + bottom navigation |
| ✅ **1. Habits** | Build/quit habits, check-ins, 🔥 streaks, calendar heatmap, relapse logging with reasons, local motivational notifications, value-saved counter |
| ✅ **2. Tasks & Growth** | Daily tasks, recurring tasks, goals with progress, journal |
| ✅ **3. Finance** | Wallets, transactions, categories, FX rates & exchange, balances, charts, budgets |
| ✅ **4. Gym** | Coach plan entry, workout logging, history, overload suggestions, PRs & charts |
| ✅ **5. Nutrition & Activity** | Meal plan, food log, calories/macros, activity & weight |
| ✅ **6. Reports & Dashboard** | Today screen, relapse-reason reports, monthly reviews, export (CSV/PDF) |
| **7. Monetization & release** ✅ | Paywall, local payments (FIB/ZainCash/FastPay/cash, admin-approved), App Store/Play via RevenueCat webhook, Docker image, VPS (Caddy HTTPS) + managed-host deploy, release signing — see [RELEASE.md](RELEASE.md) |

Each phase ends with: API tests passing, the feature usable end-to-end in the app, in all 3 languages.

---

## 7. Prerequisites on this machine
- ✅ Node.js v26, Git
- ❌ **Flutter SDK** — needs install (https://docs.flutter.dev/get-started/install/windows) + Android Studio / emulator
- ❌ **MySQL 8** — install MySQL Server *or* Docker Desktop (recommended: Docker → `docker compose up`)
