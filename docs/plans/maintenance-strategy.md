# HUX post-launch maintenance strategy

Dec 20, 2026 · @Mohan

HUX can be kept healthy after launch with what it already has: one Flutter app, one Supabase project, and phone-only health data. This plan adds automation, monitoring and a release rhythm around that, and changes none of the architecture.

## What HUX runs on today

| Layer | What it is | Notes for maintenance |
| --- | --- | --- |
| App | Flutter 3.50, Dart 3.14; one codebase for iOS and Android | `flutter analyze` and about 950 unit and widget tests, run by hand today |
| Build config | `--dart-define-from-file` with `.env` (real), `.env.mock` (demo), `.env.example` (template); all but the example are gitignored | Release builds must never use `.env.mock`; `HUX_DEMO_SEED` and `HUX_ASK_RECORDS` are debug-only flags |
| Health data | Apple HealthKit and Android Health Connect through the `health` package; HealthKit anchored queries and background delivery in Swift | Health data stays on the phone in an encrypted SQLite store, excluded from iCloud backup |
| Native code | Swift in `AppDelegate.swift` (AlarmKit wake alarm, widget, calendar, health changes, Face check); Kotlin in `MainActivity.kt` (widget, calendar, battery guide, secure screen) | Platform channels named `hux/*`; each needs a manual check on new iOS and Android releases |
| On-device AI and sensors | ML Kit pose and text recognition, MediaPipe face mesh, camera, GPS (geolocator), text-to-speech | Nothing recorded or sent; camera frames stay in memory |
| Backend | Supabase: Auth, Postgres with row-level security, Edge Functions in Deno | Functions: coach-chat, coach-report, analyze-meal, doc-read, air-heat, delete-account, oura-auth, whoop-auth. Migrations in `supabase/migrations` (latest: Circles) |
| Secrets | Supabase secrets (AI keys, Oura and WHOOP client secrets, Open-Meteo key); `supabase/.env.cli` locally for the CLI | Never in the app, git or chat |
| Partner data | Oura API v2 and WHOOP API v2, called from the phone; tokens in the phone’s secure storage | The server only swaps sign-in codes; it stores no tokens |
| Outside services | Open-Meteo weather and air (through the air-heat function in release builds) | Commercial key needed for paid use |
| Home-screen widget | Android `HuxWidgetProvider`; iOS widget extension still to be added as an Xcode target | Shows Charge and today’s session only |
| Releases | Built and uploaded by hand from the Mac | No CI, crash reporting or release automation found in this session’s work |

The repo could not be re-checked while writing (the Mac was offline), so the last row reflects what this project’s sessions have shown, not a fresh scan.

## Gaps in the current setup

The biggest risk after launch is not the code; it is that builds, tests and releases depend on one Mac and one person.

| # | Gap | Risk | Fix (section) |
| --- | --- | --- | --- |
| 1 | Tests and analyze run by hand | A broken build reaches testers or the store | CI on every pull request (CI/CD) |
| 2 | Store builds made on one Mac | Lost signing keys or a dead laptop stops releases | Signing in CI secrets, keystore backed up (CI/CD, Security) |
| 3 | No crash or error reporting | Crashes are found only through store reviews | Crash reporting with health data scrubbed (Monitoring) |
| 4 | Supabase migrations and functions deployed from a laptop | A migration out of step with the app | Deploy from CI after review (CI/CD) |
| 5 | No written versioning or rollback plan | A bad release can’t be pulled back quickly | Release trains, staged rollout, kill switches (Versioning, Store releases) |
| 6 | Store deadlines tracked by memory | Play blocks updates after the target-API deadline | Maintenance calendar |
| 7 | Open review items: Gita verses, danger table, accuracy tests | Unchecked content shipped | Release checklist gates (First 30 days) |

## CI/CD on the current stack

Every change goes through the same gates, and the Mac stops being the only place a release can be built.

*Diagram: Every release passes CI, testers and a staged rollout (release pipeline · 8 steps, 1 decision, backend alongside)*

Pull request · from a branch\
CI checks · analyze and tests\
Green?\
Merge to main · version tagged\
Internal testers · TestFlight, Play internal\
Beta testers · external, closed track\
Staged release · store rollout by %\
Watch 48 hours · halt or hotfix\
Backend: Supabase migrations and Edge Functions · deployed by CI from the same merge, before the app version that needs them\
yes\
no: fix and push again

A red check sends the change back to its author; only a green, tested build reaches testers, then users a few percent at a time.

**Tooling (adds to the setup, changes nothing in the app):**

- **GitHub Actions** for the checks, if the repo lives on GitHub. Linux runners for `flutter analyze`, `flutter test` and the Android build; a macOS runner for the iOS build. Cache the Flutter SDK and pub packages.
- **fastlane** (or Codemagic, if you’d rather not maintain Mac runners) to sign builds and upload them to TestFlight and the Play internal track.
- **Supabase CLI in CI** to run `supabase db push` and `supabase functions deploy` from `main`, with `SUPABASE_ACCESS_TOKEN` and the database password as CI secrets instead of `supabase/.env.cli` on a laptop.

**What runs when:**

| Trigger | Runs | Blocks merge if it fails |
| --- | --- | --- |
| Every pull request | `flutter analyze`, `flutter test`, Android debug build, `deno check` on Edge Functions, a check that no `.env` file or secret is in the diff | Yes |
| Merge to `main` | Same, plus signed Android App Bundle and iOS archive; uploads to Play internal and TestFlight internal | n/a |
| Merge touching `supabase/` | `supabase db push` and `supabase functions deploy` for changed functions | n/a |
| Nightly | Full tests on the latest Flutter stable in a side job, to catch upgrades early | No (warns) |

**Rules that keep the pipeline honest:**

- Release builds use `.env` values from CI secrets; the job fails if `HUX_DEMO_SEED` or `HUX_ASK_RECORDS` is set, or if `HUX_SOURCE=mock`.
- A database migration ships before the app version that needs it, and only adds (new tables, new columns with defaults). Removing a column waits until no supported app version reads it.
- Edge Functions stay backward-compatible with the oldest app version still allowed (see Versioning).

## Versioning, branches and release trains

One version number for both stores, a release every two weeks, and hotfixes outside that rhythm only for real breakage.

**Version numbers** (Flutter `version: X.Y.Z+N` in `pubspec.yaml`):

| Part | Changes when | Example |
| --- | --- | --- |
| X (major) | A redesign or a change people must relearn | 2.0.0 |
| Y (minor) | New features (a plan, a partner connection) | 1.4.0 |
| Z (patch) | Fixes only, including hotfixes | 1.4.1 |
| N (build) | Every upload to either store, always up, never reused | +57 |

The same X.Y.Z ships to both stores. The build number is set by CI, so two builds can never share one.

**Branches:**

- `main` is always releasable; every change arrives by pull request.
- Short feature branches (days, not weeks). Unfinished features merge behind a `--dart-define` flag that is off in release builds, the same way `HUX_ASK_RECORDS` works today.
- A tag `v1.4.0` marks each store release. A hotfix branches from that tag, gets the fix and a patch number, and is merged back into `main`.

**Release train:**

| Day | Step |
| --- | --- |
| Monday, week 1 | Cut the release: tag, upload to internal testers |
| Wednesday, week 1 | Beta testers (TestFlight external, Play closed track) |
| Monday, week 2 | Submit for review; start the staged rollout when approved |
| Week 2 to 3 | Rollout runs while the next release is built |

**Old versions:** keep a `min_supported_version` value in Supabase that the app reads at start. Raise it only when a backend change or a security fix requires it; the app then asks the user to update. Edge Functions keep working for every version at or above it.

## Google Play and App Store releases

Both stores let a release reach a few users first; HUX should always use that, and keep the store forms in step with every new permission.

**Rollout plan per release:**

| Store | How | HUX’s steps |
| --- | --- | --- |
| Google Play | Staged rollout on the production track, by percentage; can be halted | 5% for 2 days, then 20%, 50%, 100%; halt if crash-free users drop or a serious bug appears |
| App Store | Phased release over 7 days: 1%, 2%, 5%, 10%, 20%, 50%, 100%; pause for up to 30 days in total; anyone can still update by hand | Turn phased release on for every update; pause on the same signals |

**Rules that apply now:**

| Rule | Store | What HUX must do |
| --- | --- | --- |
| New apps and updates must target Android 16 (API level 36) since 31 August 2026 | Play | Keep `targetSdk` at 36 or higher; check each August for the next level |
| Uploads must be built with Xcode 26 or later, with the iOS 26 SDK, since 28 April 2026 | App Store | Keep the Mac and CI runner on Xcode 26 or later |
| Health apps declaration on the App content page, for every app | Play | Keep it matching HUX’s features (sleep, activity, nutrition, cycle) |
| Health Connect: each data type declared with a use case; re-file when data types change | Play | Re-file before shipping a release that reads a new data type |
| Data safety (Play) and App Privacy labels (Apple) | Both | Update before release whenever data use changes |

**Store forms already out of date:** GPS run distance, calendar busy times, the WHOOP and Oura connections and the camera rep counter were all added recently. Check the Data safety form, the App Privacy labels, and the iOS permission texts against them before the next release, and publish the updated privacy policy at hux.co.in/privacy, which the Health Connect review and WHOOP sign-in both link to.

**Hotfix path:** branch from the release tag, fix, run CI, upload, then ask for expedited review in App Store Connect if users are blocked. On Play, halt the bad rollout first, then roll out the fix. A store build can’t be rolled back, so the real undo is a fixed build plus the kill switches in Monitoring.

## Monitoring without health data

HUX should know within an hour when the app crashes or a server function fails, without any health number, record or note ever leaving the phone for monitoring.

| What to watch | Tool (fits the current stack) | Alert when |
| --- | --- | --- |
| App crashes and errors | Sentry for Flutter, or Firebase Crashlytics | A new crash type, or crash-free users below 99.5% on the newest version |
| Store health | Play Console Android vitals; App Store Connect crashes and metrics | Either store flags the app; weekly look |
| Edge Functions | Supabase function logs and invocation metrics | Error rate above 2% in an hour, or oura-auth, whoop-auth or air-heat failing |
| AI cost and abuse | The `ai_usage` table and daily limits already in place | Daily spend above budget; `AI_PAUSED=true` stops every AI feature at once |
| Database | Supabase dashboard: connections, slow queries, storage | Weekly look; alert at 80% of plan limits |
| Outside services | Open-Meteo, Oura and WHOOP status pages; the WHOOP and Oura status lines the app already records | Partner API errors on more than a few users |

**Health data rules for monitoring (in code, not just policy):**

- Crash reports carry the stack trace, app version, phone model and OS only. Turn off default personal data and screenshots; strip breadcrumbs of text and values in a `beforeSend` hook.
- No user ID; at most a random install ID, so one person’s crashes can be grouped.
- Never log Charge, sleep, heart, HRV, cycle, records, medicines, Face check, meals, calendar times or GPS points, in the app or in Edge Function logs. Add a CI check that fails on `print` or `debugPrint` of known health field names.
- Monitoring is opt-out in Settings, and named in the privacy policy.

**Kill switches** (one small Supabase table the app reads at start): turn off Circles, the WHOOP or Oura sync, camera reps, or a new feature remotely, without a store release. The AI switch already exists.
