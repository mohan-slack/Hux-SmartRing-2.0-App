# Plans, Circles and Gym — plan

Dec 7, 2026 · @Mohan

## Verdict

**Rebuild Plans as a shelf of 8 big tiles people already understand: Walking, Yoga, Gym, Home workouts, Running, Mind, Recovery, Journeys.** Each tile opens a short list of named programmes ("Japanese interval walk", "10-minute after-dinner walk", "Push/Pull/Legs"), each with one line of why it works. Today HUX has 6 plans and 2 journeys in one list, which reads like a menu, not a gym.

Add three things around it:

1. **A source label on every number**, so people know whether a value came from Apple Health, Health Connect, Oura, their own typing, or a HUX estimate.
2. **Circles**: pair two (up to 6) people with a 6-digit code to see each other's streaks, goals done and reactions. Never health numbers unless each person turns that on.
3. **Daily Wisdom**: one short Gita verse a day tied to the day's plan, in Hindi or English. This borrows what made a Gita video app #1 in India's Books chart.

Gym takes its ideas from openGym (body map, guided sessions, progression rules). Its code is AGPL-3.0, so HUX borrows ideas only, never code.

## Where every number comes from

Every value on screen gets a small source chip; tapping it explains the source in one line. HUX already stores the sleep HRV source per night; this extends the same idea to every reading.

| Chip | When | Example |
| --- | --- | --- |
| Apple Health · *app name* | Read from HealthKit, with the writing app's name (Oura, AIZO, Watch) | Sleep 6 h 50 m · Apple Health · Oura |
| Health Connect · *app name* | Read from Health Connect | Steps 7,420 · Health Connect · Samsung Health |
| Oura | Read straight from the Oura API | HRV 48 ms · Oura |
| You typed | Entered by the user (meal, weight, sleep check-in, tape measure) | Weight 74.2 kg · You typed |
| Scanned report | From a confirmed Health Records scan | HbA1c 6.1% · Scanned report, 12 Nov |
| Measured by HUX | Phone camera or depth scan | Face check −1.8 mm · Measured by HUX |
| Estimated by HUX | Worked out, not measured (Charge, calories from a photo, resting HR from sleep) | Charge 64 · Estimated from sleep, HRV, heart |

Rules: an estimate always says "estimated"; when two sources disagree, show the one used and name the other in the tap-through. Build note: add a `source` field to every stored reading and meal (the health package already gives the writing app's name).

## What the references do, and what HUX takes

| Reference | What it does | Take for HUX | Skip |
| --- | --- | --- | --- |
| [SuperLiving](https://www.superliving.app/) (India, 10 lakh+ downloads, 4.7) | 20+ named AI coaches by goal ("Coach Tara" for weight), Hindi/English voice chat, plate and face scans, home lab tests, live daily yoga | Goal-first entry ("What do you want to fix first?"), voice in Hindi, live/scheduled classes as a later idea | Selling lab tests; selfie skin scores |
| [Befit](https://appbefit.com/) (34K ratings, 4.9) | AI plan from goal, experience and equipment; build your own session; 500+ exercises with form videos | Equipment filter, "build your own" next to ready-made plans | — |
| [TapFit](https://apps.apple.com/in/app/tapfit-workout-diet-plan/id6761394862) (No. 52 Health & Fitness, India) | Double-tap the back of the iPhone to log a set; workout and diet from one quiz; weekly check-in re-tunes the plan; leagues and medals | Back-tap / Lock Screen set logging, weekly re-tune | Low-res demos, AI-built bugs (its reviews complain) |
| [Voy India](https://apps.apple.com/us/app/voy-glp-1-weight-loss/id6748427718) | Doctor-led GLP-1 weight loss: dose logs, side-effect help, coach, workout videos | A "Weight-loss medicine" journey: protein and strength focus, dose reminders (via Health Records), side-effect diary — no prescribing | Clinical claims |
| [Bhagavad Gita For All](https://apps.apple.com/in/app/bhagavad-gita-for-all-video/id6504813763) (No. 1 Books, 4.7, 4.5K ratings) | One video shloka a day; browse by feeling (anxiety, anger, failure); 6 layers per verse incl. personal, family, work; AI "Krishna" chat; celebrity endorsements; festive ads; hardcover book unlocks the app | Daily Wisdom (see below): by feeling, tied to the day's plan, Hindi/English, short | Paywall complaints ("everything comes with a cost" review), AI speaking as a deity |
| [openGym](https://github.com/DuarteSantos8/openGym) (open source, AGPL-3.0) | Routines per weekday, 5,600+ exercises, body map per session, guided sessions with pre-filled weights, progression rules, plate maths, pair a new device with a one-time code | Gym design (section below), pair-by-code pattern for Circles | Its code and exercise media (AGPL licence) |
| Reels you sent | Reel 1's caption is a sponsored "built an app with Codex" post; the video itself isn't readable here. Reels 2–3: [MedGemma 2](https://blog.google/innovation-and-ai/technology/health/medgemma-2/) (Google, 3 Dec 2026), a medical model with a phone-size E4B version that runs offline in \~4–5 GB RAM; and Ant Group's LingSanté medical model | On-device MedGemma 2 later, for plain-language report explanations that never leave the phone | Diagnosis: Google says it isn't for treatment decisions |

About the Gita app's growth (public signals only): No. 1 in Books, 1M+ downloads claimed, celebrity voices (Suniel Shetty, Shreyas Iyer), heavy festive-season Facebook ads, a free trial into a paywall, and a print book that unlocks the app for life. Estimates put App Store revenue under $5K a month (AppSprint), so the ads likely sell the book too. I didn't decompile the app: that breaks its terms and isn't needed for these lessons.

## New Plans tab

People pick a kind of exercise first, then a named programme. A "Today" band on top shows the next session from whatever they follow; under it sit 8 big tiles in HUX's 3D style, each with a count ("Walking · 8 walks").

| Tile | Sample programmes inside |
| --- | --- |
| Walking | Japanese interval walk, after-meal walk, morning sun walk, daily steps |
| Yoga | Morning flow, back care, sleep wind-down |
| Gym | Push/Pull/Legs, Upper/Lower, Full body, 5×5 |
| Home workouts | No-equipment 20 min, dumbbells at home, stair snacks |
| Running | Couch to 5K, Brisk 100, easy runs |
| Mind | Daily Wisdom, breathing, journal |
| Recovery | Recovery check-ins, Face check, mobility |
| Journeys | Sleep reset 21, Fit in 30, weight-loss medicine support |

Each programme page shows what it is in one line, the evidence line, length ("4 weeks · 25 min"), equipment, and a Start button into the existing voice-guided player. A goal question ("What do you want first? Lose weight · Get fit · Sleep better · Less stress") and search sit above the tiles, as SuperLiving does. Every finished session logs to Progress, and to a Circle if the user chooses.

## Walking library

Walking is the tile most Indians will tap first, so it gets the richest shelf. Each walk has a voice-guided session (the player already exists) and a one-line "why".

| Walk | How | Why (evidence) | Status |
| --- | --- | --- | --- |
| Japanese interval walk | 3 min fast, 3 min easy, 5 rounds, 4+ days a week | In 679 adults over 5 months, fitness rose 14% and a lifestyle-disease score fell 17%; fast minutes mattered most, up to \~50 a week ([Masuki 2019](https://pubmed.ncbi.nlm.nih.gov/31477320/)) | Exists as "interval\_walk": rename and move here |
| After-meal walk | 2–10 min easy walk within 30 min of a meal | Light walking breaks cut after-meal glucose and insulin more than standing ([Buffey 2022](https://pubmed.ncbi.nlm.nih.gov/35147898/)) | Nudge exists; becomes a named walk |
| Daily steps goal | Personal target, rising slowly | Death risk falls with steps up to 6,000–8,000 a day at 60+ and 8,000–10,000 under 60 ([Paluch 2022](https://pubmed.ncbi.nlm.nih.gov/35247352/)) | Exists (step target) |
| Brisk 100 | 100 steps a minute for 10–30 min | Brisk pace counts as moderate exercise | Exists ("brisk\_100") |
| First steps | 10 min a day, 2 weeks | For people starting from zero | Exists |
| Stair snacks | 1–2 flights, several times a day | Short climbs fit office and flat life | Exists |
| Morning sun walk | 15 min within an hour of waking | Daylight helps the sleep-wake rhythm (no number claimed) | New |
| Walk with a friend | Any walk, shared in a Circle | Social support keeps people going | New, needs Circles |

Wording rule: "why" lines quote what a study found, never a promise ("may", "in a study of").

## Gym

Gym gets a guided-session flow modelled on openGym's ideas, rebuilt in HUX's own code (its AGPL licence would force HUX to publish all its source if code were copied).

1. **Pick a split:** Push/Pull/Legs, Upper/Lower, Full Body, or 5×5 — loaded as editable routines; or a rotation (A, B, C, A…) for people whose week is unpredictable.
2. **See the muscles:** each session card shows a small body map with the worked muscles lit ("Leg day is legs before you open it").
3. **Train, guided:** weights pre-filled from last time, rest timer, PRs spotted live, a backup exercise when the machine is taken. Log a set with the Lock Screen or a back-tap (TapFit's idea).
4. **Progress, explained:** double progression through a rep range; missed reps never add load; a stall triggers an easier week. Each target says why it's that number.
5. **Recovery:** a muscle map of what's still recovering, plus HUX's Charge — a low-Charge morning suggests a lighter session.

Exercise library: start with \~150 common exercises with HUX-made illustrations (licensed media, not openGym's), Hindi names where people use them, and an equipment filter (home, dumbbells, full gym). Heart rate per set comes in through Apple Health / Health Connect, as openGym does.

## Circles

A Circle is 2–6 people who keep each other going: a couple, siblings, a parent, gym friends. Pairing works like a Bluetooth code, not a social network: no public feed, no strangers.

**How pairing works**

1. One person taps "Start a Circle" and gets a 6-digit code (or QR), valid 10 minutes.
2. The other types or scans it. Both phones show each other's name and photo and ask "Join?".
3. Each person picks what the Circle may see. Off by default for anything health-related.

| Share level | What others see | Default |
| --- | --- | --- |
| Activity | Plans done today, streak, walks and workouts finished, badges | On |
| Goals | Goal names and progress ("Walk 4× this week: 3/4") | On |
| Reactions | Send a clap, "well done" or a nudge; see reactions back | On |
| Numbers | Steps, sleep hours, Charge | Off |
| Health records, medicines, Face check, cycle | Never shared | Not available |

**Feed:** a quiet Circle timeline ("Amma finished her after-dinner walk · 8:40 PM") with reactions, plus a weekly "Circle week" card. Name in the app: **Circles** (simpler than "Feed" or "Community").

**Build notes:** needs a small server: Supabase tables for circles, members and events with row-level security, so a member can read only their own Circles. Only the shared events leave the phone; health data stays local. Leaving a Circle deletes your events from it. Under-18s can't join. The privacy notice and policy need a Circles row before launch.

## Daily Wisdom

A short animated scene per verse: Krishna, in HUX's own art style, recites the Sanskrit shloka on screen with captions; a narrator then explains it in Hindi or English; it ends on one action for today linked to a plan. The Gita For All app proved the format, so HUX matches its feel while making everything original.

**One scene, 45–90 seconds**

1. **Opening:** animated background (Kurukshetra at dawn, the chariot, Arjuna listening), soft music.
2. **Krishna recites:** the Sanskrit line, lip-synced, with Devanagari and transliteration captions.
3. **Meaning:** a narrator voice (a sutradhar, not Krishna) gives the plain meaning and context.
4. **For your life:** three short layers, as in the Gita app: personal, family, work.
5. **Today's action:** one card tied to HUX ("Gita 6.17, balance in eating and sleep → tonight's bedtime 10:45"), with Start and Share to WhatsApp.

**How it's built (recommended):** a rigged 2D Krishna character made with Rive, played inside the app rather than as video files. One rig serves all 700 verses: the mouth moves from timing data generated from each recording, and backgrounds are reusable scenes. Hindi or English is just a different audio track, and the app stays small. Pre-rendered MP4 videos on a server are the fallback if the rig can't meet the look.

**Where it lives:** a morning card on Home; the Mind tile in Plans, browsable by chapter or by feeling (stressed, angry, low, overthinking, failure); one free verse every day.

**Content and references**

| Need | Source | Note |
| --- | --- | --- |
| Verse text, translations, recitation reference | [Gita Supersite, IIT Kanpur](https://www.gitasupersite.iitk.ac.in/) | The source the Dharmik app cites; check terms before reuse |
| Structured verse data | [DharmicData](https://github.com/bhavykhatri/DharmicData) | Check its licence before bundling |
| Clean, ad-free reader design | [Dharmik](https://github.com/shub39/Dharmik) (Android, Kotlin, GPL-3.0) | Ideas only: its GPL licence would force HUX to publish its own code if copied |
| Krishna character, scenes, music | Commissioned from Indian animators and composers | Original art; nothing taken from Gita For All |
| Voices | Professional Hindi and English narrators; a trained Sanskrit reciter | Recorded, not AI-generated |
| Meaning and life layers | Written by HUX | Reviewed by a Sanskrit scholar |

Guardrails: Krishna speaks only the Gita's own verses, never new AI-written words; explanations come from the narrator. Respectful, traditional depiction (signed off by the scholar), no ads on these screens, can be turned off, and a non-religious quote option for people who prefer it. Launch with the 30 most-searched verses (chapters 2, 3, 6 and 12), then add the rest chapter by chapter.

## Build order

1. **Source chips** on every number (small, removes confusion now).
2. **Plans shelf:** the 8 tiles; move existing plans and journeys in; Walking library first.
3. **Gym:** splits, body map, guided session, progression; \~150-exercise library.
4. **Daily Wisdom** card and the Mind tile (content and scholar review first).
5. **Circles:** pairing code, share levels, Circle timeline (needs server work and a privacy notice update).
6. Later: Yoga and Running programmes, a GLP-1 support journey, and Health Intelligence (MedGemma 2, now a core priority: see the MedGemma core tab).

**The skills you mentioned**

| Skill | Use for HUX | When |
| --- | --- | --- |
| ASO Audit (appeeky) | Store listing words and screenshots | Before launch |
| App Store Preflight (truongduy2611) | Catch rejection risks before submitting | Before each submission |
| Apple Search Ads (appeeky) | Paid install campaigns | After launch |
| App Icon (code-with-beto) | Icon sizes and variants | Before launch |
| App Resizability (Apple's xcrun skill) | iPad layouts | If iPad matters |
| Expo Native UI | Not useful: HUX is Flutter, not Expo | Skip |
| REA (morluto/rea) | Decompiles other apps' binaries. I didn't use it on competitors' apps: it breaks their terms, and the public research above covered what's needed | Only on HUX's own builds |

These install on your Mac into your coding agent (each repo has its own setup command), so they can't be installed from this session. I can walk you through each when you're ready to submit.

## Sources

- [SuperLiving](https://www.superliving.app/)
- [Befit](https://appbefit.com/)
- [TapFit on the App Store](https://apps.apple.com/in/app/tapfit-workout-diet-plan/id6761394862)
- [Voy GLP-1 Weight Loss on the App Store](https://apps.apple.com/us/app/voy-glp-1-weight-loss/id6748427718)
- [Bhagavad Gita For All on the App Store](https://apps.apple.com/in/app/bhagavad-gita-for-all-video/id6504813763)
- [openGym on GitHub](https://github.com/DuarteSantos8/openGym) (AGPL-3.0)
- [REA on GitHub](https://github.com/morluto/rea)
- [Google: Introducing MedGemma 2](https://blog.google/innovation-and-ai/technology/health/medgemma-2/)
- [Masuki 2019: interval walking training](https://pubmed.ncbi.nlm.nih.gov/31477320/)
- [Buffey 2022: light walking breaks and glucose](https://pubmed.ncbi.nlm.nih.gov/35147898/)
- [Paluch 2022: daily steps and mortality](https://pubmed.ncbi.nlm.nih.gov/35247352/)
- Instagram reels you sent (captions read; videos not viewable here)
