# Health Vault — is it worth it? Research + premortem

Dec 4, 2026 · @Mohan

## Verdict

**Keep it, but stop selling it as a "Vault".** As a locker for reports, it loses to free apps (Eka Care, the ABHA apps) and to any chatbot that can read a photo of a report. It wins only where it uses things a chatbot doesn't have: your daily sleep, heart and step data, reminders, the camera, and your family.

So split it into three jobs people will come back for, each placed where the need shows up:

1. **Medicines**: a prescription becomes dose reminders in the day plan. Used daily.
2. **Recovery**: weekly measured check-ins after an injury or procedure. Its own key feature, with an end date.
3. **Doctor visit pack**: records plus your last 30 days of sleep, resting heart rate and steps, as one PDF before a visit. Nothing else in India does this.

Storing records becomes plumbing behind those three. The biggest risk to fix first: records live only on the phone and are kept out of phone backups, so a lost phone loses everything.

**Update, 8 Dec 2026:** MedGemma 2 changes this verdict. Health Records becomes the home of **HUX Health Intelligence**: reports read, explained and answered on the user's own phone, grounded in their records and wearable data, never diagnosing. That makes the Vault the core feature rather than a side locker. Full research, terms, phone tiers, accuracy tests and phases are in the MedGemma core tab.

## What people use today

An Indian user today keeps reports in WhatsApp or the phone gallery and asks a chatbot when one is confusing. Free apps already do more than store them.

| Option | What it does | Gap HUX can fill |
| --- | --- | --- |
| [ChatGPT Health](https://www.fortune.com/2026/01/07/openai-launches-chatgpt-health-in-a-push-to-become-a-hub-for-personal-health-data) | Reads records and wellness apps in a separate private space; 230 million people a week ask ChatGPT health questions. Not for diagnosis. | US-only: record links and the Health space [have not reached India](https://www.analyticsinsight.net/news/chatgpt-health-rolls-out-to-us-users-why-india-and-other-regions-still-have-to-wait) (as of July 2026). Answers a question; doesn't remind, track or measure. |
| Any chatbot + a photo | Explains one report on the spot | Forgets it; no trend over years, no reminders, no family view |
| [ABHA / ABDM](https://newsonair.gov.in/over-104-crore-health-records-linked-to-over-93-crore-abha-accounts-says-govt/) | Over 93 crore ABHA accounts, over 104 crore records linked (July 2026) | Records from hospitals, but no daily-life context, no reminders |
| [Eka Care](https://product.eka.care/s/for-patients/medical-records-features) | Free: imports from WhatsApp/email, auto-organises, lab trends, family profiles, AI summary, Apple Health / Health Connect | Already does most of today's Vault. No measured recovery, no wearable-based daily coaching. |
| WhatsApp / gallery | Where most reports already live | Unsearchable, no trends |

The honest read: "scan and store" alone is a solved, free problem. Interpreting one report is a commodity.

## Why HUX and not a chatbot

A chatbot answers once. HUX remembers, measures and acts every day. That is the only defensible line, so every Vault feature should pass it.

| Only HUX can | Why a chatbot can't | Built today? |
| --- | --- | --- |
| Put a lab result next to your own sleep, resting heart rate and steps for the same weeks | It has no daily sensor data in India | Partly: records and Charge exist, not linked |
| Turn a prescription into dose reminders that never name the medicine on the lock screen | It can't schedule anything on your phone | Yes |
| Measure recovery with the camera (joint bend, neck turn, limb size, 3D face) week by week | It can't measure; photos alone drift | Yes |
| Remind you the evening before a follow-up and build the visit PDF | No calendar, no memory of the visit | Yes (reminder + PDF), PDF lacks wearable trends |
| Keep parents' records and medicines on your phone | One account, one person | Yes |
| Work offline, on the phone, read Hindi reports, strip names before any AI help | Cloud-first, sends the raw photo | Yes |

Not a reason to come: "explains your report". Keep the plain-language note, but never lead with it.

## Premortem: it's December 2027 and the Vault failed

The likeliest story: few people found it, those who did scanned two reports and never came back, and one lost phone turned into a 1-star review. Ranked by likelihood × damage:

| # | Why it failed | Likelihood | Early warning | Fix |
| --- | --- | --- | --- | --- |
| 1 | **Nobody found it.** It sits in the avatar (H) menu next to Privacy, not in All features, onboarding, Home or Coach. | High | Under 5% of users open it in 30 days | Entry points where the need shows up (Placement, below) |
| 2 | **Scan once, never return.** A locker gives no reason to reopen. PHR studies find people drop it when they see [no added value or too much effort](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5410160/). | High | Under 2 records per user after 60 days | Value on day one: a prescription becomes reminders; a lab value gets a trend line |
| 3 | **Lost or new phone wipes it.** Files are kept out of phone backups on purpose; export skips images. | Medium | Support tickets, reviews saying "lost my reports" | Encrypted backup the user holds the key to (iCloud Keychain / Google backup of an encrypted file, or a password export) |
| 4 | **"I'll just ask ChatGPT."** Explaining a report is free everywhere and ChatGPT Health may reach India. | Medium, rising | Coach questions about reports but no Vault use | Never compete on explaining; compete on memory, reminders and your own sensor data |
| 5 | **Eka Care / ABHA apps already have hospital records.** Typing in what a hospital already sent feels pointless. | Medium | Users ask "can it pull from ABHA?" | Later: ABHA record pull via ABDM (needs registration). Until then, import from WhatsApp share sheet and PDF. |
| 6 | **A wrong reading hurts trust or safety.** OCR misreads a dose or a unit on a Hindi or handwritten slip. | Medium | Users editing many extracted lines | Already: user confirms each line. Add: show the cropped source next to each line; never auto-schedule an unconfirmed dose |
| 7 | **Too much in one place.** Records, cabinet, body map, mirror, recovery, 3D scan, family: a second app inside the app. | Medium | Low completion inside Vault, confused reviews | Cut Mirror and Body Map from v1 menus; keep them behind Recovery |
| 8 | **Rules catch up.** [DPDP Rules](https://yourstory.com/2025/11/digital-personal-data-protection-dpdp-rules-2025-rollout-over-18-months) phase in over 12–18 months from Nov 2025, with penalties up to Rs 250 crore; result interpretation edges toward a medical device. | Low–medium | Store review flags, legal opinion | Consent per purpose, breach process, no diagnosis wording; CDSCO opinion already on the list |

## Placement

No, the placement isn't right. Today the Vault sits in the avatar menu with settings, so only people who already know about it ever open it. Each job should appear where its need shows up, with the encrypted store shared underneath.

*Diagram: Move the Vault to where each need shows up (Vault placement · today vs proposed)*

Today: two taps deep, beside Privacy\
Proposed: one entry per job\
Avatar (H) menu\
Health Vault · Records · Medicine cabinet · Body Map and Mirror · Recovery check-ins · Doctor summary\
Not on Home, Coach, the + button\
or in All features\
Files kept out of phone backups\
Home · Your day · Dose times from confirmed prescriptions\
Progress · Recovery card · Weekly measured check-ins while active\
\+ button · Add a prescription or report\
Evening before a follow-up · Doctor visit pack: records + 30-day trends\
H menu · Health records · Browse, family, export\
Encrypted store + user-held backup

The menu entry stays, renamed "Health records", for browsing and family. It stops being the only way in.

## What to change

Order by risk removed per day of work:

1. **Encrypted backup and restore** (fixes #3). Without it, every other step builds on sand.
2. **New entry points** (fixes #1): dose times on Home's "Your day"; a Recovery card on Progress; "Add a prescription or report" in the + button; Vault in All features.
3. **Doctor visit pack** (the unique wedge): add 30-day sleep, resting heart rate, steps and Charge trends to the existing doctor-summary PDF; offer it the evening before a follow-up.
4. **Lab value next to daily data**: one chart per repeated lab value (HbA1c, Vitamin D, haemoglobin) with the same months of sleep and steps underneath. Wording: "alongside", never "caused by".
5. **WhatsApp share-sheet import** (fixes #5 for now): share a PDF or photo from WhatsApp straight into HUX.
6. **Rename and slim** (fixes #7): call it "Health records" in the menu; move Mirror and Body Map behind Recovery.
7. **Later:** ABHA record pull via ABDM, once registered.

Measure it: share of users with at least one confirmed prescription (target 15% at 60 days); weekly Recovery check-in rate while a recovery is active; doctor packs made per follow-up.

## Sources

- [Fortune: OpenAI launches ChatGPT Health](https://www.fortune.com/2026/01/07/openai-launches-chatgpt-health-in-a-push-to-become-a-hub-for-personal-health-data), Jan 2026
- [Euronews: ChatGPT Health with medical record integrations](https://euronews.com/2026/01/08/open-ai-launches-dedicated-chatgpt-health-feature-with-medical-record-integrations), Jan 2026
- [Analytics Insight: ChatGPT Health US-only, India waits](https://www.analyticsinsight.net/news/chatgpt-health-rolls-out-to-us-users-why-india-and-other-regions-still-have-to-wait), Jul 2026
- [News On AIR: 104 crore records linked to 93 crore ABHA accounts](https://newsonair.gov.in/over-104-crore-health-records-linked-to-over-93-crore-abha-accounts-says-govt/), Jul 2026
- [Eka Care: medical records features](https://product.eka.care/s/for-patients/medical-records-features) and [AI features](https://product.eka.care/s/for-patients/ai-health-features)
- [Showell 2017: barriers to personal health record use](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5410160/) (34 studies)
- [Lee 2018: self-monitoring and long-term app engagement](https://pmc.ncbi.nlm.nih.gov/articles/PMC6062090) (46% stopped within 18 months; regular self-monitors stayed longer)
- [YourStory: DPDP Rules 2025 rollout](https://yourstory.com/2025/11/digital-personal-data-protection-dpdp-rules-2025-rollout-over-18-months)
- HUX code: app\_shell.dart (menu), vault\_crypto.dart (kept out of backups), vault\_service.dart (export without images)
