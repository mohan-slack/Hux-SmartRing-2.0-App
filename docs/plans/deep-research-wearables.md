# Deep research: wearable intelligence and proactive coaching

Dec 15, 2026 · @Mohan

**HUX should take the rules from seasoned-app, not its code: there is no code to take.** Seasoned is a recipe app, and issue #368 and its siblings are AI-written product specs marked "no code published"; only #336 (a GLP-1 cooking mode) shipped. Their value is a tested-looking rulebook for proactive, non-clinical coaching: default-off signals, summaries instead of raw data, an explanation on every suggestion, quiet hours with a daily cap, learning from dismissals, and red-team tests against medical wording.

The wider research says HUX's foundations are right and its next step is trust:

- **Charge is built on the signals that are actually accurate.** Overnight heart rate (1.7–3.0% error) and HRV (6–16% by device) from rings and watches; Oura and Google both dropped daytime activity from readiness, as HUX should.
- **Never claim precision where the sensors can't deliver it.** Calories are off by 27–93%, sleep stages by up to 43 minutes of deep sleep, SpO2 by 2–6 points. No "90% accurate Charge": validate features against how users feel instead.
- **What would make HUX smarter than the big brands:** a Why-this inspector on every number and tip, a coach that speaks first within strict limits, a day plan that fits the user's real free time, and personal habit patterns shown only with enough evidence. None of the five big platforms does all four for free.
- **Two platform deadlines:** the Fitbit Web API is already off (2 November 2026), and Google Fit APIs end with 2026. India's DPDP Rules need full compliance by about May 2027.
- **Build now (P0):** inspector, coach cards with caps and dismiss learning. **Next (P1):** calendar free/busy, lifestyle timeline, habit insights, heat and fast-aware plans. **Research only (P3):** CGM and metabolic insights.

## Issue #368 and its reference graph

**Seasoned is a recipe and meal-planning app, not a wearable app, and almost everything in this chain is an unbuilt product spec.** Issue #368 and its siblings were written by a "PM automation" and each says "no code published". Of the issues opened, only #336 (GLP-1 cooking mode) shipped, in PR #501. GitHub code search needs a sign-in, so the repository's code was not searched for wearable code; the README lists no health integration.

| Issue | Title | Status | What it proposes | Use for HUX |
| --- | --- | --- | --- | --- |
| [#368](https://github.com/NolanFoster/seasoned-app/issues/368) | Opt-in lifestyle wearable signals for plan timing (non-clinical) | Open, P2, spec only, no code | Default-off consent; daily *bands* only (steps, active energy, sleep duration), never raw samples; low sleep → shorter cook; heavy training → soft protein boost; an "explain chip" whenever a signal changes a suggestion; revoke deletes summaries and stops use within 24 h | Explain chips; bands not raw data on any server; default-off for anything beyond Charge; "lifestyle hints" wording |
| [#366](https://github.com/NolanFoster/seasoned-app/issues/366) | Wave 6 epic (parent) | Open, spec only | Orders #368 last of six, "flag-heavy", after privacy review; principle "lifestyle signals ≠ medical devices" | Same safety order: privacy review before wearable-driven features |
| [#369](https://github.com/NolanFoster/seasoned-app/issues/369) | Calendar and life-schedule aware planning agent | Open, P1, spec only | Free/busy only (no event titles); per-evening time window; "tight evening" badges; user can override; confirm-before-write; ICS fallback | Calendar free/busy for Today's verdict and the week plan |
| [#365](https://github.com/NolanFoster/seasoned-app/issues/365) | Privacy-preserving preference signals, on-device memory | Open, P2, spec only | On-device memory first; cloud sync only with consent; an inspector ("why we suggested this"), export, delete all | A "Why HUX suggested this" inspector over Charge, verdict and coach notes |
| [#336](https://github.com/NolanFoster/seasoned-app/issues/336) | Appetite-aware / GLP-1 lifestyle cooking mode | **Closed, shipped in PR #501** | Protein-forward, smaller portions, gentle textures; no drug names, no dosing | Matches the planned HUX "weight-loss medicine support" journey |
| [#450](https://github.com/NolanFoster/seasoned-app/issues/450) | Wave 13 epic: MCP/A2A, metabolic meal priors and more | Open, spec only | "Metabolic signals are ranking priors, not diagnoses" | Principle only |
| [#452](https://github.com/NolanFoster/seasoned-app/issues/452) | Opt-in metabolic / CGM meal-response priors | Open, P1, spec only | Post-meal check-in (energy 1–5, fullness, crash); optional CGM summaries; aggregates not raw streams; red-team pack of 20+ prompts must abstain | Post-meal energy check-ins before any CGM work |
| [#484](https://github.com/NolanFoster/seasoned-app/issues/484) | Proactive companion scheduler | Open, P2, spec only | Proposal cards with reasons, expiry and priority; quiet hours; daily cap; channel choice; learns from dismiss reasons; cooldown per type; kill weak types by accept rate | The spec for HUX's coach-speaks-first layer |

What the chain gets right, and HUX should copy, is its rule set rather than any code: default-off, summaries over raw data, an explanation whenever a signal changes a suggestion, confirm-before-write, quiet hours plus a daily cap, learning from dismissals, and red-team tests for medical wording.

## Data inputs for HUX

**HUX can get most of what it needs automatically from Apple Health and Health Connect; the lifestyle side (meals, caffeine, mood, workload) needs one-tap logging, and that is where the useful patterns are.** Environment comes from a weather and air API by city.

| Input | How HUX gets it | Auto? | iOS / Android | Reliability | Privacy | HUX use |
| --- | --- | --- | --- | --- | --- | --- |
| Overnight HR, RHR | HealthKit, Health Connect `HeartRateRecord` | Yes | Both | High (above) | Health data, on phone | Charge |
| Overnight HRV | HealthKit SDNN, Health Connect RMSSD (different measures) | Yes | Both | Medium, device-dependent | Health data | Charge, per-source baseline only |
| Sleep duration, timing | Sleep sessions | Yes | Both | High for total sleep | Health data | Charge, sleep regularity, bedtime plan |
| Sleep stages | Sleep stage samples | Yes, if the device sends them | Both | Moderate | Health data | Shown softly, never judged alone |
| Respiratory rate, skin temperature | HealthKit; Health Connect `RespiratoryRateRecord`, `SkinTemperatureRecord` | Yes, ring/watch only | Both | Trend only | Health data | Early "something's off" flag, no diagnosis |
| SpO2 | Oxygen saturation | Yes | Both | Low (above) | Health data | Information only |
| Steps, active minutes | Steps, exercise sessions | Yes | Both | High for steps; phone undercounts when not carried | Low | Move goal, verdict |
| Workouts | Exercise sessions; HUX's own gym and walk logs | Yes | Both | High for HUX logs | Low | Training load in words, verdict |
| Blood glucose (CGM) | Health Connect `BloodGlucoseRecord`; Ultrahuman `cgm_data` | Yes if the user has a CGM | Both | Device-grade; spot readings only | **Highly sensitive** | Not in v1 (see F) |
| Menstrual cycle | HUX Cycle; Health Connect cycle types | Logged | Both | User-reported | Highly sensitive | Cycle-aware Charge (built) |
| Calendar free/busy | iOS EventKit, Android Calendar Provider, free/busy only | Yes, opt-in | Both | High | Medium: never read titles | "Tight day" verdicts |
| Time zone, travel | Phone time zone (HUX already re-plans reminders) | Yes | Both | High | Low | Jet-lag-aware bedtime |
| Meals and timing | HUX meal log (photo, type) | One tap | Both | Timing high; contents estimated | Medium | Late-dinner vs sleep patterns |
| Caffeine, chai, alcohol | HUX Journal tags (chai, late dinner exist) | One tap | Both | User-reported | Medium | Habit-response insights |
| Water | HUX water tile | One tap | Both | User-reported | Low | Hydration nudges in heat |
| Mood, stress, energy 1–5 | Morning check-in (exists for sleep) | One tap | Both | Subjective, but the ground truth for "how I feel" | Medium | Validates Charge; habit insights |
| Workload | Calendar density, or a tag | Opt-in | Both | Rough | Medium | Verdict |
| Medicines | Health Records (user-confirmed) | Confirmed lines | Both | High once confirmed | Highly sensitive | Dose reminders only, never in Charge |
| Fasting | HUX fasting mode | Toggle | Both | High | Medium (religious context) | Softer plans on fast days |
| AQI, heat, humidity, UV | Open-Meteo via HUX's `air-heat` function | Yes, by city | Both | Good at city level | Low | Outdoor walk timing (built) |
| Noise, altitude, pollen | Phone sensors or APIs | Mostly no | Partly | Weak for India | Medium | Later, research only |

Rules that follow from this: compute on the phone; keep raw samples on the phone; send servers only what a feature needs (Circles events, coach text) with no health readings; and keep every "sensitive" row off by default.

## How the big platforms score readiness

**Every major readiness score is built from the same core: last night's HRV, resting heart rate and sleep, each judged against the person's own baseline.** They differ in how long the baseline is, whether daytime activity counts, and how they handle missing data. HUX Charge already follows this pattern; the gaps are explanation, missing-data honesty and proactive coaching.

| Score | Inputs | Baseline | Missing data | How it's explained | Coaching |
| --- | --- | --- | --- | --- | --- |
| [Oura Readiness](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) ([contributors](https://support.ouraring.com/hc/en-us/articles/360057791533-Readiness-Contributors)) | 9 contributors: HRV balance, RHR, time in recovery, sleep, sleep balance and regularity, temperature, respiratory rate, night breathing; previous-day activity removed | Up to 2 weeks to learn averages; HRV: 14 days vs 3-month average | "Still calculated on day one from the contributors that are available"; contributors without a baseline hidden | 0–100, four bands; "look for patterns over time" | Oura Advisor chat; insights on Home |
| [WHOOP Recovery](https://developer.whoop.com/docs/whoop-101) | RHR, HRV, respiratory rate, sleep, skin temperature, blood oxygen | Not stated publicly | Not stated | 0–100% in green, yellow, red; fixed for the day | Not described on this page |
| [Google (Fitbit) Daily Readiness](https://support.google.com/fitbit/answer/14236710) | HRV, RHR, sleep; activity removed | 7 nights to start; "consistently for a month" for accuracy | No score without about 3 hours of quality sleep | 1–100 in three bands; "what impacted your score" | Premium coach "proactively advises adjustments to your training" |
| [Garmin Body Battery](https://www8.garmin.com/manuals-apac/webhelp/fenix9/EN-SG/GUID-3779E1EE-5CD2-456E-A93B-A51B7CCC8603-3206.html) | HRV, stress, sleep quality, activity | Not stated | Not stated | 5–100 "like a gas gauge", drains through the day | Separate Training Readiness |
| [Samsung Energy Score](https://www.samsung.com/ae/support/mobile-devices/how-to-check-energy-score-with-the-galaxy-ring/) | Sleep quality (deep, REM), daily activity, overnight HRV | Not stated | Not stated | Breakdown of contributing factors | "Personalized recommendations" |

**Two industry moves to note:** Oura and Google both *removed* daytime activity from readiness; it double-counts effort and confuses users. HUX Charge should keep morning Charge sleep-and-heart based, and show daytime drain separately (as Garmin's gas gauge does), which HUX's `morningCharge` vs `value` split already allows.

**Where HUX can beat them:**

- **Honest day one.** Oura shows a score from partial data; Google shows nothing. HUX should do what Oura does, but say so in words ("Based on sleep only — heart data in 3 nights").
- **One action, not a number.** None of the five turns the score into a concrete plan by default; Google does it only for Premium. HUX's Today verdict does it for everyone.
- **Indian context.** None mentions heat, AQI, fasting, festivals or shift work. HUX already has air and heat alerts, fasting mode and night-shift mode to feed in.
- **Multi-device honesty.** Each brand only trusts its own sensor. HUX, reading many apps, can label the source of every value (source chips, built) and keep baselines per source.

## APIs and integrations

**Two platform changes matter for HUX right now: the legacy Fitbit Web API was switched off on 2 November 2026 (replaced by the Google Health API), and Google Fit APIs are supported only until the end of 2026.** HUX reads Android data through Health Connect, which is the right path; any leftover Google Fit code must go before January 2027.

| Source | Access | Auth and scopes | What HUX gets | Delivery and limits | Notes for HUX |
| --- | --- | --- | --- | --- | --- |
| [Apple HealthKit](<https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)>) | On the phone, free | Per-type user permission | Everything the user's apps write, with the writing app as source | Background delivery needs the `com.apple.developer.healthkit.background-delivery` entitlement; steps wake the app at most hourly on iOS; not testable on the Simulator | HUX already reads it; add the entitlement before relying on background refresh |
| [Health Connect](https://developer.android.com/health-and-fitness/health-connect/data-types) | On the phone, free | Per-type permission; extra `READ_HEALTH_DATA_IN_BACKGROUND` and `READ_HEALTH_DATA_HISTORY` (older than 30 days) | 40 data types incl. HR, HRV (RMSSD), sleep, SpO2, temperature, blood glucose, nutrition, hydration, cycle, mindfulness | Play Console health declaration required, or reads fail | The main Android path; covers Samsung Health, Noise, boAt, Mi when those apps write to it |
| [Oura API v2](https://cloud.ouraring.com/v2/docs) | Cloud, OAuth2 | `daily`, `heartrate`, `workout`, `spo2`, `tag`, `session`, `personal`, `heart_health`, `email` | Daily readiness, sleep, activity, stress, resilience, cardiovascular age, VO2 max, HR series | Webhooks about 30 s after sync; per-token and per-app rate limits (429 with Retry-After); 10 users before Oura approval; personal access tokens ended December 2025 | Sleep only syncs when the user opens the Oura app; HUX's `oura-auth` server function fits this model |
| [WHOOP API](https://developer.whoop.com/api/) | Cloud, OAuth2 | `read:recovery`, `read:cycles`, `read:sleep`, `read:workout`, `read:profile`, `read:body_measurement` | Recovery (score, HRV, RHR), strain, sleep stages, workouts | v1 webhooks removed; v2 IDs | Show WHOOP's own Recovery labelled as WHOOP's, never mixed into Charge as if equal |
| [Google Health API](https://developers.google.com/health/about) (was Fitbit Web API) | Cloud, Google OAuth | All scopes **Restricted**: privacy and security review required | Fitbit and Pixel Watch data plus a "Reconciled Stream" across sources; intraday and webhooks | Stable `v4`; `v4beta` not for production; users must re-consent, tokens don't transfer | Only worth it if Fitbit users ask; the review is a real cost |
| [Garmin Connect Developer Program](https://developer.garmin.com/gc-developer-program/overview/) | Cloud, business program | Program approval | Activity, Health, Training, Women's Health APIs | Push or ping/pull; 1 month+ history (Enterprise) | Commercial terms; later, if Garmin users ask |
| [Ultrahuman Partner API](https://www.ultrahuman.com/blog/accessing-the-ultrahuman-partnership-api/) | Cloud, partner onboarding | `ring_data`, `cgm_data`, `profile` | Sleep, HR, HRV, temperature, VO2 max, recovery; CGM glucose, variability, time in target | Access token about 1 week; date-based endpoints | Indian-founded ring popular in India: a strong P1 partner; CGM scope stays off until the metabolic gates below pass |

**Provider-independent data model for HUX.** Store every reading as `{kind, value, unit, start, end, source_app, source_device, method, provider_score?}`. Keep provider scores (Oura Readiness, WHOOP Recovery) as their own labelled kinds, never converted into each other or into Charge. Compute HUX's own signals only from raw-ish inputs (sleep duration, overnight HRV and RHR) and always against the person's own baseline from the same source, which HUX already does for sleep HRV. The MIT-licensed [Open Wearables](https://github.com/the-momentum/open-wearables) schema (daily summaries, time series, events, provider metrics "stored as reported and labelled with their source", source priority rules) is a good reference to copy ideas from.

## Accuracy: what the evidence supports

**Overnight heart rate and HRV from good rings and watches are accurate enough to build on; calories are not, and sleep stages are only moderately right.** So HUX should lean on night HR, HRV, sleep duration and timing, show stages softly, and never show calories as precise.

| Signal | Study (reference method) | Result | 90% claim HUX can make? |
| --- | --- | --- | --- |
| Overnight resting HR | [Dial et al. 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC12367097/): 13 healthy adults, 536 nights, Polar H10 ECG | MAE 1.0–1.8 bpm; MAPE 1.7% (Oura Gen 3) to 3.0% (WHOOP); CCC 0.86–0.98 | Yes: within 5% of ECG on most nights, for these devices |
| Overnight HRV (RMSSD) | Same study | MAPE 6.0% (Oura Gen 4), 7.2% (Oura Gen 3), 8.2% (WHOOP), 10.5% (Garmin Fenix 6), 16.3% (Polar); CCC 0.82–0.99 | Device-dependent; only as a trend against the person's own baseline from the same device |
| Heart rate during activity | [Shcherbina et al. 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5491979/): 60 adults, 12-lead ECG | Median error 2.0% (Apple Watch) to 6.8% (Samsung Gear S2); highest when walking (5.5%) | Yes for most current watches; older or cheap bands unknown |
| Calories burned | Same study, indirect calorimetry | "No device achieved an error in EE below 20 percent"; median 27.4% to 92.6% | **No.** Show calories as a rough range or not at all |
| Sleep vs wake | [Three-device sleep study, Sensors 2024](https://www.mdpi.com/1424-8220/24/20/6532): 35 adults, one night, polysomnography | Sensitivity ≥95% for Oura Gen 3, Fitbit Sense 2, Apple Watch Series 8 | Yes for total sleep in healthy adults |
| Sleep stages | Same study | Stage sensitivity 50–86%; Apple underestimated deep sleep by 43 min, Fitbit by 15 min; Oura not different from PSG | **No.** Show stages as estimates, never judge a night on deep sleep alone (HUX already does this) |
| Blood oxygen | [Jiang et al. 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10337940/): 49 adults, mostly lung disease, finger oximeter | MAE 2.2% (Apple Watch Series 7) to 5.8% (Garmin Venu 2s); 11–31% of readings failed | **No.** Informational only; never a warning threshold |

What these studies don't cover: Indian users, darker skin tones at scale, budget Indian bands (Noise, boAt), and people over 60. HUX's own validation should therefore test its **features**, not the sensors:

- **Charge:** day-to-day direction agrees with the user's own morning energy rating (1–5) on at least 70% of days over 4 weeks, measured in a pilot of 50 users. A composite score has no ground truth, so no "90% accurate Charge" claim.
- **Today's verdict:** at least 80% of verdicts rated "right for me" in the app, and no injury or overexertion reports linked to a push-day.
- **Habit insights:** only shown after enough observations (below), with a false-pattern rate checked by shuffling the user's own dates.
- **Missing data:** every signal carries a confidence flag (HUX's `ChargeConfidence` already does this); low confidence changes the wording, never hides it.

## Open-source shortlist

**Only MIT or BSD code can go into HUX; GPL code can be read for ideas only, because shipping it would force HUX to publish its own source.** None of these is needed in the app today: HUX reads processed values from health platforms, so these matter for the research bench and server-side analysis.

| Project | Licence | Last commit seen | What it does | HUX use |
| --- | --- | --- | --- | --- |
| [Open Wearables](https://github.com/the-momentum/open-wearables) | MIT | Active | Self-hosted unified wearable API: Garmin, Oura, WHOOP, Polar, Suunto, Withings, Ultrahuman, Google Health; HealthKit and Health Connect SDKs; one schema; MCP server | Copy the data-model ideas (provider metrics stored as reported, source priority); run it only if HUX ever adds cloud wearables at scale |
| [NeuroKit2](https://github.com/neuropsychology/NeuroKit) | MIT | 29 Nov 2026 | PPG/ECG processing, HRV (time, frequency, non-linear) | Bench: check HRV numbers from raw exports; can be reused |
| [YASA](https://github.com/raphaelvallat/yasa) | BSD-3-Clause | 25 Oct 2026 | Sleep staging from EEG, sleep statistics | Research only: needs EEG, which rings don't have; its sleep statistics code is reusable |
| [hrv-analysis](https://github.com/Aura-healthcare/hrv-analysis) | GPL-3.0 | 2 Jun 2026 | HRV analysis in Python | Ideas only (GPL) |

Stars and activity don't make any of these production-ready for health claims; each would need HUX's own tests against reference data before results are shown to users.

## New HUX features

**Build the explainable, proactive layer first (P0), then context and habit insights (P1); keep CGM and metabolic features as research until the safety, consent and legal gates pass.**

| Feature | User problem | What HUX does | Data | Acceptance | Priority |
| --- | --- | --- | --- | --- | --- |
| **A. Context-aware Charge** | "Why is my score 38?" | Keep morning Charge from sleep, HRV and RHR against a per-source baseline; show daytime drain separately; state confidence in words on day one; one line on what moved it most ("HRV 18% below your usual") | Overnight HR, HRV, sleep; cycle phase | Every score shows its top driver and confidence; day-1 score from available contributors; no activity double-count | **P0** (mostly built) |
| **B. Daily planner (Today's verdict)** | Bad night, packed day, little time | Verdict from Charge + what the user follows (built); next: calendar free/busy picks the session length ("25 free minutes at 7 PM: Brisk 100, 20 min") | Charge, plans, free/busy | Never assigns a session longer than the free window; push-days only on good Charge | **P0** (calendar part P1) |
| **E. Proactive companion** | Has to open the app to get help | Proposal cards with a reason and expiry; morning note (built); quiet hours (built); daily cap of 3; per-type cooldown; dismiss reasons ("no time", "not today", "stop these") change future timing; kill types with under 20% accept | All of the above | Cap and quiet hours enforced in tests; dismiss "stop these" silences that type for 30 days | **P0** |
| **Why-this inspector** | "Is HUX guessing?" | Tap any suggestion or score: the signals used, their source app, confidence, and a switch to stop using that signal | Signal log on the phone | Every suggestion has an inspector entry; turning a signal off changes suggestions within a day | **P0** |
| **C. Lifestyle timeline** | Can't see how the day fits together | Hourly lane per day: sleep, meals, chai/coffee, workouts, heart-rate trend, check-ins, travel; tap to edit or delete any entry | Existing logs + health data | Every entry editable; edits recompute insights | **P1** |
| **D. Habit-response insights** | "Does late dinner hurt my sleep?" | Within-person comparison, e.g. sleep on nights after dinner after 9:30 PM vs before, shown only with at least 8 nights in each group, with the difference and a range, worded "on your nights, alongside", never "causes"; a shuffled-dates check hides patterns that appear by chance | Meal times, tags, sleep, HRV | No insight with under 8 vs 8 observations; under 5% false-pattern rate on shuffled data | **P1** |
| **Calendar free/busy** | Plans ignore real life | Free/busy only, no titles; "tight day" verdicts; user override | Calendar | Titles never read or stored; disconnect deletes cached free/busy | **P1** |
| **G1. Heat- and fast-aware plans** | Indian summers, fasting days | Move walks to cooler hours on heat alerts (built for alerts); lighter sessions on fast days | AQI, heat, fasting mode | No outdoor push-session suggested above the heat threshold | **P1** |
| **G2. Post-meal energy check-in** | "Which meals leave me sleepy?" | Optional 1–5 energy tap 2 hours after a logged meal; patterns via D | Meal log, check-ins | Same thresholds as D | **P2** |
| **G3. Ultrahuman and WHOOP connectors** | Popular Indian and athlete rings | Cloud connectors like Oura; provider scores shown as their own | Partner APIs | Source-labelled; never merged into Charge | **P2** |
| **F. Metabolic / CGM insights** | Curiosity about glucose after meals | Research only: CGM summaries (time in range, average) next to meals, no advice, no thresholds; needs separate consent, lawyer and CDSCO opinion | CGM via Health Connect or Ultrahuman | Not before the gates pass; red-team pack of 20+ prompts must abstain | **P3** |
| Generic "stress score" from HRV during the day | — | Weak evidence for consumer daytime HRV and invites worry | — | — | **Reject** |
| Calories burned as a precise number | — | Errors of 27–93% (accuracy section) | — | — | **Reject** (show ranges only) |

Guardrails for every feature: no diagnosis, no dosing, no automatic changes without one tap, no health numbers in notifications or on widgets, and every suggestion explainable in the inspector.

## Privacy architecture

**India's DPDP Rules were notified on 14 November 2025 with an 18-month phased compliance period, so HUX must be fully compliant by about May 2027, before or soon after launch** ([PIB](https://pib.gov.in/PressReleasePage.aspx?PRID=2190655)). Penalties reach ₹250 crore for failed security safeguards and ₹200 crore for breach-notification or children's-data failures.

| Layer | HUX design | Status |
| --- | --- | --- |
| Where data lives | Health readings, records, timeline and insights on the phone; servers hold the account, Circles events and coach text only | Built for records; keep for new features |
| Consent | Separate, specific consent per feature (Health Records, AI reading, Circles, calendar, CGM later); default off for anything beyond Charge | Records and Circles built; calendar and CGM to add |
| Minimisation | Daily bands and summaries for anything that leaves the phone; no raw samples on servers | Rule to enforce in code review |
| Inspector and control | "Why this" for every suggestion; switch per signal; export and delete all | Export and delete exist; inspector P0 |
| Encryption | AES-GCM vault on the phone (built); TLS in transit; encrypted backups with a user password (built) | Built |
| Retention | On phone until deleted; Circles 90 days; join codes 10 minutes; coach reports 90 days | Documented in the privacy policy |
| Analytics and logs | No health values, no record text, no meal photos in analytics or crash logs | Rule exists; add a test that scans log payloads |
| Children | Under-18s blocked from Circles; verifiable parental consent needed under DPDP for any child data | Circles built; onboarding age check to review |
| Breach response | Notify the Data Protection Board and affected users as the Rules require | Write the runbook before launch |
| Other markets | GDPR (special-category health data) and US state health-privacy laws if HUX launches outside India | Later |

The Seasoned specs add two good habits: an inspector that maps every suggestion to the signals behind it, and a red-team test pack that proves the app abstains from medical claims.

## Roadmap: the next 90 days

*Diagram: Explain first, then context, then personal patterns (90-day roadmap · 3 phases, 3 gates)*

1–30: explain and nudge · 16 Dec – 14 Jan · Why-this inspector · Coach cards: max 3 a day · Dismiss reasons + cooldown · Remove Google Fit code · HealthKit background access · Gate: inspector on every tip\
31–60: real-life context · 15 Jan – 13 Feb · Calendar free/busy (opt-in) · Verdict fits free time · Lifestyle timeline v1 · Heat and fast-aware plans · 50-user Charge pilot · Gate: Charge agrees 70% of days\
61–90: personal patterns · 14 Feb – 15 Mar · Habit insights (8+8 nights) · Shuffled-date check · Post-meal energy tap · Ultrahuman connector talks · DPDP compliance review · Gate: false patterns under 5%

Each phase ends at a gate: no context features until every suggestion is explainable, no habit insights until Charge agrees with how people feel. CGM and metabolic work (F) stays outside these 90 days, behind the consent, legal and CDSCO gates.

## Sources

GitHub (read in Chrome, December 2026): [#368](https://github.com/NolanFoster/seasoned-app/issues/368) · [#366](https://github.com/NolanFoster/seasoned-app/issues/366) · [#369](https://github.com/NolanFoster/seasoned-app/issues/369) · [#365](https://github.com/NolanFoster/seasoned-app/issues/365) · [#336](https://github.com/NolanFoster/seasoned-app/issues/336) · [#450](https://github.com/NolanFoster/seasoned-app/issues/450) · [#452](https://github.com/NolanFoster/seasoned-app/issues/452) · [#484](https://github.com/NolanFoster/seasoned-app/issues/484) · [seasoned-app README](https://github.com/NolanFoster/seasoned-app). Repository code search needs a GitHub sign-in and was not run.

- [Health Connect data types](https://developer.android.com/health-and-fitness/health-connect/data-types)
- [HealthKit background delivery](<https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)>)
- [Oura API v2](https://cloud.ouraring.com/v2/docs)
- [WHOOP API](https://developer.whoop.com/api/) and [WHOOP 101](https://developer.whoop.com/docs/whoop-101)
- [Google Health API](https://developers.google.com/health/about) and [Fitbit migration](https://developers.google.com/health/migration)
- [Garmin Connect Developer Program](https://developer.garmin.com/gc-developer-program/overview/)
- [Ultrahuman Partner API](https://www.ultrahuman.com/blog/accessing-the-ultrahuman-partnership-api/)
- [Oura Readiness Score](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) and [contributors](https://support.ouraring.com/hc/en-us/articles/360057791533-Readiness-Contributors)
- [Google Daily Readiness Score](https://support.google.com/fitbit/answer/14236710)
- [Garmin Body Battery manual](https://www8.garmin.com/manuals-apac/webhelp/fenix9/EN-SG/GUID-3779E1EE-5CD2-456E-A93B-A51B7CCC8603-3206.html)
- [Samsung Energy Score](https://www.samsung.com/ae/support/mobile-devices/how-to-check-energy-score-with-the-galaxy-ring/)
- [Nocturnal RHR and HRV validation, Physiol Rep 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC12367097/)
- [Wrist HR and energy expenditure, J Pers Med 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5491979/)
- [Three wearables vs polysomnography, Sensors 2024](https://www.mdpi.com/1424-8220/24/20/6532)
- [Smartwatch SpO2 accuracy, PLOS Digital Health 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10337940/)
- [Open Wearables](https://github.com/the-momentum/open-wearables) · [NeuroKit2](https://github.com/neuropsychology/NeuroKit) · [YASA](https://github.com/raphaelvallat/yasa) · [hrv-analysis](https://github.com/Aura-healthcare/hrv-analysis)
- [DPDP Rules 2025, PIB](https://pib.gov.in/PressReleasePage.aspx?PRID=2190655)

Not covered in this pass: Apple's own Vitals and Training Load pages (the support link failed), Huawei, Xiaomi, Polar and Suunto scoring, patents, and the external market blogs the Seasoned issues cite (Qina, miora, SNAQ).
