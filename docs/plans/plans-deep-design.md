# Plans — deep design

Dec 7, 2026 · @Mohan

## The idea

**The reference apps hand you a plan. HUX runs the session live, with you, and changes it to fit how your body and your day are right now.** Every session reads four live signals before it starts and while it runs:

- **Your body:** this morning's Charge, last night's sleep, heart rate from a watch.
- **Your movement, measured:** walking pace from the phone, reps and joint angles from the camera.
- **Your surroundings:** air quality, heat and rain where you are.
- **Your day:** meals logged, medicine times, bedtime.

When a signal changes, the plan changes, with the reason shown, for example: "AQI 240 outside, so here's a 20-minute indoor walk instead". No plan app in the references does this. Each measurement claim is paired with a test; a composite score like Charge is checked against how people say they feel, never given a percentage.

## Where the build is now (December 2026)

**The daily loop is built end to end: Charge sets Today's verdict, the verdict picks one session at the right intensity, and the session feeds tomorrow.** What's left in this tab is depth (more programmes, camera tracking, Daily Wisdom) and the trust layer the latest research calls for.

*Diagram: Every day runs one loop: signals, Charge, one session, then tomorrow (the daily loop · 6 steps, built; inspector next)*

Signals · Sleep, HRV, resting HR · Steps, air, heat, fasting\
Charge · Morning: sleep + heart · Own baseline + confidence\
Today's verdict · One line, one session · Full, light or a walk\
Guided session · Gym or guided walk · Light day adds no weight\
After the session · Morning note, Circles · Progress, home widget\
Tomorrow · Rotation moves on · Missed days carry over\
Why-this inspector (next, P0) · Tap any number or tip: the signals used, their source app, confidence, and a switch to stop using one

| Part | Status | What exists |
| --- | --- | --- |
| Plans shelf | Built | 8 tiles. Running: Zero to 5K and 5K to 10K, GPS distance and pace, repeat-week after a short night. Yoga: Morning Yoga 15, Surya Namaskar, Desk Yoga 10. Food, Habits, Life modes under More |
| Walking library | Built | 7 walks incl. Japanese Interval Walk and the new Morning Sun Walk |
| Gym | Built, v1 | Full body, Upper/Lower, PPL, 5×5; 36 exercises; muscle map; rest timer; personal bests; swaps; double progression and deload |
| Today's verdict | Built | Good day to push / Steady / Go easy / Rest; light version; lifted-yesterday walk; missed days carry over; back after 7 days starts light |
| Why-this inspector | Built | Every input with its source, the rule that picked the session, and a switch to stop using Charge for plans |
| Charge "Why this?" | Built | Biggest reason first, confidence always shown, morning vs now, data sources, calories as a range |
| Coach speaks first | Built, v1 | One note the morning after a session, no health numbers |
| Coach-card ledger | Built | Max 3 cards a day, 20-hour cooldown, dismiss reasons, 30-day mute, auto-off below 20% use; "Tips you turned off" in Settings |
| Calendar free/busy | Built, off by default | Start and end times only, never event names; "Free 6:10–6:55 pm"; never swaps the session |
| Heat-, air- and fast-aware plans | Built | Walks kept out of 11 AM–5 PM on hot days; indoors on poor air or a heatwave; fast days light; no gym on Karwa Chauth |
| Lifestyle timeline | Built | "Your day": sleep, meals, gym, workouts, water, journal tags; logged late dinners and workouts offered as tags |
| Habit insights | Built | 8 nights with a habit and 8 without, plus a 500-run shuffled-dates check; "a pattern, not proof" |
| Source chips | Built | "From Oura", "Demo data" on Home tiles |
| Home-screen widget | Built (iOS needs the Xcode step) | Charge, headline, session only |
| Apple Health background delivery | Built (needs the Xcode tick) | Wakes HUX when a night lands; optional "As soon as last night arrives" morning note, no numbers |
| Circles | Built, v1 | 6-digit codes, finished sessions and claps only |
| Mind/Daily Wisdom, camera reps | Planned | Sections below |

## What the latest research changes

Two research passes (Deep research: wearables and athletedata review) sharpen this plan in seven places:

1. **Morning Charge stays sleep and heart only.** Oura and Google both removed daytime activity from readiness; HUX shows the day's drain separately.
2. **Every number names its confidence and its top driver**, in words, from day one ("Based on sleep only — heart data in 3 nights").
3. **No percentage on Charge or the verdict.** Overnight HR (1.7–3.0% error) and HRV (6–16%) are solid; calories (27–93%) and sleep stages are not, so calories show as ranges and stages as estimates.
4. **The plan adapts, it doesn't break:** light versions, walks after a lifting day, missed sessions carried over (all built). Next: sessions sized to the user's free time from calendar free/busy (titles never read).
5. **The coach speaks first, within limits:** at most 3 cards a day, quiet hours, a cooldown per type, dismiss reasons that change timing, and card types with under 20% accept switched off.
6. **A Why-this inspector on every suggestion,** with a switch to stop any signal (from the seasoned-app specs).
7. **Personal patterns only with evidence:** at least 8 nights on each side, a shuffled-date check, worded "alongside", never "causes".

## Rules for every tile

**Look**

- One hero object per tile (shoe, mat, dumbbell, lotus) in HUX's 3D style, with a live line under it: "Walking · last walk yesterday · good time now".
- Each programme page has the same parts in the same order: what it is, why (the evidence line), what you'll notice in week 1, 2 and 4, length, equipment, Start.
- During a session, one big number and one instruction at a time, readable at arm's length and in sunlight. Dark screen at night.

**Flow**

- Start in two taps from Home, with no setup screen the second time.
- Voice first: Hindi, English or Hinglish cues, so the phone can stay in a pocket.
- Every session ends with three things: what you did (with source chips), how it compares to last time, and the one next step.

**Live data**

- Before starting, check Charge, air and heat, and time to bedtime or a meal, then offer the best version of the session. The user can always override.
- During, adjust from live readings (pace, reps, heart rate).
- After, update Progress, the Circle (if shared) and tomorrow's plan.

**Accuracy**

- Show a number only if HUX can back it; otherwise show a range or a word ("brisk", "easy").
- Every estimate is labelled as one. Every measured value names its source.

**India**

- Small flats: "no-jump" (quiet for neighbours below) and 2 m × 1 m space filters.
- Clothing: sessions that work in a saree or kurta.
- Weather: monsoon, heat-wave and smog modes that swap in indoor versions.
- Timing: fasting days, festival weeks and late dinners change timing, not guilt.
- Connectivity: works offline in a basement gym; nothing important needs the internet mid-session.

## Accuracy contract

"90% accurate" only means something when it names the measure and the test. HUX promises only what it measures itself, and labels what comes from other devices.

| Category | What HUX claims | 90% means | Evidence it's reachable |
| --- | --- | --- | --- |
| Walking | Whether you're walking briskly right now (pace from the phone) | 9 in 10 minutes classed brisk/easy the same as a lab or manual count | 100 steps/min marks moderate intensity with 86% sensitivity and 90% specificity ([Tudor-Locke 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6337834)) |
| Steps (daily) | None of its own: shows the phone's or watch's count with its source | — | iPhones undercount \~12% in daily life, most when the phone isn't carried ([Amagasa 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6329418/)); prefer a watch when present |
| Yoga / Home | Reps counted and a pose held, from the camera | 9 in 10 reps counted correctly; joint angle within 10° of a goniometer in 9 in 10 checks | Phone apps measured joint motion within \~2–4° of a goniometer on average ([Pottorf 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9091929)), but that was a tilt sensor; camera angles must be tested |
| Gym | Sets, reps and weight you log; suggested next weight | 9 in 10 suggestions that you complete for all planned reps | Progression rules are standard; tested in HUX's own beta |
| Running | Distance and pace from GPS; heart-rate zones from a watch | GPS distance within 5% on a measured 2 km route in 9 in 10 runs | Test on HUX's own routes |
| Mind | Breaths paced; wind-down done | Not a measurement claim | — |
| Recovery | Joint bend, tape sizes, Face check mm | Repeat scans agree within the noise band 9 in 10 times (already built) | Face ID depth within \~0.9 mm of a clinical scanner |
| Charge-based changes | Session made lighter on a low-Charge day | 8 in 10 verdicts rated "right for today"; no overexertion reports linked to a push-day | In-app one-tap rating |

Never claimed as precise, from the deep research: **calories** (wrist devices err 27–93% against indirect calorimetry; show a range), **sleep stages** (stage sensitivity 50–86% against polysomnography; show as estimates) and **blood oxygen** (2–6 points off; information only). **Charge** has no ground truth, so its check is agreement with the user's own morning energy rating on at least 70% of days in a 50-user pilot.

## Walking

**Scenarios**

- *Priya, 34, desk job, Bengaluru:* 20 minutes after lunch, office corridors, Delhi-level smog some weeks.
- *Ramesh, 62, sugar on the high side:* evening walk after dinner in the colony, phone in his kurta pocket.
- *Anil, 28, night shift:* walks at 7 AM after work, before sleeping.

**The live session**

- *Before:* "Good time now: AQI 68, 27 °C" or "AQI 240 — indoor walk instead: corridor laps, 20 min". After a logged dinner: "After-dinner walk? 10 minutes helps the meal settle."
- *During (Japanese interval):* a ring fills for each 3-minute block. The phone reads steps per minute live: if a "fast" block drops under 100, the voice says "a little quicker" (Hindi or English). Slow blocks count down with a calm tone.
- *After:* "5 fast blocks, 14 brisk minutes this week of your 50." A map only if GPS was on; source chips on every number.

**Visuals:** a cadence ring (green when brisk); the week's brisk minutes as a bar towards 50 (the amount where Masuki's walkers kept gaining); an AQI and heat strip before starting.

**New, not in any reference app**

1. Live brisk-pace coaching from the phone alone, no watch needed.
2. Air- and heat-aware swaps to indoor walks.
3. Walks triggered by a logged meal, a medicine time or a long sit.
4. "Walk together": two Circle members start the same walk from different cities and see each other's blocks fill live.

## Yoga and Home workouts

**Scenarios**

- *Meena, 45, homemaker:* 15 minutes at 6 AM in the living room, in a saree, the family still asleep.
- *Karthik, 31, flat in a tall building:* worried about noise for the neighbours below; has two dumbbells.
- *Students in a PG room:* 2 m × 1 m of floor, no equipment.

**The live session (camera-guided)**

- *Setup, 5 seconds:* lean the phone against a wall; an outline shows where to stand. HUX already tracks 33 body points on the phone, with nothing recorded or sent.
- *During:* reps count themselves (squats, lunges, push-ups, Surya Namaskar rounds). A pose timer runs only while the pose is actually held. One correction at a time, by voice: "knees behind toes", "lower your hips".
- *Quiet mode:* no jumps, slow tempo, soft cues for early mornings.
- *After:* reps and holds per move, the form check passed, and how it compares to last time.

**Visuals:** a thin outline over the body, joints turning green when in range; big rep numbers; a breath guide for yoga holds.

**New, not in any reference app**

1. Rep counting and hold timing from the phone camera, offline, nothing stored.
2. Filters for no-jump, small space and saree/kurta-friendly sessions.
3. A low-Charge morning swaps a hard session for mobility, with the reason shown.

**Accuracy:** reps 9 in 10 correct, and joint angle within 10°, both tested against video counted by hand and a goniometer before launch. Exercises the camera can't judge well (seen side-on only, or floor work hidden from view) show a plain timer instead.

## Gym

**Scenarios**

- *Rahul, 26, crowded gym 7–9 PM:* benches taken, a 60-minute window, phone in hand between sets.
- *Sneha, 38, beginner:* wants to start with weights but doesn't know the machines.
- *Vikram, 42:* trains 3 days a week; travel breaks his routine.

**The live session**

- *Before:* "Today: Pull day, 45 min". The muscle map shows back and biceps lit. On a low-Charge morning: "Lighter today: same moves, one less set".
- *During:*
  - Weights pre-filled from last time.
  - Log a set with one tap on the Lock Screen or a back-tap; the rest timer starts itself.
  - Bench taken? "Swap to dumbbell press" keeps the same sets and reps.
  - New record? A quiet badge appears.
  - Short on time? "Finish in 20 min" trims the session to the main lifts.
- *After:* volume, records, and what next time looks like ("next week: 42.5 kg × 8") with the reason.

**Visuals:** a front-and-back muscle map (trained this week, still recovering, untrained); weight-progress lines per lift; an Indian-gym equipment list (cable crossover, Smith machine, pec deck) with simple drawings.

**New, not in any reference app**

1. Sessions shaped by Charge and sleep, not only by the calendar.
2. "Finish in X minutes" trimming.
3. A rotation mode for irregular weeks.
4. Hindi gym names alongside English.
5. For beginners, a first-week "machine tour" with one move per machine.

**Accuracy:** HUX logs what the user enters. The claim is that 9 in 10 suggested weights are completed for all planned reps, measured in the beta, and the rule is tuned until it is.

## Running

**Scenarios**

- *Aditi, 29:* training for a 5K city run; mornings only, before the heat.
- *Suresh, 50:* runs in the park on weekends; has a watch.
- *Mumbai in July:* rain for weeks at a time.

**The live session**

- *Before:* a heat check ("34 °C and humid: start before 7 or switch to an indoor session"), an AQI check, and how many days the plan has left.
- *During:* run and walk blocks by voice; pace from GPS; heart-rate zone colours when a watch is connected; a warning if heart rate stays high in heat.
- *After:* distance, pace, splits; and "rest tomorrow" if Charge is low.

**Visuals:** a route map; pace by kilometre; heart-rate zone bars from the watch, labelled as watch data.

**New, not in any reference app**

1. Heat and air checks built into the plan, so a run moves to the morning or turns into treadmill or stairs.
2. Monsoon weeks swap in indoor blocks without breaking the streak.
3. Couch to 5K weeks repeat themselves after poor sleep instead of pushing on.

**Accuracy:** GPS distance within 5% on a measured route, 9 in 10 runs (tested by HUX). Heart rate is the watch's, with its source shown.

## Mind and Daily Wisdom

**Scenarios**

- *A tense workday:* 2 minutes of breathing between meetings.
- *Can't switch off at night:* the wind-down starts 45 minutes before the target bedtime.
- *Morning:* one Gita scene with chai.

**The live experience**

- *Breathing:* a circle grows and shrinks (in 4, out 6); haptic taps so eyes can close. With a watch, before/after heart rate is shown, labelled as watch data. No stress score is invented.
- *Wind-down:* lights-down screen; a short audio routine; tomorrow's alarm set from the sleep plan.
- *Daily Wisdom:* the animated Krishna scene (previous tab), then today's action linked to a plan. Finishing the action ticks a "lived it" box, so the verse becomes a habit rather than just a read.
- *By feeling:* "I'm angry" offers one verse, one breathing session and one walk, in that order.

**New, not in any reference app**

1. Scripture tied to measured behaviour: a verse on balance, then tonight's bedtime, then tomorrow's sleep shown next to it.
2. A family mode: a parent and child in a Circle see the same daily verse and react to it.

## Recovery and Journeys

**Recovery**

- *Scenarios:* after a sprained ankle; knee stiffness at 55; a desk worker's stiff neck.
- *Experience:* the Recovery tile shows only what's active, as the Progress strip does today: weekly check-ins (joint bend, tape sizes, Face check) plus a mobility routine matched to the area ("knee: 8 minutes, 4 moves"). The camera counts range-of-motion reps; the trend shows week 1 vs now, within the noise band.
- *New:* mobility that adapts to the measured joint bend each week; a doctor-visit summary with the trend attached (already built).

**Journeys** (multi-week packages that combine tiles)

| Journey | Who | What it combines | Live adaptation |
| --- | --- | --- | --- |
| Sleep reset 21 | Poor sleepers | Wind-down, morning sun walk, caffeine cut-off | Bedtime moves with last week's actual sleep |
| Fit in 30 | Beginners | Walking + home strength | Repeats a week after two low-Charge days |
| Weight-loss medicine support | People on GLP-1 medicines (doctor-prescribed) | Protein targets, 2 strength sessions a week, dose reminders (Health Records), side-effect diary | Lighter sessions on bad side-effect days; no dosing advice |
| Shaadi in 60 days | Wedding prep | Walking intervals, strength, Face check | Festival and travel weeks pause, never break |
| Exam season | Students | Short walks, sleep, breathing | Bedtime protected on exam eves |
| Active parents | 60+ | Balance, walking, joint care | Heat and air swaps; a Circle with their children |

## Circles

**Scenarios**

- *A son in Bengaluru, his parents in Vijayawada:* he sees Amma's evening walk done; she sees his gym streak.
- *Two friends on Fit in 30:* they keep each other honest.
- *A couple:* matching bedtimes in Sleep reset.

**The live experience**

- *Today strip:* each member's avatar with a ring that fills as they finish today's plan. Tap to clap or send a nudge ("chalo, walk time").
- *Walk together:* start the same walk at the same time from anywhere; both cadence rings show live, with a voice cue when the partner finishes a block.
- *Weekly Circle card:* "Your Circle did 9 walks and 4 workouts this week", with each person's best moment. No ranking of bodies, ever.
- *Gentle care:* if a parent has no activity for 2 days, a soft prompt goes to the child (only if the parent opted in).

**What's never shown:** weight, Face check, health records, medicines, cycle. Steps, sleep and Charge only if each person turns them on.

**New, not in any reference app:** live walking together across cities, and care check-ins for parents that are consent-based and show no health data.

**Pairing: three ways to join a Pod**

Call each group a **Pod** in the app (your word; shorter and friendlier than "Circle"). Joining should feel like pairing earbuds: quick, visual, and always confirmed by both people.

| Way | When | How it feels | Under the hood |
| --- | --- | --- | --- |
| **Tap together** | Same room (family at home, gym partner) | Both open Pods, hold phones close: an animated pod opens on both screens with each other's photo; tap Join | Bluetooth LE nearby discovery exchanges a one-time token; falls back to QR if Bluetooth is off |
| **Scan** | Same room, one phone is older | One shows a QR; the other scans with the HUX camera | QR carries the same one-time token |
| **Code or link** | Different cities (parents in Vijayawada) | Share "Join my HUX Pod: 482 913" on WhatsApp; tapping the link opens HUX straight to Join | 6-digit code, valid 10 minutes, one use; the link deep-links into the app or the store |

**Every join**

1. The joiner sees who they're joining (name, photo, Pod name) and what will be shared; the owner gets "Amma wants to join. Allow?"
2. Both pick share levels on the same screen (activity and goals on, numbers off).
3. A small celebration: the pod closes with both avatars inside, and the first shared item appears ("Say hi with a clap").

**Safety:** codes expire after 10 minutes and one use; 5 wrong tries lock code entry for an hour; up to 6 people per Pod and 5 Pods per person; anyone can leave or remove a member at any time, and leaving deletes their shared events; no joining by phone number or search, so strangers can't find you.

**Pod types (templates):** Family (care check-ins on), Partner (shared bedtime), Gym buddy (workouts and records), Challenge (a 30-day journey together, ends on its own).

## Validation before launch

Each 90% claim ships only after its test passes. Tests use about 30 volunteers unless stated.

- [ ] **Walking pace:** 30 people walk on a treadmill at set speeds with the phone in pocket, hand and bag; HUX's brisk/easy call matches the speed band 9 in 10 minutes.
- [ ] **Camera reps:** record 20 reps each of squats, lunges, push-ups and Surya Namaskar from 30 people; HUX's count matches a hand count 9 in 10 reps.
- [ ] **Camera angles:** knee and elbow angle against a goniometer at 5 positions; within 10° in 9 in 10 checks.
- [ ] **GPS distance:** a measured 2 km route, 10 runs on 3 phones; within 5% in 9 in 10.
- [ ] **Gym suggestions:** in a 4-week beta, the share of suggested weights completed for all planned reps reaches 90%; tune the rule until it does.
- [ ] **Low-Charge swaps:** a one-tap "right for today?" after each changed session; 9 in 10 yes, or the rules change.
- [ ] **Face check:** the 4-week, 30-person study (already planned).

Until a test passes, that feature shows a word ("brisk", "about 20 reps") instead of a precise number.

## Reminders and alarms that actually arrive

I checked HUX's code: **reminders are scheduled, but today they don't reliably arrive on time.** Medicines, walks and follow-ups all use "inexact" timing on Android, share one quiet "Gentle nudges" channel, and aren't marked time-sensitive on iPhone, so Focus and Do Not Disturb can hide them. Only the wake alarm asks for exact timing.

| Problem found | Who it hits | Fix |
| --- | --- | --- |
| Medicine reminders use inexact timing on Android | Every Android user; doses can arrive many minutes late | Exact timing for medicines and alarms; ask for "Alarms & reminders" permission when the first medicine is added, with a plain reason. Android 14+ denies it by default for new installs ([Android](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)) |
| Medicines share the walk-nudge channel | Muting walk nudges silently mutes medicines | Separate channels: Medicines (high), Alarms (alarm sound), Nudges (normal), Updates (low) |
| iPhone reminders aren't time-sensitive | Users with Focus or Do Not Disturb on | Time-sensitive level for medicines and follow-ups (needs Apple's Time Sensitive capability); nudges stay normal |
| iPhone wake alarm is a notification | Silent switch on: the chime may not ring | Use AlarmKit on iOS 26+: real alarms that ring through Silent and Focus, with Stop and Snooze on the Lock Screen ([MacRumors](https://www.macrumors.com/2025/06/11/ios-26-third-party-alarm-apps/)). Developers report occasional late fires with many back-to-back alarms ([Apple forums](https://developer.apple.com/forums/thread/825427)), so use one alarm a day plus a backup notification |
| Phone makers' battery savers kill scheduled reminders | Xiaomi, Vivo, Oppo, Realme, OnePlus, Samsung (most Indian phones) | A one-time "Keep HUX reminders on" setup with the exact steps per brand, shown when the brand is detected |
| No way to see if a reminder was missed | Everyone | Reminder check screen (exists) gains: a "send a test now" button, notification-permission status, last delivered time, and a missed-dose prompt ("Did you take the 8 AM medicines?") when the app opens after a due time with no tick |
| Travel to a new time zone | Travellers | Re-plan every reminder when the phone's time zone changes |

**Delivery rules:** medicines and alarms are never dropped by the 64-reminder budget (already ranked first); quiet hours never silence medicines; a missed medicine reminder repeats once after 15 minutes, then stops.

**Accuracy target:** in a 2-week test on 10 phones (iPhone, Pixel, Samsung, Xiaomi, Vivo, Oppo), 9 in 10 medicine reminders and alarms arrive within 1 minute, with battery saver on and the app closed.

## How everything connects to Charge

Charge is the hub: most features feed it, and it shapes most features. Every screen that changes because of Charge says so in one line ("Charge 42 → lighter session today"), and tapping it opens the Why sheet.

| Feature | Feeds Charge with | Uses Charge to | Also connects to |
| --- | --- | --- | --- |
| Sleep (watch, Oura, check-in) | Sleep length, HRV, resting heart, breathing | — | Bedtime plan, Face check puffiness note |
| Walking, Gym, Running, Home, Yoga | Effort (drains the day's Charge) | Today's verdict picks full, light or a walk (built); swap to mobility when very low | Progress, Circles, Recovery muscle map |
| Mind and wind-down | Nothing directly; better sleep shows next morning | Suggest breathing on low days | Daily Wisdom action, bedtime |
| Daily Wisdom | — | Choose the day's action (rest verse on low days) | Plans, Circles (family verse) |
| Food | Late dinner flagged against sleep | Protein and meal timing on hard days | After-meal walk, Journeys |
| Health Records | — (never) | — | Medicine times on Home, visit pack with 4 weeks of sleep and steps, labs next to daily data |
| Recovery and Face check | — | Skip hard sessions for an injured area | Body map, doctor summary |
| Cycle (opt-in) | Phase-matched baselines | Explain lower readings by phase | Face check puffiness, Journeys |
| Air, heat, rain | — | Combined with Charge to pick indoor or outdoor | Walking, Running |
| Notifications | — | Quiet hours follow your sleep; fewer nudges on low days | Medicines never muted |
| Circles | — | Never shared: Circles v1 sends finished sessions and claps only | Live walks, clap, care check-ins |
| Oura (API) | Its HRV when Apple Health lacks it | — | Source chips |

**What Charge can't know:** illness, alcohol, stress or a hard day at work unless sleep, HRV or heart rate show it. It says so, and lets the user mark the day ("I'm unwell", "travelling") so plans adapt without guessing.

**Check:** before each feature ships, its row here must be true in the code. One test per row confirms the link (for example: a low Charge produces the lighter session; a logged dinner offers the after-meal walk).

## Sources

- [Tudor-Locke 2019: CADENCE-Adults, steps per minute and intensity](https://pmc.ncbi.nlm.nih.gov/articles/PMC6337834)
- [Amagasa 2019: how well iPhones count steps in daily life](https://pmc.ncbi.nlm.nih.gov/articles/PMC6329418/)
- [Pottorf 2022: phone app vs goniometer for joint motion](https://pmc.ncbi.nlm.nih.gov/articles/PMC9091929)
- [Masuki 2019: interval walking training](https://pubmed.ncbi.nlm.nih.gov/31477320/)
- Reference apps and Gita sources: see the "Plans, Circles, Gym" tab

* [Android 14: exact alarms denied by default](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)
* [MacRumors: iOS 26 AlarmKit for third-party alarms](https://www.macrumors.com/2025/06/11/ios-26-third-party-alarm-apps/)
* [Apple Developer Forums: AlarmKit alarms firing late](https://developer.apple.com/forums/thread/825427)
* [Nocturnal RHR and HRV validation, Physiol Rep 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC12367097/)
* [Wrist HR and energy expenditure, J Pers Med 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5491979/)
* [Three wearables vs polysomnography, Sensors 2024](https://www.mdpi.com/1424-8220/24/20/6532)
* [Oura Readiness Score](https://support.ouraring.com/hc/en-us/articles/360025589793-Readiness-Score) and [Google Daily Readiness](https://support.google.com/fitbit/answer/14236710)
* [seasoned-app #368](https://github.com/NolanFoster/seasoned-app/issues/368) and [#484 proactive companion](https://github.com/NolanFoster/seasoned-app/issues/484)
* [athletedata](https://www.athletedata.health/?stay=1)
