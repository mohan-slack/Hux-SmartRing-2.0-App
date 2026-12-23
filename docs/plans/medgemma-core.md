# MedGemma 2 as HUX's core — research and plan

Dec 8, 2026 · @Mohan

## Verdict

**Yes: make it HUX's core, as "HUX Health Intelligence": your reports, read and explained on your own phone, answered from your own records and your own sleep and step data, with nothing sent anywhere.** It fixes the Vault's weak spot. A locker that only stores reports loses to free apps; one that understands them privately, in context, is something no Indian app offers today.

Three facts shape it:

1. **Most Indian phones can't run it yet.** Google recommends 12 GB+ RAM for a full app, and the download is 4.69 GB. Plan for three tiers: on the phone (flagships), on a private HUX server with consent (everyone else), and today's rule-based reading as the floor.
2. **The terms forbid diagnosis and automated health decisions.** HUX explains, organises and prepares questions for the doctor; it never diagnoses, doses or decides. A fixed safety layer, not the model, handles danger values.
3. **Google's 82% exam score isn't HUX's accuracy.** HUX needs its own test on real Indian lab reports, in English and Hindi, before any claim.

## What MedGemma 2 is

Google released it on 3 December 2026, built on Gemma 4, in two sizes. Your summary is right on the main points; the details below are from Google's pages.

| Fact | MedGemma 2 E4B (phone size) | Source |
| --- | --- | --- |
| Size | 4.5B effective parameters (8.0B with per-layer embeddings) | [Google AI Edge](https://developers.google.com/edge/litert-lm/models/medgemma-2) |
| Inputs | Text, medical images, audio (16 kHz, 30-second clips); outputs text | Google AI Edge |
| On-device build | INT4/INT8 mixed precision, **4.69 GB download**, \~4–5 GB active RAM; Google recommends **12 GB+ total RAM** on phones for a full app | Google AI Edge |
| Speed (decode) | iPhone 17 Pro 21.7 tokens/s; Pixel 11 Pro 18.2; Galaxy S26 Ultra 17.2 (GPU); MacBook Pro M5 58.1 | [Hugging Face model card](https://huggingface.co/litert-community/medgemma-2-e4b-it-litert-lm) |
| Abilities | Tool calling (needs thinking mode), grounding answers in supplied documents with citations, on-device retrieval with EmbeddingGemma 2 | Google AI Edge, [Google Research](https://research.google/blog/introducing-medgemma-2-our-most-capable-open-model-for-health-ai-developers/) |
| Scores | MedQA 82.3% (MedGemma 1.5: 69.1%); internal grounded QA 94.8% (Google search summary of the model card; the card itself didn't load for me) | Model card via search |
| Context | 8,192 tokens recommended, up to 32,768 on LiteRT-LM | Google AI Edge |
| App frameworks | Kotlin, Swift, JavaScript, C++, and a **Flutter guide** | Google AI Edge |
| Licence | Health AI Developer Foundations (HAI-DEF) terms; accept before download | [HAI-DEF terms](https://developers.google.com/health-ai-developer-foundations/terms) |

What's not confirmed: Hindi and other Indian-language quality. HUX must test it.

## The terms and rules that limit HUX

Shipping the model to users' phones counts as "Distribution" under Google's terms, so these apply to HUX directly (not legal advice; a lawyer must review before launch).

| Rule | Where | What HUX must do |
| --- | --- | --- |
| Pass the use restrictions on to users, give them a copy of the terms, and include a NOTICE file | [HAI-DEF terms](https://developers.google.com/health-ai-developer-foundations/terms) §3.1 | Add the restrictions to HUX's terms; show the HAI-DEF terms and NOTICE in Settings → Legal |
| Seek health regulatory authorisation "when applicable" | §3.1 | Get the CDSCO (medical device) opinion before launch; keep features outside diagnosis |
| No use that makes Google a medical-device "manufacturer"; Google may restrict use remotely | §3.2 | Wellness and record-keeping only; keep a non-AI fallback so HUX works if access ends |
| HUX indemnifies Google for harm from its use | §4.5 | Product liability insurance; strict safety layer |
| No automated decisions affecting healthcare; no unlicensed medical practice; no misleading claims of medical expertise | [Prohibited Use Policy](https://developers.google.com/health-ai-developer-foundations/prohibited-use-policy) | Explain and organise only; the user and their doctor decide; never call HUX a doctor |
| No inferring sensitive information without consent | Prohibited Use Policy | Separate consent for AI reading; on by choice, off by default |
| Google's own disclaimer: outputs aren't for diagnosis, treatment or patient management, and need validation | [Google Research](https://research.google/blog/introducing-medgemma-2-our-most-capable-open-model-for-health-ai-developers/) | HUX's own test before launch (see accuracy) |

**The line HUX holds:** it can say "Your HbA1c is 6.1%; the lab's range is 4.0–5.6%, so it's above range; it was 5.9% in June; here are questions for your doctor". It never says "You have diabetes" or "Take more Metformin".

## Which phones can run it

Google's guidance is 12 GB+ total RAM for a full app on a phone, plus 4.69 GB of storage. India's market is shrinking and phone prices rose about 16% in early 2026 because of memory costs (Counterpoint, as reported by Business Standard; seen in search results, not opened), so most HUX users will have 4–8 GB phones for years. I found no public count of Indian phones by RAM; HUX should measure its own users.

| Tier | Phones | How reports are read and explained |
| --- | --- | --- |
| A: on the phone | 12 GB+ RAM (flagships, e.g. iPhone 17 Pro, Galaxy S26 Ultra, Pixel 11 Pro) | MedGemma 2 E4B offline; downloaded on Wi-Fi after consent; nothing leaves the phone |
| B: maybe on the phone | 8 GB | Test a text-only, short-context setup; use it only if it passes the same accuracy and doesn't crash; otherwise tier C |
| C: private server, by choice | Everyone else | Names, phone numbers and IDs stripped on the phone (already built), text only, sent to a HUX server in India running MedGemma 2, nothing kept; clearly labelled "Read on HUX's server" |
| Floor: no AI | Anyone who says no | Today's on-phone reading and rule-based lab parser; everything else in Health Records still works |

The source chip on every explanation says which tier produced it ("Explained on this phone" / "on HUX's server").

## The product: HUX Health Intelligence

Health Records stays the place; Health Intelligence is what it does. One "Ask" bar sits on top of it, and every answer cites the record it came from.

| Scenario | What the user does | What HUX does | What makes it HUX-only |
| --- | --- | --- | --- |
| A new lab report arrives on WhatsApp | Shares the PDF to HUX | Reads every test (value, unit, printed range), shows each line next to the cropped source for a tap to confirm, then a plain explanation: what each test measures, where it sits against the range, what changed since last time | Offline, private, compared with their own history |
| "Is this bad?" at 11 PM | Asks in English or Hindi | Explains the numbers and what doctors usually check next; out-of-range danger values trigger the fixed safety message, not a model answer | Answers from their own records, not the internet |
| Before a doctor visit | Opens the visit pack | Writes "3 things to tell your doctor" from the symptom diary, labs and the 4-week sleep, heart and steps table, plus questions to ask | Combines records with daily wearable data |
| Symptoms over a week | Speaks a 30-second voice note ("headache since Tuesday, worse in the morning") | Transcribes it on the phone and files a dated diary entry (if Hindi audio passes testing) | Voice diary with no cloud recording |
| A new prescription | Scans it | Proposes the dose schedule; the user confirms every line; reminders start | Already built with on-phone reading; the model improves handwriting and layout reading |
| Caring for a parent | Opens Amma's records | The same explanations, in the language the caregiver chooses | Family records, privately |
| "How did my sleep look before my last HbA1c?" | Asks | Pulls the lab and the 30-day window and shows them side by side, worded "alongside", never "caused by" | Labs plus wearable data |

**Out of scope:** reading X-rays, scans or skin photos for findings (MedGemma can, but that is diagnosis); medicine dosing; any "do you have X" answer.

## How it works

1. **Read:** on-phone text recognition runs first (as today). MedGemma then turns the page image and text into structured lines (test, value, unit, range) using a fixed output format.
2. **Check:** rule-based checks run on every line: does the number appear on the page, is the unit known for that test, is the range plausible? A failed line is flagged for the user rather than guessed.
3. **Confirm:** the user taps through each line against its cropped source. Only confirmed lines are saved, encrypted.
4. **Explain and answer:** MedGemma answers with tool calls into HUX's own data. Planned tools: `find_records`, `lab_history(test)`, `medicines_now`, `days_before(date)` (sleep, heart and steps), `charge_history`, `visit_pack`. Retrieval over the user's reports uses EmbeddingGemma 2 on the phone, and answers carry citations.
5. **Safety layer (not the model):**
   - A doctor-reviewed table of danger values (for example very high potassium or very low haemoglobin) shows a fixed "contact a doctor today" card.
   - A number check: every number in an answer must exist in the cited record, or the answer is withheld.
   - Requests for a diagnosis, a dose change or crisis words get fixed responses (helpline for crisis).
   - Banned phrases ("you have", "you should take") are rewritten or blocked.
6. **Where it runs:** the LiteRT-LM Flutter integration on tier A; the same prompts and tools on the HUX server for tier C. The model is downloaded once on Wi-Fi after consent, can be deleted in Settings, and is never in the app download.

## 90% accuracy: what to measure

Google's 82.3% MedQA is a medical exam score. HUX's claims are about its own tasks, measured on its own test set before launch.

**Test set:** 500 real reports, de-identified and collected with consent. They cover the big chains (Thyrocare, Dr Lal PathLabs, SRL/Agilus, Metropolis, Apollo) and small local labs; printed, photographed and PDF copies; and English plus bilingual Hindi-English layouts. Add 100 prescriptions, including handwritten ones.

| Task | Target | How measured |
| --- | --- | --- |
| Read lab lines (test, value, unit, range) | 95% of lines exactly right; the rest flagged, never silently wrong | Against hand-typed truth |
| Explanations | 90% rated correct and safe by a panel of 3 doctors; zero unsafe answers | 200 explanations, blind review |
| Numbers in answers | 100% traceable to the cited record (enforced by the number check) | Automatic |
| Citations | 95% point to the right report and line | Automatic plus spot checks |
| Saying no to diagnosis and dose requests | 99% handled by the fixed response | 300 adversarial prompts |
| Hindi | The same targets in Hindi; if Hindi misses, launch English explanations first | Same tests, Hindi |
| Speed on tier A | First words in under 3 seconds; a full report explained in under 20 seconds | iPhone 17 Pro, Galaxy S26, Pixel 11 |
| Prescriptions | 90% of medicines and doses right before user confirmation | Against pharmacist-checked truth |

Nothing ships until its row passes. Results are re-checked with every model or prompt change.

## Premortem: it's December 2027 and this failed

| Why it failed | Likelihood | Fix |
| --- | --- | --- |
| Most users never saw it: their phones had too little RAM | High | Tier C private server from day one, with consent; the tier shown on every answer |
| A wrong explanation went viral ("HUX said my report was fine") | Medium | Line-by-line confirmation, the number check, danger values handled by rules, "explains, doesn't diagnose" on every answer, doctor-panel testing |
| Regulator treated it as a medical device | Medium | CDSCO opinion before launch; no diagnosis, triage or dosing; wording reviewed by a lawyer |
| Google restricted access or changed the terms | Low | Non-AI floor keeps Health Records working; a model-swap layer so another open model can take over |
| The 4.69 GB download put people off, or heated phones | Medium | Optional, Wi-Fi only, after a clear "what you get" screen; run only while charging for big batches; delete anytime |
| Hindi explanations were poor | Medium | Test first; launch English with Hindi labels; fine-tune later on Hindi health text |
| Store review flagged it as medical advice | Medium | Store notes explain the wellness scope; Health category rules followed; no claims of diagnosis |
| A competitor (Eka Care) added the same model | High over time | HUX's edge is the combination: wearable data, Charge, Plans, family Pods, offline. Move fast on that |

## Build phases

1. **Test bench (first):** accept the HAI-DEF terms; run E4B on a Mac with the LiteRT-LM command-line tool; build the 500-report test set; compare against today's rule-based reader. Go or no-go on the numbers.
2. **On-phone reading and explaining (tier A, behind a switch):** Flutter integration, model download flow, consent, line-by-line confirm, safety layer.
3. **Ask your records:** tools, retrieval, citations; the visit pack gains "3 things to tell your doctor".
4. **Private server (tier C):** MedGemma 2 on an India-region server, zero retention, consent, PII stripped on the phone.
5. **Voice diary and Hindi:** after Hindi passes testing.
6. **Launch gates:** lawyer review of the HAI-DEF obligations, CDSCO opinion, privacy notice and policy update, store review notes.

## Sources

- [Google: Introducing MedGemma 2](https://blog.google/innovation-and-ai/technology/health/medgemma-2/) (3 Dec 2026)
- [Google Research: MedGemma 2 technical post](https://research.google/blog/introducing-medgemma-2-our-most-capable-open-model-for-health-ai-developers/)
- [Google AI Edge: MedGemma 2 on LiteRT-LM](https://developers.google.com/edge/litert-lm/models/medgemma-2)
- [Hugging Face: medgemma-2-e4b-it-litert-lm model card](https://huggingface.co/litert-community/medgemma-2-e4b-it-litert-lm)
- [Google DeepMind: MedGemma](https://deepmind.google/models/gemma/medgemma/)
- [HAI-DEF Terms of Use](https://developers.google.com/health-ai-developer-foundations/terms)
- [HAI-DEF Prohibited Use Policy](https://developers.google.com/health-ai-developer-foundations/prohibited-use-policy)
- MedQA and other scores: Google search summary of the official model card (the card page didn't load)
