# HUX strategy — focus, growth, money, monitoring

Dec 8, 2026 · @Mohan

## Where HUX stands

**The base is strong, but today HUX is a very good feature list, not yet a great product.** It becomes great by doing one loop no one else closes, for one clear user, and proving it with real families. More options won't get it there.

| Part | Rating | Why |
| --- | --- | --- |
| Idea and research | Strong | Real evidence, honest accuracy rules, privacy built in, Indian context, MedGemma timing |
| Uniqueness | Strong but hidden | Records + daily body data + family in one private place; buried under 15+ features today |
| Execution plan | Weak | No ranking by impact, no team/time/cost, no single success number, no user interviews yet, many features untested on real phones |
| Getting users | Missing | No plan for how people find HUX (now below) |
| Earning money | Missing | No pricing or paid tier (now below) |
| Monitoring | Missing | No crash, reminder or AI-quality tracking (now below) |

## Who version 1 is for, and the loop

**First user:** a 30–50-year-old in a city who looks after their own health and their parents'; someone in the family has sugar, BP or thyroid issues; lab reports arrive every few months on WhatsApp.

**The loop no one else closes: report → plan → daily data → next report**

1. A report arrives; HUX reads and explains it privately (MedGemma core).
2. HUX turns it into a plan: after-meal walks, sleep timing, medicine reminders that arrive.
3. The watch or phone tracks it daily; Charge shapes each day.
4. The next report shows the change side by side ("HbA1c 6.4 → 6.0 alongside 12 weeks of after-dinner walks"), for the whole family, in Hindi or English, offline.

**Version 1 includes:** Health Intelligence, Charge, medicines and reliable reminders, the Walking tile (after-meal and interval walks), family Pods, source labels, the visit pack.

**Kept light or later:** deep gym, camera yoga, running, animated Gita scenes, Face check, Circles feed. They stay in the plan and launch once the loop works.

## 90-day execution plan

| Weeks | Build | Learn | Gate to pass |
| --- | --- | --- | --- |
| 1–3 | MedGemma test bench on a Mac; collect 500 consented, de-identified reports | 15 interviews with families caring for parents | Report lines read ≥95% right; interviews confirm the problem |
| 4–6 | Reminder fixes (exact timing, channels, AlarmKit), source labels, monitoring set up | Test reminders on 10 phone brands | 9 in 10 reminders within 1 minute |
| 7–9 | On-phone explanations (12 GB+ phones), private-server tier, safety layer, Pods v1 | Doctor panel reviews 200 explanations | 90% correct and safe, zero unsafe |
| 10–12 | Private beta: 100 families | Weekly calls with 10 of them | 30-day retention ≥35%; reports explained per family ≥1 |
| Throughout | Lawyer review (HAI-DEF, privacy), CDSCO opinion | — | Both cleared before public launch |

## Success metrics

**One number to steer by:** families still active after 30 days (a family counts when at least one member opened HUX in the last 7 days).

| Metric | Why it matters | First target (beta) |
| --- | --- | --- |
| 30-day active families | The loop is worth coming back to | 35% |
| Reports explained per family per month | Health Intelligence is used | ≥1 |
| Medicine doses ticked on time | Reminders work and help | 80% of due doses |
| After-meal walks per week | The plan turns into behaviour | 3 per active user |
| Families with 2+ members in a Pod | Family is the edge | 30% |
| Explanations rated helpful (thumbs) | Quality as users feel it | 85% |
| Unsafe-answer reports | Safety | 0 |

## Getting users

The Gita app grew on festive Facebook ads, celebrity faces and a book that unlocks the app, not on features. HUX's version: make the product spread itself through families and WhatsApp, then add paid channels once the loop retains people.

| Channel | How it works for HUX | Cost | When |
| --- | --- | --- | --- |
| Family invites (Pods) | Every user who adds a parent brings a second user; "Join my HUX Pod" link on WhatsApp | Free | From beta |
| WhatsApp share of a report explanation | A clean, name-free card ("What my thyroid report means, explained by HUX") with an install link; the recipient sees the value instantly | Free | From beta |
| Lab and clinic partners | Small labs and clinics hand patients a QR: "Understand this report in your language"; the report imports directly | Revenue share or free | After launch, 5–10 pilots |
| Doctors | A one-page visit pack doctors like receiving; doctors suggest HUX to patients | Free; doctor outreach time | After launch |
| Short videos in Hindi and English | "I asked my phone to explain my father's report, offline": real families, no celebrities at first | Low | Launch month |
| App Store optimisation | Store words and screenshots for "lab report explained", "medicine reminder for parents", "blood test report in Hindi" (use the ASO Audit skill) | Low | Launch |
| Paid ads (Meta, Google, Apple Search Ads) | Festive and "health check-up season" timing, as the Gita app does, once 30-day retention passes 35% | Paid | Only after retention is proven |
| Employers and insurers | Family health benefit; aggregate-only reports, never individual data | B2B sales | Year 2 |

**Rule:** spend on ads only when the loop keeps people; otherwise ads buy users who leave.

## Earning money

Free must be genuinely useful (the Gita app's top complaint is a paywall on basics). Charge for what costs HUX money or saves the family real effort.

| Tier | What's in it | Price idea (to test) |
| --- | --- | --- |
| Free | Health Records, on-phone explanations (12 GB+ phones), Charge, medicine reminders, walking plans, one Pod of 2, backup | ₹0 |
| HUX Family | Private-server explanations for phones that can't run the model; Pods up to 6; Ask your records for parents; visit packs for everyone; unlimited report history comparisons; priority support | Test ₹99, ₹149 and ₹199 a month, and a yearly plan |
| Later | Lab test booking with partner labs (commission); employer and insurer plans | Revenue share; per-member B2B |

**What to test in the beta:** the price points above (three groups), monthly vs yearly, and whether a free 30-day Family trial after the first report explained converts better than a feature wall.

**Never charge for:** medicine reminders, safety messages, exporting your own data, or deleting it.

**Cost to watch:** the private-server tier runs MedGemma on HUX's servers, so each explanation costs money. Measure the cost per explanation in weeks 7–9 and price the Family tier above it.

## Monitoring the app

Watch five things, every day in beta and every week after launch. Health data never enters monitoring: events carry counts and codes, never values, names, medicines or report text.

| What | Tool | Watch for | Alert when |
| --- | --- | --- | --- |
| Crashes and freezes | Play Console Android vitals; App Store Connect metrics; a crash reporter (Firebase Crashlytics or Sentry) with health fields stripped | Crash and freeze (ANR) rates by phone model | Above Play's limits: 1.09% crash or 0.47% ANR overall, or 8% on any phone model, which can cut store visibility ([Android vitals](https://developer.android.com/google/play/vitals)) |
| Reminders arriving | In-app: due time vs when it showed or was tapped; the reminder check screen | Late or missed medicine reminders by phone brand | Under 90% within 1 minute on any brand |
| AI quality | Thumbs up/down on each explanation; number-check failures; safety-card triggers; weekly doctor review of 20 random, consented, de-identified answers | Unhelpful rate, withheld answers, any unsafe report | Any unsafe report (same day); helpful under 85% |
| Servers | Supabase dashboards and logs for edge functions (coach, doc-read, oura-auth, private MedGemma); uptime checks | Error rate, slow responses, cost per explanation | Errors above 1%; responses over 10 s; cost per explanation over budget |
| Product use | Privacy-safe analytics (self-hosted PostHog or Firebase Analytics with consent); counts only | The success metrics above; the funnel install → first report → first plan → day 30 | 30-day retention falls below target two weeks running |

**Set up:** one dashboard page for these five, a weekly 30-minute review, and a release checklist (no release if crash rate, reminder delivery or AI safety regressed in testing). Analytics is opt-in under DPDP rules, with a plain toggle in Privacy.

## Sources

- [Google Play: Android vitals and bad behaviour thresholds](https://developer.android.com/google/play/vitals)
- MedGemma facts, terms and accuracy plan: see the MedGemma core tab
- Gita app growth signals and reference apps: see the Plans, Circles, Gym tab
