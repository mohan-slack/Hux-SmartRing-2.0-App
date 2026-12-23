/// The in-app privacy notice, in ONE place: the first-run consent screen,
/// the Privacy & account screen, and the hosted policy
/// (docs/legal/PRIVACY_POLICY.md) must all say the same thing.
///
/// Written for India's DPDP Act 2023 / DPDP Rules 2025 (itemised data,
/// purpose, how to withdraw, how to complain), Google Play's User Data
/// and Health apps policies, and Apple guideline 5.1. NOT legal advice —
/// have a lawyer review before launch. Bump [noticeVersion] whenever the
/// meaning changes: every user is asked to agree again.
library;

class LegalConfig {
  const LegalConfig._();

  // TODO(before launch): confirm these pages exist and the inbox is monitored.
  static const company = 'Viveon Gizit Private Limited';
  static const appName = 'HUX';
  static const privacyPolicyUrl = 'https://hux.co.in/privacy';
  static const termsUrl = 'https://hux.co.in/terms';
  static const deleteAccountUrl = 'https://hux.co.in/delete-account';

  /// Grievance / privacy contact (DPDP requires one to be published).
  static const privacyEmail = 'privacy@hux.co.in';

  /// Minimum age. Under DPDP, under-18s need verifiable parental
  /// consent; v1 is 18+ only.
  static const minAge = 18;
}

class DataUse {
  /// What data.
  final String what;

  /// Why HUX uses it.
  final String why;

  /// Where it goes.
  final String where;

  /// Only when the user turns the feature on.
  final bool optional;

  const DataUse({required this.what, required this.why, required this.where, this.optional = false});
}

class PrivacyNotice {
  const PrivacyNotice._();

  /// Change this when the notice's meaning changes (forces re-consent).
  // v2: names the AI provider (Groq, USA) and its retention.
  // v3: adds Cycle (period data, on this phone only).
  // v10: Health Vault (scanned records, encrypted on this phone).
  // v11: Vault Body Map pain, Mirror fit and recovery check-ins (camera, on this phone).
  // v12: optional Health Vault lines for the coach; follow-up reminders; family members' records.
  // v13 (also): optional Oura account connection.
  // v13: swelling check-ins — tape-measure sizes, optional swelling photos, Face ID depth-camera face scan (numbers only).
  // v14: Health Vault renamed Health Records; optional password-locked backup file; Face check (mm numbers only).
  static const noticeVersion = '2026-12-v14';

  static const uses = <DataUse>[
    DataUse(
      what: 'Email and sign-in details',
      why: 'To create your account and keep it secure',
      where: 'HUX account service (Supabase)',
    ),
    DataUse(
      what: 'Health readings you allow: steps, walking distance, heart rate, HRV, sleep, SpO₂, calories, breathing rate (and which app sent each)',
      why: 'To show your charge, sleep, trends, streaks and plans',
      where: 'Read from Apple Health / Health Connect and kept on this phone only',
    ),
    DataUse(
      what: 'Oura sleep summaries (HRV, heart rate, breathing rate, sleep times) — only if you connect your Oura account',
      why: 'Oura keeps HRV out of Apple Health; this lets your charge use it',
      where: 'Read by this phone directly from Oura and kept on this phone only. Your Oura sign-in is stored on this '
          'phone; HUX\'s server only exchanges the sign-in code with Oura and keeps nothing',
      optional: true,
    ),
    DataUse(
      what: 'Your answers, journal, meals, water glasses, plans and settings',
      why: 'To personalise the app',
      where: 'On this phone only',
    ),
    DataUse(
      what: 'Sex (for the formula), age, height, weight and activity — only if you set a calorie target',
      why: 'To work out your daily calorie target and a plate that fits',
      where: 'On this phone only. The coach gets only the target number and calories logged today',
      optional: true,
    ),
    DataUse(
      what: 'Period dates, flow and symptoms — only if you turn on Cycle',
      why: 'To show your cycle phase, a likely range for your next period, and scores that compare you with your own same-phase days',
      where: 'On this phone only. The coach gets only the phase word, and only if you allow it in Cycle',
      optional: true,
    ),
    DataUse(
      what: 'Health documents you scan into Health Records (prescriptions, lab and scan reports), '
          'the medicines and results you confirm, their page images, pain ratings, recovery check-in results (joint bend, '
          'neck turn, face measures, swelling sizes you measure with a tape, and swelling photos you choose to take) and Mirror fit numbers — only if you turn on '
          'Health Records. Live camera frames for the Mirror and check-ins are processed on the phone and never recorded. '
          'The face swelling scan (iPhone with Face ID) uses the depth camera\'s face model on the phone and keeps only '
          'three numbers in millimetres; Face check (weekly face scan) keeps a few millimetre numbers the same way (widths, and how full each area of the face is). The face shape itself is never stored or sent. If you add a family member (with their '
          'agreement), their records are kept the same way',
      why: 'To keep your records, remind you about medicines and show lab trends',
      where: 'On this phone only, encrypted, and kept out of phone backups. You can save a password-locked backup file '
          'yourself; HUX never sees the password. Turning Health Records off deletes it all',
      optional: true,
    ),
    DataUse(
      what: 'The text of a scanned document, with names, phone numbers and ID numbers removed — only if you turn on AI help in Health Records',
      why: 'To fill in lines HUX could not read',
      where: 'HUX server, then Groq Inc. (AI provider, USA). Text only, never images; '
          'neither stores it (Groq zero data retention)',
      optional: true,
    ),
    DataUse(
      what: 'A short summary of your numbers, any coach notes you add, your coach messages, and — only if you allow it '
          'in Health Records — a few lines from it (medicines you take, results outside range, injured parts, pain)',
      why: 'To answer you in the HUX coach',
      where: 'HUX server, then Groq Inc. (AI provider, USA) to write the reply. Neither stores it '
          '(Groq zero data retention) — your chat stays on this phone',
      optional: true,
    ),
    DataUse(
      what: 'Meal photos you choose to analyse',
      why: 'To estimate protein and calories',
      where: 'HUX server, then Groq Inc. (AI provider, USA). Location data is removed first; '
          'neither stores the photo (Groq zero data retention)',
      optional: true,
    ),
    DataUse(
      what: 'Food names you ask HUX to look up',
      why: 'To estimate dishes not in HUX\'s food list (only when you tap Estimate)',
      where: 'HUX server, then Groq Inc. (AI provider, USA). Only the typed food words; '
          'neither stores them (Groq zero data retention)',
      optional: true,
    ),
    DataUse(
      what: 'What you say when you log a meal by voice',
      why: 'To turn speech into a meal entry (only while the mic sheet is open)',
      where: "Your phone's speech service (Google on Android, Apple on iPhone). HUX keeps the words, never audio",
      optional: true,
    ),
    DataUse(
      what: 'The city you pick (not GPS)',
      why: 'For air-quality and heat alerts',
      where: 'HUX server, then Open-Meteo (weather service, Switzerland). Only the city\'s map point; '
          'Open-Meteo never sees who you are (one shared answer per city for an hour)',
      optional: true,
    ),
    DataUse(
      what: 'A coach reply you report, and the question before it',
      why: 'To review and improve the coach',
      where: 'HUX server, kept for 90 days',
      optional: true,
    ),
    DataUse(
      what: 'A daily count of coach, food-estimate, air and document-reading requests',
      why: 'Fair-use limit',
      where: 'HUX server, kept for 7 days',
      optional: true,
    ),
  ];

  static const neverDone = <String>[
    'No ads, and your data is never sold.',
    'Health data is never used for advertising or credit/insurance decisions.',
    'No GPS location, contacts or microphone.',
  ];

  static const rights = <String>[
    'See and download a copy of your data (Privacy & account → Download my data).',
    'Turn off the coach, meal photos or alerts at any time — the feature simply stops.',
    'Delete everything on this phone, or delete your account, from inside the app.',
    'Questions or complaints: write to ${LegalConfig.privacyEmail}. If we can\'t resolve it, '
        'you may complain to the Data Protection Board of India.',
  ];
}
