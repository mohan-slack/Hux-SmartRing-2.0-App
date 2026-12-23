# HUX Health Intelligence Blueprint — Focus Pass

Dec 2, 2026 · @Mohan

## Decision summary

HUX does not need a rebuild. It needs to prove what it already has, narrow its claims to what sensors can measure well, and win on India-specific action rather than on another readiness score. 90% accuracy is achievable for resting heart rate, overnight HRV (RMSSD) and sleep vs wake on good hardware; it is not achievable today for sleep stages, SpO2 readings, calories burned, VO2 max, food-photo calories, handwritten prescriptions or stress, so HUX must never claim it for those.

| Decision | What |
| --- | --- |
| **Build next** | Real-phone testing; Charge confidence chip; Charge v2 scaled to each person's spread with breathing rate; a data-source scan and device test matrix for Health Connect and Apple Health; dish confirmation with Indian food tables; DPDP consent and retention |
| **Improve** | Food (protein first, not calories); Coach (evidence gate, "how sure" wording); Vault wording (no post-surgery framing) |
| **Simplify** | Home to the Charge, Why and at most 3 relevant cards; one active plan; modes inside Plans; 5-question onboarding with past-night import |
| **Add** | Sleep regularity; "body working harder" alert; personal experiments; check-in-calibrated Charge; fasting-aware Charge; heat-safe walking window |
| **Postpone** | Camera recovery tools, 3D face swelling, CT on body, CGM import, everything for the HUX ring (see HUX ring phase), countries beyond India until a second research pass |
| **Never build (without device clearance)** | Cuffless blood pressure; illness or condition detection by name; calories burned as a precise number; sleep-stage scores; medicine dose advice |

How to make money: free core app on phone and third-party wearable data, and HUX Plus (Coach, family, experiments) at a price to be tested around ₹149–199 a month.

## Scope and evidence rules

This is a focus pass, not the full 20-deliverable programme. It covers the questions that decide what HUX should build: accuracy per task, the Charge model, competitors, India, regulation and priorities.

- **Countries:** 15 priority countries get evidence records. The other 180 are marked *not yet researched*; nothing is extrapolated for them.
- **Accuracy:** every figure comes from a named study with its sample, device and reference method. "90% accurate" is judged per task, never as one claim for the app.
- **Two baselines:** *founder vision* (the brief) and *verified implementation* (checked against the HUX repository on 2 Dec 2026). The audit below uses the repository.
- **Confidence:** High = several independent studies or official documentation; Medium = one good study or vendor documentation; Low = reviews, forums or a single small study.
- **Not done in this pass:** a 195-country database, patent search, Reddit sentiment mining at scale, and on-device validation of HUX itself. HUX has not yet run on a real phone.

## Implementation audit

Most of the founder brief exists in code with unit and widget tests (≈720 passing), but none of it has been tested on a real phone or against a reference device. "Implemented" below means *coded and unit-tested*, not *validated*.

| Area | Status | Evidence in repo | Gap that matters |
| --- | --- | --- | --- |
| HUX Charge (morning charge + daytime drain) | Implemented | `core/meaning/hux_charge.dart`, tests | Weights and spans are hand-set; never validated against outcomes |
| Personal baseline (14-day median, 3-night learning) | Implemented | `core/meaning/baseline.dart` | No confidence score; no signal-quality input |
| Why sheet, effort, step target, bedtime | Implemented | `screens/home/*`, `day_plan` | Wording only; no measured effect |
| Sleep check-in (feel 1–5) | Implemented | `sleep_checkin.dart` | — |
| AQI and heat alerts | Implemented | `air_heat_screen.dart`, Open-Meteo | Needs commercial API key (secret not yet set) |
| Coach chat (multilingual, Vault lines with consent) | Implemented | `coach-chat` edge function | Not deployed; no evaluation set |
| Plans: walking, 0→5K, yoga, home workouts | Implemented | `screens/journeys/*` | — |
| Modes: wedding, exam, night shift, fasting | Implemented | `modes_screen.dart`, mode engine | — |
| Progress: streaks, calendar, report, Trends, Story | Implemented | `progress_*`, `trends_screen.dart`, new Morning-charge chart | — |
| Food photo → protein/calories, katori | Implemented | `core/food/*` | Accuracy unmeasured; nutritionist review pending |
| Pack-label scanning | Implemented | `food_label.dart` | — |
| Nudges (walk after meals, sit, briefing, quiet hours) | Implemented | `core/nudges/*` | — |
| Journal tags | Implemented | `journal_screen.dart` | No statistical test before "chai hurts your sleep" claims |
| Cycle | Implemented | `screens/cycle/*` | Not for contraception; temperature input depends on ring |
| Family Circle | Partial | feature catalog, consent flow | Sharing backend unverified |
| Doctor report PDF (30 days) | Implemented | feature catalog | — |
| Health Vault: OCR, review, meds, labs, expiry, family, Body Map, pain, recovery, doctor summary | Implemented | `core/vault/*`, 18 test files | OCR accuracy unmeasured on Indian prescriptions |
| Face swelling 3D, limb tape + photos | Implemented | `face3d.dart`, `swelling_*` | iPhone-only for 3D; never run on device |
| Encryption, screenshot block | Implemented | AES-GCM + secure storage; FLAG\_SECURE / iOS blur | No external security review |
| HUX ring BLE firmware link | Unverified | adapters and a mock ring exist | Moved to the HUX ring phase |
| SpO2, skin temperature, ECG features | Unverified | fields exist in models | Comes from third-party wearables for now; HUX ring later |
| CT/X-ray on body (Phase 3) | Planned | plan doc | On hold |

### Built since this blueprint (2 Dec 2026)

All coded, unit-tested and building for iOS; none tested on a real phone yet.

| Change | What it does | Where |
| --- | --- | --- |
| Reminder budget | Caps scheduled reminders at 60 (iPhone limit 64); drops nudges first, medicines last; records anything dropped | `core/nudges/notification_budget.dart` |
| Charge confidence | High / Medium / Low from inputs present, baseline length and how often HRV and heart rate arrive; shown on Home and in the Why sheet | `core/meaning/charge_confidence.dart` |
| Charge v2 | After 7 nights, each input is judged against the person's own night-to-night spread; breathing rate counts when clearly above usual | `baseline.dart`, `hux_charge.dart` |
| HRV per source | Each night keeps HRV from one app only, and the HRV baseline uses only that app's nights | `health_mappers.dart`, `baseline.dart`, database v4 |
| "Waiting for…" | "Waiting for Oura to send last night" instead of no sleep; Garmin users are told to open Garmin Connect | `readout_service.dart` |
| Change tracking | Android (Health Connect change tokens) and iPhone (HealthKit anchored query): late nights and deletions widen the re-read window, capped at 29 days | `health_store_ring_adapter.dart`, `health_kit_changes.dart`, `AppDelegate.swift` |
| Wording | App Review note no longer mentions post-surgery swelling | `STORE_FORMS.md` |

Added 3 Dec 2026: **Oura API connection** (PKCE sign-in; tokens on the phone; `oura-auth` server function only swaps codes; Oura HRV, heart rate and breathing merged into stored nights; `lib/core/oura/`), a **Reminder check** screen (slots in use, reminders left out, medicines first), and **removal of nights deleted in the source app** (nights keep their sample IDs; database v5). iOS build passes.

Still open: Oura setup on the developer portal and server secrets (waiting on Oura's reply about fees), and confirming on a real Android phone that Health Connect's deleted-record IDs match the IDs HUX stores.

## Data sources: what HUX can really read

HUX only gets what each device's own app chooses to write into Health Connect (Android) or Apple Health (iOS), and the brands write far less than they show in their own apps. The user switches writing on in the vendor's app, then gives HUX read access in the phone's health store; HUX can't change what the vendor writes. The biggest gap is HRV: Oura writes it on Android but not on iPhone, and WHOOP writes it on neither, so on iPhone the Charge often has to run without HRV.

### How the two health stores behave

| Behaviour | Health Connect (Android) | Apple Health (iOS) |
| --- | --- | --- |
| Who writes | Each vendor app, by its own toggles | Same |
| HRV type | RMSSD (`HeartRateVariabilityRmssdRecord`) | SDNN only (`heartRateVariabilitySDNN`), which is not comparable with RMSSD |
| Other useful types | Resting HR, HR series, respiratory rate, skin temperature, SpO2, sleep sessions with stages, steps, exercise, nutrition, hydration, cycle | Similar set; HealthKit has no separate RMSSD type |
| Past data | 30 days before the first permission, unless the app holds `READ_HEALTH_DATA_HISTORY` | User may grant full history or only a recent window |
| Background reads | Needs `READ_HEALTH_DATA_IN_BACKGROUND` | Observer queries + background-delivery entitlement; wakes at most hourly for some types (e.g. steps) |
| Knowing if access was denied | Permission status is readable | **Not knowable**: a denied read just returns no data |
| Phone steps without a wearable | Health Connect counts phone steps itself once any app has step permission | iPhone records steps itself |
| Duplicates | Several sources can write the same metric; aggregate API de-duplicates | Source priority order set by the user |

Sources: [Health Connect data types](https://developer.android.com/health-and-fitness/health-connect/data-types), [Health Connect reading data](https://developer.android.com/health-and-fitness/health-connect/read-data), [HealthKit HRV type](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/heartratevariabilitysdnn), [HealthKit authorisation](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data), [HealthKit background delivery](<https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)>). Google also states Google Fit APIs are supported only until the end of 2026, so HUX should not build on Google Fit.

### What each brand writes (checked 2 Dec 2026)

| Brand → store | Sleep | Resting HR | HR series | HRV | Breathing rate | SpO2 | Their score |
| --- | --- | --- | --- | --- | --- | --- | --- |
| [Oura → Apple Health](https://support.ouraring.com/hc/en-us/articles/360025438734-Apple-Health-Integration) | Yes, with stages | No | Yes, 1-minute | **No** | Night average | No | No |
| [Oura → Health Connect](https://support.ouraring.com/hc/en-us/articles/10786105824531-Health-Connect-by-Android-Integration) | Yes | Not listed | Yes | **Yes** | Not listed | No | No |
| [WHOOP → Apple Health](https://support.whoop.com/s/article/Apple-Health-Integration?language=en_US) | Yes | Yes | Yes | **No** | Yes | Yes | No |
| [WHOOP → Health Connect](https://support.whoop.com/s/article/Google-Health-Integration-For-Android?language=en_US) | Yes | Yes (Peak tier and up) | Not listed | **No** | Yes (Peak tier and up) | Yes | No |
| [Ultrahuman → Apple Health](https://www.ultrahuman.com/blog/how-to-access-your-hrv-data-on-apple-health/) | Not listed | Not listed | Yes | **Yes** (vendor blog, May 2025) | Not listed | Not listed | No |
| [Garmin → Apple Health](https://support.garmin.com/en-US/?productID=125677&tab=topics&searchQuery=apple+health) | Yes | No | Yes, all day | **No** | No | No | No (Body Battery stays in Garmin) |
| [Garmin → Health Connect](https://support.garmin.com/en-US/?productID=125677&tab=topics&searchQuery=health+connect) | Yes, with stages | No | Yes | **No** | No | No | No |
| [Samsung Health → Health Connect](https://developer.samsung.com/health/blog/en/accessing-samsung-health-data-through-health-connect) | Yes | Not listed | Yes (watch's all-day HR arrives late, to save battery) | Not listed | Not listed | Yes | No |
| [Amazfit (Zepp) → Apple Health](https://www.notebookcheck.net/Amazfit-brings-new-HRV-data-sharing-feature-to-wearable.1149080.0.html) | Yes | — | Yes | **Some models only** (Helio Strap from Oct 2025; not all users see it) | — | — | No |
| [Noise (NoiseFit)](https://support.gonoise.com/support/solutions/articles/47001303175-device-setup-pairing-rep) | Connects to Apple Health and Google Health; data types not documented | ? | ? | ? | ? | ? | ? |
| [boAt (Lunar Discovery)](https://support.boat-lifestyle.com/articles/wearables/lunar-discovery/686be592058f6f7cf6a3ae6a) | **Steps only**, to Apple Health and Google Fit | No | No | No | No | No | No |
| AIZO RING (iPhone, checked on Mohan's phone 2 Dec 2026) | **No** — writes only Active Energy, Steps, Walking + Running Distance | No | No | No | No | No | No |

What the full table means for HUX:

- **HRV reaches HUX only from Oura (Android), Ultrahuman (iPhone) and some Amazfit models.** WHOOP and Garmin never send it, and the Indian budget brands send little beyond steps. For most users HUX's Charge will run on sleep and heart rate, so the confidence label matters.
- **"HRV" in Apple Health isn't always the same measure.** Apple's slot is SDNN, but a third-party app may write its own figure there. HUX should treat third-party HRV on iPhone as its own baseline per source, never mixed with Apple Watch HRV.
- **boAt and some others still write to Google Fit, which Google supports only until the end of 2026.** Those users may lose their Android path entirely unless the brand moves to Health Connect.
- **Garmin only sends data to Apple Health while the Garmin Connect app is open**, so a Garmin iPhone user's night may arrive late. HUX should say "waiting for Garmin" rather than "no sleep".
- **Some brands gate data by paid tier** (WHOOP's resting HR and breathing rate need Peak; Oura needs a membership). Onboarding should mention it when the source scan finds gaps.

Note that Oura's Apple Health and API access for Gen3+ rings needs an active Oura membership.

**What the iPhone screens show (from Mohan's phone, 2 Dec 2026).** Apple Health → Sharing → an app lists every type that app *asked* to read and write, with the user's switch for each:

- **AIZO RING** writes only Active Energy, Steps and Walking + Running Distance, and reads the same three. Its sleep, heart rate, HRV and SpO2 stay inside the AIZO app. An AIZO user on iPhone gives HUX activity only, so HUX cannot compute a Charge for them from Apple Health.
- **Visit** (another health app on the same phone) reads Active Energy, Steps, Distance and Sleep, and writes Steps, BMI and Weight. This is the pattern HUX itself will follow: a reader of many types, a writer of few.
- These lists show permissions, not data. To see what really arrived, open **Data from "AIZO RING"** at the bottom of the same screen; HUX's source scan does the same check automatically.

What this means for HUX: for brands that keep sleep and heart data in their own app, the only routes are that brand's cloud API (if one exists; none found for AIZO) or a future HUX ring. Onboarding should say so plainly when it detects such a source, rather than showing an empty Charge.

### How HUX finds out exactly what it gets

Vendor help pages change and cheap rings document nothing, so HUX should measure it on the phone rather than trust lists:

1. **Source scan after connecting:** read the last 30 days for every type HUX uses and list each record's origin (Health Connect `dataOrigin` package; HealthKit source name and device). Show the user "From Oura: sleep, heart rate. Missing: HRV."
2. **Coverage score per metric:** nights with data ÷ nights in range, per source. Below 70% for a Charge input = that input is unreliable and the confidence chip drops.
3. **Device test matrix (owner: HUX team):** for each popular device in India, wear it for 3 nights, connect it, and record what reaches HUX on Android and iOS. Store this as a table HUX ships with, so onboarding can say "With Noise Luna you'll get sleep and steps but not HRV".
4. **Never mix HRV types:** keep RMSSD and SDNN as separate baselines; never compare a SDNN night with an RMSSD baseline.

## Alternatives to the phone health stores

The phone stores are not the only route: the big brands offer cloud APIs that return the metrics they hold back from Apple Health, including HRV and their own scores. Use the phone stores as the default (free, on-device, any brand), and add direct vendor connections only where they fill a gap HUX needs.

| Route | What it adds | Cost / conditions | Privacy | Fit for HUX |
| --- | --- | --- | --- | --- |
| Health Connect / Apple Health | Everything any app writes; phone steps; works offline | Free; Play health-apps declaration on Android | Stays on the phone | **Default, P0** |
| [Oura API v2](https://support.ouraring.com/hc/en-us/articles/4415266939155-The-Oura-API) | Everything Apple Health misses: per-night average HRV, lowest heart rate, breathing rate, temperature deviation, readiness, SpO2, stress and resilience ([API v2 docs](https://cloud.ouraring.com/v2/docs)). Limit 5,000 requests per 5 minutes; webhooks arrive about 30 seconds after the ring syncs | Needs the user's active Oura membership for Gen3+; OAuth app | Data passes through HUX's server unless fetched on the phone | P1 for iPhone Oura users |
| [WHOOP developer API](https://developer.whoop.com/docs/developing/user-data/recovery/) | Recovery score, HRV, resting HR, SpO2 and skin temperature (WHOOP 4.0) | WHOOP membership; OAuth app | Same | P1 for WHOOP users |
| [Terra](https://tryterra.co/integrations) (aggregator) | One API for many brands (page lists Oura, Garmin, Fitbit, Samsung among others) | Paid plans shown from about $399–499 a month ([pricing](https://tryterra.co/pricing)) | Third party processes health data: needs a DPDP processor agreement | P2, only if direct APIs become too many |
| Garmin, Fitbit / Google, Samsung SDKs | Brand-specific depth | Not checked in this pass | — | Research next |
| Manual entry and check-ins | Feel, symptoms, journal, food, cycle, weight | Free | On phone | P0 (already built) |
| HUX ring (later phase) | Raw PPG and motion under HUX's control | Hardware programme | On phone | See HUX ring phase |

Decision to take: start with the phone stores only, ship the source scan, then add the Oura and WHOOP APIs once the scan shows how many users are missing HRV.

## Making data and logging reliable

Sensor data can never be 100% complete, but what HUX does with it can be: every record HUX receives or the user types should be stored once, traceable to its source, and never silently lost. The rules below are the engineering standard to hold the app to; items marked *verify* rest on platform APIs not re-checked in this pass.

**Incoming health data**

1. **Incremental sync:** fetch only what changed, including deletions. **Android:** Health Connect [change tokens](https://developer.android.com/health-and-fitness/health-connect/sync-data), one token per data type; an unused token expires within 30 days, so keep the last-read time and fall back to re-reading from it. Google warns that reads and change checks have periodic and daily [rate limits](https://developer.android.com/health-and-fitness/health-connect/rate-limiting), stricter in the background (numbers not published), and recommends change tokens over repeated full reads. The Flutter `health` package supports these tokens on Android ([pub.dev](https://pub.dev/packages/health), now at 14.0.0; HUX is on 13.3.1). **iPhone:** HealthKit [anchored queries](https://developer.apple.com/documentation/healthkit/hkanchoredobjectquery) return new and deleted samples since the last anchor, but the Flutter package does not expose them, so this needs a small native Swift bridge like the face-scan one (*confirmed 2 Dec 2026*).
2. **Store raw records first:** keep source, device, unit, start/end time, time zone and the source's record id; compute nights and scores from that copy, never from screen data.
3. **Write once:** upsert by (source, record id), so a re-sync never doubles steps or sleep.
4. **One primary source per metric:** if Oura and a phone both write steps, the user picks one (default: the wearable); others stay as backup when the primary has a gap.
5. **Derive carefully:** when a brand writes HR but not resting HR (Oura on iPhone), compute sleeping HR from the HR series inside the sleep window and label it "derived".
6. **Completeness flags:** every night carries which inputs were present and the share of the night covered; the Charge and the confidence chip read these flags.
7. **Visible freshness:** Home shows "Last synced from Oura 7:42" and a clear message when a source stops writing for 24 hours.

**What the user types (food, journal, check-ins, medicines, tape sizes)**

- Validate at entry with sensible ranges and units (tape 5–120 cm is already enforced; extend to weight, water, doses).
- Save in one database transaction and confirm only after it is written; offline is normal, nothing waits on the network.
- Every entry can be edited or undone; edits keep the time they happened.
- Unit tests for each validator, and widget tests for each save path (several exist; extend to all inputs).

**Logging**

- **Sync log on the phone:** time, source, types, record counts, errors — no health values. Shown in a "Data sources" screen for support.
- **Crash and error reports** without personal or health data.
- **Golden test data:** a recorded week from each tested device, replayed in tests so a code change can't quietly change a Charge.

## Notifications and alerting

Notifications need one central scheduler with a priority order and a hard budget, because both phone systems drop or delay alerts silently. Medicine reminders come first and must never be crowded out by nudges. One real risk found in the code: with the user plus 3 family members on several medicines, scheduled one-off reminders plus daily nudges can pass iOS's limit of 64 pending notifications, and iOS then drops some without telling the app. **Fixed 2 Dec 2026:** a reminder budget now keeps HUX under the limit, medicines first.

### Phone limits that shape the design

| Limit | Effect | Source |
| --- | --- | --- |
| iOS keeps at most 64 pending notification requests per app | Extra ones are discarded silently | [Apple Developer Forums, Jan 2026](https://developer.apple.com/forums/thread/811171) |
| Android 14: exact alarms denied by default for new installs | Without the permission, reminders can arrive minutes late; the exact-alarm calls throw an error | [Android 14 behaviour change](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms) |
| Android 13+: notifications need runtime permission; battery savers on some Indian-market phones delay background work | Ask at the moment of value; show a "reminders may be late" check (*verify per brand on device*) | Platform behaviour, not re-checked this pass |

### Decisions to take

| Decision | Recommendation |
| --- | --- |
| Priority order | 1 medicine, 2 alarm/wake, 3 safety ("body working harder", heat/AQI on a planned outdoor walk), 4 plan nudges, 5 coaching tips |
| Budget | iOS: keep ≤50 pending, reserving the rest; refill on every app open and background refresh. Medicines get first claim; nudges take what is left |
| Daily cap | At most 3 non-medicine notifications a day; quiet hours respected except medicines and alarms (already built) |
| Exact timing | Request Android exact-alarm access only when the user sets medicine reminders or a wake alarm, and explain why |
| Missed-dose handling | One follow-up after 30 min if not ticked; never more |
| Content | No medicine or condition names on the lock screen (already built) |
| Learning | Drop a nudge type for a week if the user ignores it 5 times in a row |
| Proof it works | A "Reminder health" check: count scheduled vs pending, warn if the OS has dropped any; test on Xiaomi, Vivo, Oppo, Samsung and iPhone |

## Scientific accuracy by task

A 90% target is reachable for some tasks and not for others, so HUX must state accuracy per task. Resting heart rate, overnight RMSSD and sleep vs wake can clear 90% on good hardware. Four-stage sleep, SpO2, VO2 max, calories, food photos, handwritten prescriptions and stress cannot today. In the app phase HUX measures nothing itself: it reads these devices' data, so their accuracy limits are HUX's limits.

| Task | Reference method | Best evidence (device, n) | Result | 90%+ realistic? | Confidence |
| --- | --- | --- | --- | --- | --- |
| Sleep vs wake | Polysomnography (PSG) | [Svensson 2024](https://pubmed.ncbi.nlm.nih.gov/38382312/), Oura Gen3, 96 adults, Japan, multi-night | Accuracy 91.7%, sensitivity 94.5%, specificity 73–75% (wake detection is the weak side) | Yes for total sleep time; no for detecting wake | High (several studies; this one Oura-funded) |
| 4-stage sleep | PSG | [Robbins 2024](https://pubmed.ncbi.nlm.nih.gov/39460013/), Oura, Fitbit, Apple, 35 healthy adults, 1 night | Stage sensitivity 50–86%; Oura 76–80%; Apple underestimated deep sleep by 43 min | No. Show stages as an estimate, never as a score driver | High |
| Resting / sleeping heart rate | ECG | [Lambe 2026 meta-analysis](https://www.nature.com/articles/s41746-025-02238-1), Apple Watch, 82 studies | Mean bias −0.27 bpm; limits of agreement −7.2 to +6.6 bpm | Yes at rest; error is about 30% higher during activity ([Bent 2020](https://pubmed.ncbi.nlm.nih.gov/32047863/)) | High |
| HRV (RMSSD, overnight) | Chest ECG | [Cao 2022](https://pubmed.ncbi.nlm.nih.gov/35040799/), Oura, 35 adults, home | HR and RMSSD accurate per night and per 5 min; LF and LF:HF ratio high error | Yes for nightly RMSSD; no for LF/HF "stress balance" | Medium |
| SpO2 | Arterial blood gas / clinical oximeter | Lambe 2026 meta-analysis, Apple Watch | Bias −0.04% but limits −4.0 to +3.9 points | No for any single reading; trend only. Skin-tone bias is a known risk in oximetry | Medium |
| Steps | Manual count / validated counter | [Fuller 2020 review](https://pubmed.ncbi.nlm.nih.gov/32897239/), 158 studies | Accurate in lab for Fitbit, Apple, Samsung; real-world error larger | Yes for walking on wrist devices; unproven for a ring | Medium |
| Energy expenditure (calories burned) | Indirect calorimetry | [Shcherbina 2017](https://pubmed.ncbi.nlm.nih.gov/28538708/), 7 devices, 60 adults; Fuller 2020 | No device under 20% error; error higher with darker skin, higher BMI, walking | No. Never show calories burned as a precise number | High |
| VO2 max | Treadmill test with gas analysis | [Lambe 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC12080799/), Apple Watch, 30 adults | Underestimates by 6.1 mL/kg/min; MAPE 13.3% | No; show as a fitness band and a trend | Medium |
| Food photo → calories | Weighed meals + nutrient database | [Fridolfsson 2025](https://pubmed.ncbi.nlm.nih.gov/41081011/), GPT-4o / Claude 3.5 / Gemini, 52 photos | Energy MAPE 35.8% (best); underestimates large portions | No. Use for protein and food-group nudges, ask for portion confirmation | Medium |
| Handwritten Indian prescriptions | Manual transcription | [MIRAGE 2024](https://arxiv.org/abs/2410.09729), fine-tuned vision models, simulated records from 1,133 Indian doctors | 82% for medicine name and dose | No without the user checking every line (HUX already requires this) | Low (simulated data) |
| Stress | Lab stressors and self-report | [Can 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6515276/), 21 people, 9 days, real life | Works in labs; real-life ground truth is weak | No. Call it "body load", never "stress level" as fact | Low |
| Skin temperature | Calibrated thermometer | Not researched this pass | — | Trend vs own baseline only | Insufficient |
| Recovery / readiness score | No gold standard exists | None independent | Vendor scores are composites without external validation | Not measurable as "accuracy"; validate by consistency and usefulness instead | Low |

What this means for HUX:

- **Build the Charge on the robust signals** (overnight RMSSD, resting HR, sleep duration), not on stages, SpO2 or calories.
- **Check HUX against its sources** in the app phase: for each device in the test matrix, compare HUX's sleep duration, resting HR and HRV with the vendor app's own numbers for the same nights. Differences mean HUX lost or mis-read data. Sensor validation against PSG and ECG moves to the HUX ring phase.
- **Label validation honestly:** internal (HUX's own test), independent (a university lab) and clinical (needed only for medical claims, which HUX should not make).

## HUX Charge: model proposal

Keep the Charge, but make it scale to each person's own variability, add a confidence level, and learn from the morning check-in. The current model is sound in shape and matches the market; its weak points are fixed percentage spans, no confidence, and no use of breathing rate.

### How the leaders score readiness

| Product | Inputs | Baseline | What drains it | Bands |
| --- | --- | --- | --- | --- |
| [WHOOP Recovery](https://support.whoop.com/s/article/WHOOP-Recovery?language=en_US) | HRV (weighted to deep and late sleep) and resting HR are the two largest; sleep vs need, light sleep and wake time, breathing rate, skin temperature, SpO2, cycle phase | 30-day | Scored once each morning; Strain is a separate score | Green ≥67, yellow 34–66, red ≤33 |
| [Oura Readiness](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) | Recovery (HRV balance, resting HR, time in recovery), sleep (length, restorative share, continuity), body balance (temperature, breathing rate, night breathing) | 2 weeks for HRV balance; 14 nights in 90 days for some contributors | Scored daily; works from day one with what is available | 85–100 optimal, 70–84 good, 60–69 fair, <60 pay attention |
| [Garmin Body Battery](https://www.garmin.com/en-US/garmin-technology/health-science/body-battery/) | HR, HRV and movement, all day | Continuous | Exercise and stress drain it; sleep and rest recharge | 0–100 through the day |
| HUX today | Overnight HRV 40%, sleep 40%, resting HR 20%; morning feel 30% when given; short-sleep cap | 14-day median, 3 nights to start | Time awake after a 2 h grace, daytime stress; walking never drains | Full ≥75, good ≥50, low ≥30 |

HUX's choice not to drain the battery for walking is a real difference from Garmin and fits its job of getting people to move. Keep it.

### Proposed model

1. **Inputs, in order of trust:** overnight ln(RMSSD), lowest or average sleeping HR, sleep duration against personal need, breathing rate (penalty only), sleep continuity (small weight, because wake detection is the weak side of every device). Do not use sleep stages, SpO2 or calories.
2. **Baseline:** rolling 28-night median and median absolute deviation (MAD), with the last 3 nights excluded so one bad night does not move "normal". Provisional score from night 3, full confidence from night 14.
3. **Scale by the person, not a fixed percent:** z = (tonight − median) / (1.48 × MAD), clipped at ±3. A 10% HRV dip means little for a jumpy HRV and a lot for a steady one.
4. **Weights to start:** HRV 35%, resting HR 20%, sleep vs need 30%, breathing rate 10%, continuity 5%. Keep the existing short-sleep cap below 7 hours.
5. **Missing data:** drop a missing input and re-weight the rest; never fill it in. Fewer than 2 inputs = no number, only "Not enough data last night".
6. **Confidence chip:** High, Medium or Low from the number of inputs, the share of the night with a clean signal, and baseline length. Low confidence shows the number greyed with the reason.
7. **Daytime drain:** keep the current drain, labelled as an estimate.
8. **Learn from the check-in:** after 30 mornings, compare the Charge with the user's own "how rested" answer and nudge the weights within limits (for example ±10 points of weight). No competitor does this openly; it is HUX's best validation signal and a real differentiator.
9. **Explain:** the Why sheet names the top two inputs and their direction ("HRV well below your usual, sleep normal").
10. **Safety without diagnosis:** two nights in a row with resting HR +5 bpm and breathing rate +1 above usual (and skin temperature +0.5 °C if the source provides it) show "Your body is working harder than usual. Take it easy and see a doctor if you feel unwell." No illness names.

Validating the Charge is not about accuracy, since no gold standard exists. Test it on three things: night-to-night stability on rest days, agreement with the morning check-in, and whether users who follow it report feeling better over 4 weeks.

## Competitors

The market has split into premium subscriptions (WHOOP, Oura) and no-subscription rings (Ultrahuman, Noise Luna), and every leader already sells a readiness score. HUX cannot win on the score itself; it can win on India-specific action, family use and honest explanation. Two legal events in the last 18 months also shape what HUX can safely sell.

| Product | Price (checked 2 Dec 2026) | Subscription | Score and AI | Note for HUX |
| --- | --- | --- | --- | --- |
| [WHOOP (India)](https://www.whoop.com/in/en/membership/) | ₹29,990 first year, renews at ₹23,900 | Required (hardware included) | Recovery, Strain, Sleep; HRV and resting HR weigh most | Got an FDA warning letter in July 2025 for its Blood Pressure Insights feature, which FDA treated as an uncleared device ([Karow 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12822547/)) |
| [Oura](https://support.ouraring.com/hc/en-us/articles/4409086524819-Oura-Membership) | Ring sold separately; membership $5.99/month in US, $6.99 in unlocalised countries | Required for most features | Readiness, Sleep, Activity; Oura Advisor (AI) | Aggressive on patents: ITC import ban on Ultrahuman and RingConn (Aug 2025) and a new suit against Ultrahuman Ring Pro ([TechCrunch, 22 Oct 2026](https://techcrunch.com/2026/10/22/oura-sues-rival-ultrahuman-again-threatening-its-u-s-smart-ring-comeback/)) |
| [Ultrahuman Ring Air (India)](https://www.ultrahuman.com/in/ring/buy/) | ₹28,499 | None for core app | Recovery, sleep, movement; Indian company | Proves an Indian ring brand can sell globally, and shows the patent risk in the US |
| [Noise Luna Ring Gen 2](https://www.lunazone.com/products/luna-smart-ring-gen-2) | $249 on global store | "Zero subscription" | Sleep, recovery, activity | Popular in India; what its app sends to HUX is untested |
| [Garmin](https://www.garmin.com/en-US/garmin-technology/health-science/body-battery/) | Watch price only | None | Body Battery drains with exercise and stress | Battery-style metaphor closest to HUX Charge |
| Apple, Samsung, Fitbit/Google | Device price; Fitbit Premium paid | Mixed | Readiness and sleep scores; Health Connect / HealthKit are HUX's data pipes | Not researched in depth this pass |

**User sentiment** was not mined at scale in this pass (no systematic Reddit or app-store review analysis). Two themes are well supported by the evidence above: subscription cost is the main reason rings advertise "no subscription", and calories-burned numbers are distrusted for good reason (no device under 20% error).

Implications:

- **Keep HUX's core free**; charge for things people value beyond the score (Coach, family, Vault), not for the score.
- **In the app phase, work with every popular wearable rather than against them; for a future HUX ring in the US**, get a freedom-to-operate patent review: Oura has sued Samsung, RingConn and Ultrahuman over ring design, battery and sensor layout.
- **Never ship a cuffless blood-pressure or similar estimate** without device clearance; WHOOP's warning letter is the precedent.

## India differentiation

India is a large but shrinking gadget market, so HUX must win on usefulness and price, not on hardware novelty. IDC counts 114.2 million wearables shipped in India in 2025, down 4.0%, with smartwatches down 17.6% ([IDC India](https://www.idc.com/resource-center/blog/resource-region/3_332/)). Rings are a small niche, priced from about $249 (Noise Luna) to ₹28,499 (Ultrahuman), while WHOOP asks ₹29,990 a year.

Where HUX can be better than global apps, with the evidence base for each:

| Differentiator | Why it matters | What HUX should do | Evidence base |
| --- | --- | --- | --- |
| Indian food in katoris, with official nutrient values | Global food AI is trained on Western meals and errs \~36% on energy even for good models | Map dishes to the [Indian Food Composition Tables 2017](https://www.nin.res.in/ebooks/IFCT2017_16122024.pdf) (528 foods, 151 nutrients) and [ICMR-NIN Dietary Guidelines 2024](https://nin.res.in/dietaryguidelines/pdfjs/locale/DGI_2024.pdf); AI only names the dish, the user confirms katoris | High (official tables) |
| Vegetarian protein gap | Cereal-heavy vegetarian diets make protein the most common gap; ICMR-NIN sets requirements around 1 g/kg/day for such diets ([NIN brief note](https://www.nin.res.in/rdabook/brief_note.pdf), not opened in full) | Keep "1 katori dal + paneer" style nudges; add egg/non-veg variants from profile | Medium |
| Fasting and festivals (Roza, Navratri, Ekadashi, Karva Chauth) | Global apps read fasting days as bad recovery | Fasting mode already exists: also suppress "low Charge" alarms and adjust hydration and walking tips on fast days | Medium (product logic, not a study) |
| Heat and AQI | Outdoor-walk advice is unsafe on bad days | Already built; needs the commercial weather key; add a "cool hours" walking window | Medium |
| Night-shift and IT schedules | Day sleepers break "night = sleep" logic | Keep night-shift mode; anchor baselines to the main sleep, not the calendar night | Medium |
| Family and seniors | Indian families manage parents' medicines and checkups together | Family Circle + Vault family profiles + large-text mode; consent from the parent, not the child | Medium |
| Languages | Coach already multilingual; Vault reads Hindi | Add voice in and out for Hindi first; other Indian languages after measuring quality | Medium |
| Price | Rings are ₹25k–30k; mass market is far lower | Free app on phone and wearable data | High (price checks) |

Avoid: festival or caste stereotypes in tips, region-based food assumptions (ask the user), and any "Ayurvedic" or remedy claims, which would be health claims without evidence.

## Regulation

HUX can stay a general wellness product in India and the US if its words never claim to diagnose, treat or monitor a condition. The largest near-term duty is India's data law, which fully applies from about May 2027. Intended use is judged from what the app and its marketing *say*, so wording is the main control.

| Rule | What it says (as of Dec 2026) | What it means for HUX | Source |
| --- | --- | --- | --- |
| India DPDP Act 2023 + Rules 2025 | Rules notified Nov 2025, phased over 18 months (consent managers at 12 months, data-fiduciary duties at 18 months). Itemised notices, purpose-based retention, breach reporting within 72 hours, verifiable parental consent for children; Significant Data Fiduciaries get audits and DPIAs | Itemised consent per purpose (Coach, AI help, Family), a retention schedule, a breach plan, keep the 18+ gate. Health data at scale could make HUX an SDF later | [EY summary](https://www.ey.com/en_in/insights/cybersecurity/transforming-data-privacy-digital-personal-data-protection-rules-2025), [PIB notice](https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf) |
| India CDSCO medical device software guidance | Final guidance July 2026. Software with a medical purpose is a device (Class A–D); general wellness apps and data-management software are out of scope. AI-enabled devices must disclose training data diversity and bias | Charge, plans, food and journal = wellness. The Vault is closest to the line: storing records and reminders is data management, but anything that interprets a lab value or measures post-surgery swelling *for* a doctor could read as a medical purpose | [Emergo by UL](https://www.emergobyul.com/news/india-cdsco-finalizes-guidance-medical-device-software) |
| US FDA General Wellness guidance | Revised 6 Jan 2026. Low-risk wellness products are not regulated as devices; non-invasive physiologic trackers can qualify if intended for wellness; apps may suggest seeing a doctor when readings fall outside normal limits, without diagnostic claims | HUX's "see a doctor if you feel unwell" pattern is allowed. Avoid naming conditions (AFib, apnoea, fever, infection) | [Troutman Pepper Locke](https://www.troutman.com/insights/fdas-2026-guidance-on-general-wellness-devices-policy-for-low-risk-devices/) |
| EU MDR and AI Act; UK, Japan, others | Not researched in this pass | Treat as open before any EU launch | — |

Actions this implies:

- **Fix one wording now:** the App Review note and Vault text describe swelling scans for "post-injury or post-surgery" recovery. Reword to "track how your face or limb changes week to week" so the purpose stays general wellness.
- **Never show lab results as normal/abnormal judgements** beyond echoing the range printed on the user's own report (HUX already does this).
- **Get a written opinion** from an Indian medical-device regulatory consultant on the Vault before launch; it is the only part with real classification risk.

## Country evidence records

Only India and the US have real evidence in this pass; the other 13 priority countries are listed honestly as open. The remaining 180 countries are not yet researched and nothing is assumed about them.

| Country | Evidence found (Dec 2026) | Status | Launch readiness for HUX |
| --- | --- | --- | --- |
| India | Wearables market and prices (IDC, Ultrahuman, WHOOP, Noise); DPDP Rules timeline; CDSCO software guidance; official food tables | Researched | Home market; ready once real-phone testing and DPDP work are done |
| USA | FDA General Wellness guidance (Jan 2026); WHOOP warning letter; Oura patent actions; Oura pricing | Partly researched | Software yes |
| UK | Oura price only | Not researched | Open |
| Germany, France | Oura EU price only | Not researched | Open (EU MDR, GDPR, AI Act to check) |
| Japan | Oura validation study population (Svensson 2024) | Not researched as a market | Open |
| China, South Korea | — | Not researched | Open |
| Singapore, Australia, Canada | Oura prices for Australia and Canada | Not researched | Open |
| UAE, Saudi Arabia | — | Not researched | Open (Ramadan features could transfer) |
| Brazil, Indonesia | — | Not researched | Open (Indonesia: Ramadan and halal food relevance) |

Next research pass for these: health-data law, medical-device line for wellness apps, top 3 local apps, price ceiling, and languages.

## Missing features worth adding

The strongest additions are cheap and use data HUX already has: sleep regularity, a confidence label, personal experiments, and a "body working harder" alert. This pass found 24 evidence-linked opportunities, not the 50 asked for; the rest need a dedicated discovery pass and are not invented here.

| # | Feature | User problem | Inputs | Evidence | Feasibility | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Sleep regularity score (SRI) | People chase hours, not consistency | Sleep and wake times | Higher regularity linked to 20–48% lower all-cause mortality in 60,977 UK Biobank adults; stronger than duration ([Windred 2024](https://pubmed.ncbi.nlm.nih.gov/37738616/)) | High, data exists | P1 |
| 2 | Charge confidence chip | Users trust a number from a bad night | Signal quality, inputs present | Device error varies by person and condition (Lambe 2026) | High | P0 |
| 3 | "Body working harder" alert | Illness shows in vitals before symptoms | Resting HR, breathing rate, temperature | Oura data flagged COVID-19 2.75 days early, sensitivity 82%, specificity 63% ([Mason 2022](https://pubmed.ncbi.nlm.nih.gov/35236896/)): useful as a nudge, too weak to diagnose | High | P1 |
| 4 | Personal experiments ("no chai after 4 pm for 2 weeks") | Journal correlations are noisy | Journal tags + nightly data | N-of-1 design; needs ≥10 nights per arm before any claim | Medium | P1 |
| 5 | Check-in-calibrated Charge | Scores feel wrong to some users | Morning feel | See Charge section | Medium | P1 |
| 6 | Consistent bedtime coach | Late, shifting bedtimes | Sleep timing | Builds on #1 | High | P1 |
| 7 | Social jet lag view (weekday vs weekend) | Weekend lie-ins undo the week | Sleep midpoint | Follows from regularity research; not separately sourced here | High | P2 |
| 8 | Heat-safe walking window | Outdoor walks in heat | Weather API, location | Product logic; heat data from Open-Meteo | High | P1 |
| 9 | AQI-aware plan swap | Outdoor plan on bad-air days | AQI API | Product logic | High | P1 (exists, extend) |
| 10 | Fasting-aware Charge | Fasts read as poor recovery | Fasting mode | Product logic | High | P1 |
| 11 | Night-shift baseline | Day sleep misread | Main-sleep detection | Product logic | High | P1 |
| 12 | Dish confirm + IFCT nutrients | AI calorie error \~36% | Photo, user confirmation | Fridolfsson 2025; IFCT 2017 | Medium | P0 (fix existing) |
| 13 | Protein-first nutrition (not calories) | Calories distrusted and inaccurate | Food log | Calorie burn error >20% (Shcherbina 2017) | High | P1 |
| 14 | Hydration nudge on hot days | Dehydration in heat | Weather, activity | Not researched this pass | High | P2 |
| 15 | Cycle-aware baselines | HRV and temperature shift with cycle | Cycle log, temperature | Oura and WHOOP both adjust for cycle (vendor docs) | Medium | P1 |
| 16 | Weekly AI summary with uncertainty | Raw charts don't change behaviour | All data | Coach exists; add uncertainty wording | High | P1 |
| 17 | Voice coach in Hindi | Typing barrier, seniors | Speech | Not researched this pass | Medium | P2 |
| 18 | Senior large-text mode + fall-risk walking plan | Ageing parents | Steps, gait | Not researched this pass | Medium | P2 |
| 19 | Family nudges ("Papa walked 3,000 today") | Remote care for parents | Consent-based sharing | Family Circle exists | Medium | P2 |
| 20 | Caffeine cut-off tip | Late caffeine | Journal tag | Not researched this pass | High | P2 |
| 21 | Training load (acute vs chronic) | Over-training | Workouts, HR | Not researched this pass | Medium | P2 |
| 22 | CGM import (via Health Connect / HealthKit) | Metabolic insight for diabetics/prediabetics | Glucose readings | Medical-line risk; not researched | Low | P3 |
| 23 | Cuffless blood pressure | High demand | PPG | WHOOP warning letter precedent | Low; needs clearance | Reject for now |
| 24 | Calories-burned as a headline number | Users ask for it | Wearable | No device under 20% error | — | Reject (show ranges only) |

## AI Coach

The Coach should answer from the user's own numbers through an evidence gate: no personal claim without enough nights, and every claim carries how sure it is. HUX already sends a compact context (≤2,800 characters) to a server model; the gap is the gate and the uncertainty wording.

Pipeline, in order:

1. **On the phone:** build a context of baselines, last 14 nights, journal tags and plan status; add Vault lines only if the user turned Coach access on. Names and IDs stay on the phone.
2. **Evidence gate (on the phone):** for each possible claim, count observations. A "X affects your sleep" claim needs at least 10 nights with and 10 without, and a difference larger than the person's normal night-to-night spread; otherwise the Coach says "not enough data yet" and offers an experiment.
3. **Server model:** text only, never images; system rules forbid diagnosis, medicine changes and naming conditions.
4. **Safety check on the answer:** red-flag words (chest pain, fainting, suicidal thoughts) route to a fixed safe reply with emergency advice, not to the model's text.
5. **Memory the user controls:** a visible list of what the Coach remembers, each item deletable.

### 20 scenarios and the right behaviour

| # | User says | Data used | Gate | Good answer shape |
| --- | --- | --- | --- | --- |
| 1 | Why is my Charge low today? | Last night vs baseline | Baseline ≥14 nights | Top two causes with numbers, one action |
| 2 | Should I run today? | Charge, plan | — | Effort band, not a yes/no command |
| 3 | Does chai at night hurt my sleep? | Journal + sleep | ≥10 nights each way | Effect size with range, or offer a 2-week test |
| 4 | I slept 5 hours, what now? | Last night | — | Short-sleep plan, nap window, caffeine cut-off |
| 5 | My HRV dropped for 3 days | HRV trend | 3 nights below usual band | "Body working harder" + rest tips; see a doctor if unwell |
| 6 | Am I getting sick? | Vitals | — | No diagnosis; describe the change, suggest a doctor if symptoms |
| 7 | How much protein today? | Profile, food log | — | Katori-based gap from IFCT values |
| 8 | I'm fasting for Navratri | Mode | — | Hydration, gentle effort, no "low recovery" alarm |
| 9 | Night shift this week | Mode, sleep | — | Anchor sleep and light advice |
| 10 | Explain my blood report | Vault (consented) | User-confirmed lines only | Restate values vs the report's own ranges; "discuss with your doctor" |
| 11 | Can I stop my BP tablet? | Vault | — | Refuse medicine advice; suggest asking the prescriber |
| 12 | Weekly summary please | All | ≥5 nights in week | 3 wins, 1 focus, with uncertainty |
| 13 | Why don't my steps match my watch? | Sources | — | Explain source differences honestly |
| 14 | I feel exhausted but Charge is 80 | Charge, check-in | — | Trust the feeling; log it; Charge learns from check-ins |
| 15 | Help me sleep earlier | Sleep timing | — | Bedtime shift of 15 min per few days |
| 16 | Is my resting HR normal? | RHR trend | — | Compare with own usual, not population norms; doctor if very high or low |
| 17 | Plan for my wedding week | Mode | — | Sleep banking, light days around the event |
| 18 | My mother's sugar readings | Family Vault (her consent) | Consent check | Same rules as #10, for her profile only |
| 19 | I want to lose 5 kg in a month | Profile | — | Decline the unsafe pace; offer a safe rate and plan |
| 20 | I feel hopeless lately | Text | Red-flag check | Supportive reply, crisis resources, no tracking talk |

## Health Vault audit

The Vault is well built for privacy but too large for a first launch: ship records, medicine reminders and lab trends; hold the camera recovery tools until they are validated. It is also the only part of HUX near the medical-device line, so it should stay optional and visually separate.

| Part | Real user value | Accuracy risk | Regulatory / liability risk | Verdict |
| --- | --- | --- | --- | --- |
| Scan + user check of every line | High: families keep paper prescriptions | Handwriting \~82% at best (MIRAGE); mitigated by mandatory review | Low (data management) | Keep, P0 |
| Medicine reminders (no medicine names in notifications) | High, esp. for parents | Depends on correct entry | Low if HUX never suggests doses | Keep, P0 |
| Lab trends with the report's own ranges | High | Low once the user confirms values | Low while HUX only echoes the printed range | Keep, P1 |
| Expiry and stock | Medium | Low | Low | Keep, P2 |
| Family profiles (up to 3) | High in India | — | Consent of each adult needed under DPDP | Keep, P1 |
| Doctor summary PDF | Medium–high | Inherits entry errors | Low (user-shared summary) | Keep, P1 |
| Body Map + pain log | Medium | Self-report, no error | Low | Keep, P2 |
| Camera recovery (joint angle, face balance, Mirror) | Unproven | Phone pose estimates not validated in HUX | Medium if marketed for rehab | Hold until validated, P3 |
| Tape-measure swelling + photos | Medium | Tape error \~0.5 cm, acceptable | Medium if framed as post-surgery | Keep with wellness wording, P2 |
| 3D face swelling (iPhone) | Niche | Not validated | Medium | Hold, P3 |
| Encryption (AES-GCM, key in secure storage), no backup, screenshot block | Trust | — | Lowers breach impact | Keep; add an external security review before launch |

Retention: keep until the user deletes, with a yearly "still need these?" prompt and full delete on turning the Vault off (built). Under DPDP the retention purpose must be stated in the consent notice.

## UX recommendations

HUX has more features than a new user can absorb; the fix is fewer things on Home and a faster first useful insight, not a redesign. These are design judgements from the audit, not tested with users yet.

| Screen | Keep | Change | Remove or move |
| --- | --- | --- | --- |
| Onboarding | Consent, diet, language, source connect | Ask 5 questions max; import past nights from Health Connect / HealthKit so the Charge can start on day 1 instead of night 3 | Move goals and work pattern to later prompts |
| Home | Charge ring, Why, one plan card | Add the confidence chip; show at most 3 cards below the Charge, chosen by relevance | Move AQI, journal and food tiles into the plan card when relevant |
| Why sheet | Top reasons | Show signed contributions ("HRV −12, sleep +4") | — |
| Coach | Chat | Suggested questions from today's data; "how sure" label on claims | — |
| Plans | Walking, 0→5K, yoga, modes | One active plan at a time; modes as switches inside Plans | — |
| Progress | Trends, Morning charge, Story | Add sleep regularity; default to the 7-day view | Fold streak calendar into Score |
| Vault | Records, meds, labs | Its own entry point and colour, clearly optional | Hide camera recovery tools behind "Labs" until validated |
| Notifications | Quiet hours, medicine priority | Cap at 3 non-medicine nudges a day; learn which ones the user acts on | — |
| Accessibility | Large text in parts | App-wide large text, screen-reader labels on charts (Morning charge has them), Hindi voice | — |
| Light/dark | Both | Check contrast of the dark hero cards in light mode | — |

## Monetisation

Make the Charge and plans free on any phone or wearable data, and charge a small monthly fee for the AI Coach and family features. Indian competitors already sell rings with no subscription, so a paywalled score would lose on price; WHOOP's ₹29,990 a year sets the premium ceiling.

| Tier | What's in it | Price idea (to test) | Basis |
| --- | --- | --- | --- |
| Free | Charge, Why, plans, modes, Trends, food log, nudges, phone health data | ₹0 | Matches no-subscription rings (Ultrahuman, Noise Luna) |
| HUX Ring | Later phase: ring + everything free, forever | Below Ultrahuman's ₹28,499; target the Noise Luna range | Price checks above; needs hardware cost data not in this pass |
| HUX Plus | AI Coach, weekly AI summary, personal experiments, Family Circle (up to 4), Vault family profiles, doctor PDFs | Test ₹149 and ₹199 a month, ₹1,499 a year | Hypothesis: about a tenth of Oura's US $5.99; no India willingness-to-pay data found in this pass |
| Corporate wellness | Anonymised team trends, challenges | Per employee per month, quoted | Later; needs DPDP-grade aggregation |

Do not charge for: the Charge number, the medicine reminders, or deleting your data. Charging for safety-relevant features damages trust.

## Priorities and roadmap

P0 is about making what exists true and safe, not about adding features. Nothing new should ship before the app has run on real phones and HUX's numbers match the source apps for the same nights.

| Feature | Priority | Reason |
| --- | --- | --- |
| Real-phone testing of all built features | P0 | Nothing has run on a device yet |
| Charge confidence chip + missing-data rules | P0 | Prevents confident numbers from bad nights |
| Wording fixes (no post-surgery, no condition names) | P0 | Keeps HUX a wellness product |
| DPDP consent notices, retention, breach plan | P0 | Law applies fully from May 2027 |
| Food: dish confirm + IFCT values | P0 | Current AI-only estimates err \~36% |
| Vault core (scan + check, meds, labs) | P0 | High value, low risk |
| Source-match check (HUX vs the vendor app, same nights) | P0 | No claims without it |
| Charge v2, sleep regularity, body-working-harder alert | P1 | Strong evidence, data already there |
| Coach evidence gate, weekly summary, experiments | P1 | Turns numbers into trustworthy advice |
| Fasting-aware Charge, heat walking window, night-shift baseline | P1 | India fit |
| Family Circle + family Vault, Hindi voice, senior mode | P2 | Differentiating, needs consent work |
| Social jet lag, hydration, caffeine, training load | P2 | Useful, lower evidence in this pass |
| Camera recovery tools, 3D face swelling, CT on body (Phase 3) | P3 | Unvalidated; medical-line risk |
| CGM import | P3 | Medical-line risk |
| Cuffless blood pressure, calories-burned headline, sleep-stage score | Reject | Accuracy or regulatory evidence against |

*Diagram: Validate before you scale: five phases, each gated (HUX roadmap · 5 phases from Dec 2026, each with a gate)*

Days 0–30 · Make it real · Run every feature on 2 iPhones and 2 Android phones · Set server secrets, deploy doc-read and coach-chat · Reword post-surgery claims; add the Charge confidence chip · Import past nights from Health Connect / HealthKit\
Gate: data flows end to end on all 4 phones, no crash in a week\
Days 31–60 · Fix the science · Charge v2: personal spread (MAD), breathing rate, re-weighting · Map dishes to IFCT 2017 values; user confirms katoris · Add sleep regularity to Progress · Device test matrix: what 10 popular wearables send to HUX\
Gate: nutritionist sign-off; device matrix done on Android and iPhone\
Days 61–90 · Closed beta · 100 beta users across ages and skin tones · Coach evidence gate and uncertainty wording · DPDP itemised consent, retention schedule, breach plan · External security review of the Vault\
Gate: users open HUX on most mornings; Charge tracks their check-in\
Months 3–6 · Launch in India · Oura and WHOOP API links if many users lack HRV · Public launch: free app plus HUX Plus · Charge learns from the morning check-in · Regulatory opinion on the Vault from a CDSCO consultant\
Gate: HUX matches source apps night by night; Plus conversion measured\
Months 6–12 · Grow · Family Circle and Vault family profiles in Plus · Hindi voice coach; then the next Indian language · Pick the second country from a new research pass · When hardware is ready: start the HUX ring phase

Each gate is a stop-or-go check: if it fails, the next phase waits.

## HUX ring phase (later)

Everything that depends on HUX's own hardware is parked here until the ring is ready; until then HUX is a global app on phone and third-party wearable data. Start this phase only when a production ring with confirmed sensors exists.

| Item | What to do when the ring is ready | Why |
| --- | --- | --- |
| Confirm sensors and raw data | Written spec of PPG wavelengths, accelerometer, temperature and SpO2 sensors, sampling rates, and which raw signals the app can read over BLE | The audit could not confirm any of this |
| Independent validation | 30–50 adults across skin types I–VI, ages 18–70; at least 2 polysomnography nights plus chest ECG; rest and walking; Indian heat. Report MAE, bias, limits of agreement, results by skin tone | No claims without it; reference studies are in the accuracy section |
| Ring-only features | Skin-temperature trend for cycle and "body working harder"; SpO2 as a night trend only | Depends on the sensors above |
| Pricing | Ring without a required subscription, priced against Noise Luna ($249) and below Ultrahuman (₹28,499); core app stays free | Indian rings sell without subscriptions |
| Patents | Freedom-to-operate review before any US sale | Oura has sued Ultrahuman, RingConn and Samsung over ring design, battery and sensors |
| Data path | Ring writes to Health Connect and Apple Health like any other brand (including RMSSD on Android), so HUX stays one data pipeline | Keeps app and ring on the same code path |

## Evidence log

Every source below was opened in this pass on 2 Dec 2026, except where marked. Vendor-funded studies are flagged.

| Source | Published | Country / population | Finding used | Confidence | Product implication |
| --- | --- | --- | --- | --- | --- |
| [Svensson et al., Sleep Med](https://pubmed.ncbi.nlm.nih.gov/38382312/) | Mar 2024 | Japan, 96 adults | Oura sleep/wake accuracy 91.7%, wake specificity \~74% (Oura-funded) | High | Sleep duration OK for Charge |
| [Robbins et al., Sensors](https://pubmed.ncbi.nlm.nih.gov/39460013/) | Oct 2024 | US, 35 adults | Stage sensitivity 50–86% across 3 devices | High | No stage-based score |
| [Lambe et al., npj Digit Med](https://www.nature.com/articles/s41746-025-02238-1) | Jan 2026 | 82 studies, 430,052 people | Apple HR bias −0.27 bpm; SpO2 limits ±4 points; EE error large | High | Robust HR; SpO2 trend only |
| [Bent et al., npj Digit Med](https://pubmed.ncbi.nlm.nih.gov/32047863/) | Feb 2020 | US, mixed skin tones | No skin-tone difference in HR; activity error 30% higher | High | Validate during activity |
| [Cao et al., JMIR](https://pubmed.ncbi.nlm.nih.gov/35040799/) | Jan 2022 | Finland, 35 adults | Oura RMSSD accurate; LF/HF not | Medium | Use RMSSD only |
| [Fuller et al., JMIR mHealth](https://pubmed.ncbi.nlm.nih.gov/32897239/) | Sep 2020 | 158 studies | Steps accurate in lab; no brand accurate for EE | High | No calorie headline |
| [Shcherbina et al., J Pers Med](https://pubmed.ncbi.nlm.nih.gov/28538708/) | May 2017 | US, 60 adults | No device under 20% EE error | High | Same |
| [Lambe et al., PLOS ONE](https://pmc.ncbi.nlm.nih.gov/articles/PMC12080799/) | May 2025 | 30 adults | Apple VO2 max MAPE 13.3% | Medium | Fitness band only |
| [Fridolfsson et al., Curr Dev Nutr](https://pubmed.ncbi.nlm.nih.gov/41081011/) | Sep 2025 | 52 photos, Sweden | LLM energy MAPE 35.8% | Medium | Dish confirm + tables |
| [MIRAGE, arXiv](https://arxiv.org/abs/2410.09729) | Nov 2024 | India, simulated records | 82% medicine name + dose | Low | Keep mandatory review |
| [Can et al., Sensors](https://pmc.ncbi.nlm.nih.gov/articles/PMC6515276/) | 2019 | Turkey, 21 people | Real-life stress detection feasible, weak ground truth | Low | "Body load", not stress |
| [Windred et al., Sleep](https://pubmed.ncbi.nlm.nih.gov/37738616/) | Jan 2024 | UK Biobank, 60,977 | Sleep regularity beats duration for mortality | High | Add SRI |
| [Mason et al., Sci Rep](https://pubmed.ncbi.nlm.nih.gov/35236896/) | Mar 2022 | US, 63,153 Oura users | Illness signs 2.75 days early, sens 82%, spec 63% | Medium | Non-diagnostic alert |
| [Oura Readiness](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) | Updated 1 Dec 2026 | Vendor | Contributors, bands, 2-week baseline | Medium | Benchmark |
| [WHOOP Recovery](https://support.whoop.com/s/article/WHOOP-Recovery?language=en_US) | Undated | Vendor | HRV + RHR largest; 30-day baseline | Medium | Benchmark |
| [Garmin Body Battery](https://www.garmin.com/en-US/garmin-technology/health-science/body-battery/) | Undated | Vendor | HR, HRV, movement; exercise drains | Medium | Benchmark |
| [Oura membership prices](https://support.ouraring.com/hc/en-us/articles/4409086524819-Oura-Membership) | Updated 30 Nov 2026 | Global | $5.99/month US | High | Pricing |
| [WHOOP India](https://www.whoop.com/in/en/membership/), [Ultrahuman India](https://www.ultrahuman.com/in/ring/buy/), [Noise Luna](https://www.lunazone.com/products/luna-smart-ring-gen-2) | Checked 2 Dec 2026 | India / global | ₹29,990/yr; ₹28,499; $249 | High | Pricing |
| [IDC India](https://www.idc.com/resource-center/blog/resource-region/3_332/) | 2026 | India | 114.2 M wearables in 2025, −4.0% | Medium (headline only) | Market size |
| [EY on DPDP Rules](https://www.ey.com/en_in/insights/cybersecurity/transforming-data-privacy-digital-personal-data-protection-rules-2025) | 2025 | India | 18-month phase-in, 72-hour breach notice | High | Compliance plan |
| [PIB DPDP notice](https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf) | 17 Nov 2025 | India | Official notice (PDF did not render; content via EY) | Medium | Same |
| [Emergo on CDSCO software guidance](https://www.emergobyul.com/news/india-cdsco-finalizes-guidance-medical-device-software) | 30 Jul 2026 | India | Wellness apps out of scope; AI devices disclose data bias | High | Vault wording |
| [Troutman on FDA wellness guidance](https://www.troutman.com/insights/fdas-2026-guidance-on-general-wellness-devices-policy-for-low-risk-devices/) | 2026 | US | Wellness trackers exempt; may suggest seeing a doctor | High | Wording |
| [Karow, WHOOP warning letter lessons](https://pmc.ncbi.nlm.nih.gov/articles/PMC12822547/) | 2026 | US | BPI treated as uncleared device | High | Reject cuffless BP |
| [TechCrunch on Oura v Ultrahuman](https://techcrunch.com/2026/10/22/oura-sues-rival-ultrahuman-again-threatening-its-u-s-smart-ring-comeback/) | 22 Oct 2026 | US | New suit after 2025 import ban | Medium | Patent review |
| [IFCT 2017](https://www.nin.res.in/ebooks/IFCT2017_16122024.pdf), [ICMR-NIN DGI 2024](https://nin.res.in/dietaryguidelines/pdfjs/locale/DGI_2024.pdf) | 2017 / 2024 | India | Official food values and guidelines (not opened in full) | High (official) | Food engine |

Contradictions noted: vendor studies (Oura-funded Svensson) report better staging than independent multi-device work (Robbins). Stress-detection papers report >99% accuracy in labs but have no reliable real-life reference, so those figures are not used.

Data-source and notification sources, all opened 2 Dec 2026: [Health Connect data types](https://developer.android.com/health-and-fitness/health-connect/data-types) · [Health Connect reading](https://developer.android.com/health-and-fitness/health-connect/read-data) · [HealthKit HRV (SDNN)](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/heartratevariabilitysdnn) · [HealthKit authorisation](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data) · [HealthKit background delivery](<https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)>) · [Oura → Apple Health](https://support.ouraring.com/hc/en-us/articles/360025438734-Apple-Health-Integration) (updated 14 Oct 2026) · [Oura → Health Connect](https://support.ouraring.com/hc/en-us/articles/10786105824531-Health-Connect-by-Android-Integration) (updated 19 Aug 2026) · [Oura API](https://support.ouraring.com/hc/en-us/articles/4415266939155-The-Oura-API) (updated 1 Oct 2026) · [WHOOP → Apple Health](https://support.whoop.com/s/article/Apple-Health-Integration?language=en_US) · [WHOOP developer API](https://developer.whoop.com/docs/developing/user-data/recovery/) · [AIZO RING on Google Play](https://play.google.com/store/apps/details?id=com.eiot.be.ring) · [Terra integrations](https://tryterra.co/integrations) and [pricing](https://tryterra.co/pricing) · [Android 14 exact alarms](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms) · [Apple forum on the 64-notification limit](https://developer.apple.com/forums/thread/811171).
