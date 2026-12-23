# athletedata: what HUX takes

Dec 15, 2026 · @Mohan

HUX should copy athletedata's daily coaching loop (a Today verdict, a week plan that adapts, a coach that speaks first, home-screen widgets) and none of its audience, pricing or server-side data model.

## What athletedata is

An AI endurance coach from HealthspanOS AG, Zurich, for runners, cyclists and triathletes. It connects about 40 apps by OAuth, writes a rolling 14-day plan, pushes workouts to Apple Watch, Garmin and COROS, and messages users first on WhatsApp, iMessage or Telegram after every workout and night's sleep.

| Item | athletedata | HUX |
| --- | --- | --- |
| Audience | Serious endurance athletes, Europe and US | Indian families, wellness first |
| Price | $39/month coach, $9/month data in Claude or ChatGPT | Rupee tiers (Strategy tab) |
| Data | Raw data from every app kept on their servers; region not stated | Health data stays on the phone |
| Plan | Rolling 14 days, "rewrites itself" on skips, bad sleep, HRV drops | Fixed plans; Gym rotates A, B, C |
| Coach voice | Messages first after workouts and sleep | Morning briefing only |
| Proof | 2 App Store ratings, version 0.1.6 (December 2026); "100,000+" claim unverified | Pre-launch |
| Medical line | "A coaching tool, not a medical device" (App Store) | "Explains, doesn't diagnose" |

Landing copy: "A coach that reads every app you train with. And texts you first." Short, confident lines; a TODAY card; chat bubbles such as "HRV ↓ 3 days. Backing off tomorrow."

## What HUX takes

| Idea | HUX version | Build status |
| --- | --- | --- |
| Today verdict | One line on Home from Charge, sleep and missed days, plus the next session, lighter when Charge is low | Built |
| Week plan that adapts | Walks and gym on one This week view; a missed session moves to the next free day; a low-Charge day gets the lighter version | Partly built: missed sessions carry over, lighter version; no combined This week view yet |
| Coach speaks first | A short note after each finished session, and the morning verdict as a notification | Built, v1 (one note the morning after a session) |
| Home-screen widgets | Charge plus today's session on iOS and Android | Built (iOS needs the Xcode step in `ios/HuxWidget/README.md`) |
| Load in plain words | "This week: harder than your usual", never CTL/ATL/TSB | Later |
| Copy style | One promise per line, confident, short | Store listing and landing page |

## What HUX skips

- **Endurance-athlete focus and $39 pricing.** HUX's market is families paying in rupees.
- **Health data on a server and an MCP data server.** On-phone privacy is HUX's stronger story.
- **Coaching messages over WhatsApp.** They would carry health details through WhatsApp. HUX keeps the coach in the app; WhatsApp is only for summaries the user chooses to share.
- **A 40-app integration list.** Apple Health and Health Connect already cover Noise, boAt and Mi for Indian users, and source chips show where each number came from.

## Sources

- [athletedata website](https://www.athletedata.health/?stay=1)
- [athletedata on the App Store](https://apps.apple.com/us/app/athletedata-ai-endurance-coach/id6762539419)
- [stats.training comparison](https://stats.training/blog/athletedata-alternative) (a competitor's blog; prices there differ from the website)
- [athletedata MCP on GitHub](https://github.com/athletedata-health/mcp)
