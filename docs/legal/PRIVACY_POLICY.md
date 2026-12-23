# HUX Privacy Policy

> **DRAFT — needs review by a qualified Indian lawyer before publishing.**
> Publish at https://hux.co.in/privacy. Keep it in step with
> `lib/core/legal/privacy_notice.dart` (the in-app notice). When the meaning
> changes, bump `PrivacyNotice.noticeVersion` so users agree again.

**Last updated:** 02-12-2026

**Who we are:** HUX is an app by **Viveon Gizit Private Limited** ("HUX", "we"),
[REGISTERED ADDRESS], India. Contact: **support@hux.co.in**.

HUX is a wellness app. It is **not a medical device** and does not diagnose,
treat or prevent any disease.

## 1. Summary

- Your health readings stay **on your phone**. HUX's servers do not store them.
- Optional features (AI coach, meal-photo analysis, air & heat alerts) send only
  what they need, and only after you turn them on.
- No ads. We never sell your data, and we never use health data for advertising
  or for credit, insurance or employment decisions.
- You can download your data, turn features off, or delete your account inside the app.

## 2. What we use, why, and where it goes

| Data | Why | Where it goes | Required? |
|---|---|---|---|
| Email address and sign-in details (email/password, Google or Apple sign-in) | Create and secure your account | HUX account service, hosted on Supabase | Yes |
| Health readings you allow: steps, heart rate, heart-rate variability, sleep and sleep stages, blood oxygen, active calories, breathing rate | HUX Charge, sleep, trends, streaks, plans | Read from Apple Health (HealthKit) or Android Health Connect; stored **only on your phone** | Yes, for the core features |
| Your onboarding answers, journal tags, meals, plan progress, settings | Personalise the app | **Only on your phone** | No |
| Cycle (only if you turn it on): period dates, flow and symptoms you log, and past period dates you choose to import from Apple Health / Health Connect | Show your cycle phase, a likely range for your next period, phase tips, and compare your scores with your own same-phase days | **Only on your phone.** Never in share cards. If you allow it in Cycle settings, the coach receives only the phase name (e.g. "Luteal") — never dates or symptoms | No |
| Health Records (only if you turn it on): prescriptions, lab reports, X-ray / scan reports and other health documents you scan or type in, the medicines and results you confirm, and the page images | Keep your records, remind you about medicines, show each lab test over time | **Only on your phone**, encrypted (AES-256, key in the phone's secure key store), excluded from phone backups. You can save a password-locked backup file yourself (HUX never sees the password). Turning Health Records off deletes everything in it | No |
| Health Records recovery check-ins (only if you use them): joint-bend and face measures from the live camera, swelling sizes you type in from a tape measure, optional swelling photos you take of a limb, and on iPhones with Face ID a face swelling scan from the depth camera | Show your recovery week by week against week 1 | Camera and depth frames are processed **on your phone** and never recorded. Only the resulting numbers (degrees, cm, mm) and any swelling photo you choose to take are kept, encrypted, in Health Records (photos have location and other EXIF data removed). Face data from the Face ID camera is never stored, never sent and never used for identification or advertising | No |
| Face check (only if you use it, iPhone with Face ID): a weekly 3-second depth-camera scan | Show how your cheek width, jaw width and the fullness of nine face areas change week to week, in millimetres, as numbers and a colour map on a model head (Google's GNM average head, not your face) | Processed **on your phone**. Only those numbers per scan are kept, encrypted, in Health Records. The face shape is never stored, never sent and never used for identification or advertising | No |
| Face model download (only if you choose it in a nose-line or face-balance check-in): HUX downloads a 33 MB face-point model (Google GNM, open source) from HUX's own storage once | Steadier face check-ins on Android and iPhone | The download sends **no health data and nothing about you** beyond a normal web request. The model runs **on your phone**; camera frames are never recorded, saved or sent, and only the resulting numbers are kept, encrypted, in Health Records. The file is checked before use and can be cleared with the app's cache | No |
| Circles (only if you start or join one): your display name in each Circle, the Circles you're in, the walks and workouts you finish (their name and time, e.g. "Full body A, 8:40 PM"), goal progress if you share it, and the reactions you send | Let 2–6 people you invite with a code cheer each other on | Stored on the HUX account service (Supabase), visible only to the members of that Circle. Never health records, medicines, Face check, cycle, sleep, heart or any other health reading. Adults (18+) only | No |
| Calendar busy times (only if you turn on "Find a free time in my calendar"): the start and end of today's events | Suggest when your walk or workout fits your day | Read on your phone each time Home opens and kept only in memory. Never event names, places, notes or who is invited. Never stored, never sent to HUX servers or anyone else | No |
| Run distance (only during a running plan, if you allow location): GPS is used while the run screen is open to work out distance, pace and a time per kilometre | Show how far and how fast you ran | Kept **only on your phone**, as totals (distance, time, kilometre splits). Your route and where you ran are never saved and never sent anywhere | No |
| Oura account connection (only if you connect it): nightly HRV, heart rate, breathing rate and sleep times from your Oura account | Oura does not share HRV with Apple Health; this lets your Charge use it | Read by your phone **directly from Oura** and kept **only on your phone**. Your Oura sign-in tokens are stored in your phone's secure key store. HUX's server only exchanges the one-time sign-in code with Oura using HUX's app secret and stores nothing. Disconnect any time in Data sources | No |
| WHOOP account connection (only if you connect it): nightly HRV, breathing rate, skin temperature and sleep times from your WHOOP account | WHOOP keeps most night data out of the phone's health app; this lets your Charge use your HRV | Read by your phone **directly from WHOOP** and kept **only on your phone**. Your WHOOP sign-in tokens are stored in your phone's secure key store. HUX's server only exchanges the one-time sign-in code with WHOOP using HUX's app secret and stores nothing. Never used to train any AI model. Disconnect any time in Data sources | No |
| Ultrahuman account connection (only if you connect it): nightly HRV, sleep stages, breathing rate and sleep times from your Ultrahuman account | Lets your Charge use your Ring AIR data | Read by your phone **directly from Ultrahuman** and kept **only on your phone**. Your Ultrahuman sign-in tokens are stored in your phone's secure key store. HUX's server only exchanges, refreshes and revokes sign-in tokens using HUX's app secret and stores nothing. Disconnect any time in Data sources; that also revokes HUX's access at Ultrahuman | No |
| Health Records AI help (only if you turn it on): the **text** of a scanned document, after names, phone numbers, email addresses and ID numbers are removed on your phone | Fill in lines HUX could not read | Sent to HUX's server and to our AI provider (Groq Inc., USA). **Never images. Not stored by HUX.** You check every line before it is saved | No |
| AI coach: your messages plus a short summary (goals, diet, HUX Charge, steps vs goal, sleep duration, streak, protein, time of day, and your cycle phase only if you allow it) | Answer your questions | Sent to HUX's server and to our AI provider (Groq) to write a reply. **Not stored by HUX.** Your chat history stays on your phone. | No — only after you agree in the coach |
| Meal photos you choose to analyse, plus an optional description | Estimate calories and protein | Location and other hidden photo details (EXIF) are removed on your phone first. Sent to HUX's server and to our AI provider (Groq Inc., USA). **Not stored by HUX.** | No — only after you agree |
| The city you pick (not GPS) | Air-quality and heat alerts | Its coordinates go to Open-Meteo (weather service) | No |
| A daily count of coach messages, linked to your account ID | Fair-use limit | HUX server; deleted after 7 days | Only if you use the coach |
| A coach reply you report, the question before it, and the reason | Review and improve the coach | HUX server, linked to your account ID; deleted after 90 days | Only if you report a reply |

We do **not** collect GPS location, contacts, microphone audio, or advertising IDs.

Cycle estimates are for general wellness. They are **not** a method of contraception or a diagnosis.

HUX keeps and explains your health records. It does **not** diagnose, read X-ray or scan images, or set or change any medicine dose.

Health readings, cycle data, Health Records records, meals and your journal are stored **on your phone only**, in app storage that is excluded from iCloud and Google backups.

## 3. Apple Health and Health Connect

HUX only reads the data types you allow, and you can change this at any time
in Apple Health or Health Connect settings. Data from Apple Health and Health
Connect is used **only** to provide HUX's features to you. It is never used for
advertising, never sold, and never shared with third parties except as described
in section 2 for features you turn on. HUX's use of data received from Health
Connect follows the Health Connect Permissions policy, including its Limited Use
requirements.

## 4. Service providers (processors)

| Provider | What for | Data |
|---|---|---|
| Supabase | Account sign-in and HUX's server functions | Email, sign-in identifiers, coach message count, reported replies |
| Groq | AI coach replies and meal-photo estimates | Coach messages and summary; meal photos |
| Open-Meteo | Weather and air quality | City coordinates |
| Google / Apple | Sign in with Google / Apple (if you choose it) | As set by your Google/Apple account |

[CONFIRM WITH LAWYER: data-processing terms, where each provider stores and
processes data (cross-border transfer), and each provider's retention period.]

## 5. How long we keep data

- **On your phone:** until you delete it in the app or uninstall HUX.
- **Your account:** until you delete it. Deletion is immediate. Backups held by
  our hosting provider expire within [X] days.
- **Coach message counts:** 7 days.
- **Reported coach replies:** 90 days.
- **Circles:** your updates stay until you leave the Circle or delete your
  account (both delete them at once), and at most 90 days.
- **Join codes:** 10 minutes, or until used.
- **Coach messages and meal photos:** HUX does not store them. Our AI provider,
  Groq Inc. (USA), processes them only to produce the reply and does not keep
  them: we have turned on Groq's Zero Data Retention setting for HUX, so
  inputs and outputs are not stored or logged by Groq.

## 6. Your rights (DPDP Act 2023)

You can:

- **Get a copy** of your data: Privacy & account → *Download my data*.
- **Correct** your answers and settings in the app at any time.
- **Withdraw consent:** turn off the coach, meal photos or alerts. Turning off the
  coach also deletes your chat. Withdrawing consent stops future processing but
  does not affect processing already done.
- **Erase:** Privacy & account → *Delete data on this phone* or *Delete account*.
  You can also request deletion at https://hux.co.in/delete-account.
- **Nominate** someone to exercise these rights if you die or become unable to.
  Email us.
- **Complain:** email **support@hux.co.in**. We reply within [X] days. If we don't
  resolve it, you may complain to the **Data Protection Board of India**.

## 7. Age

HUX is for people aged **18 and over**. We do not knowingly process children's
data. If you think a child has used HUX, email us and we will delete the data.

## 8. Security

- Connections to our servers use encryption (HTTPS).
- API keys for AI services are kept on our server, never in the app.
- Each account can only reach its own server data.
- Data on your phone is protected by your phone's own lock and encryption.

If a personal data breach affects you, we will tell you and the Data Protection
Board as the law requires.

## 9. Changes

If we change how we use your data, we will update this page and ask you to agree
again in the app.

## 10. Contact and grievance officer

Mohan Reddy, Grievance Officer, Viveon Gizit Private Limited — **support@hux.co.in**,
Electronic City, Bengaluru, Karnataka 560100.
