/// Daily Wisdom: verses of the Bhagavad Gita, with a plain-English
/// meaning and one small action for today. Pure Dart.
///
/// Rules (HUX's, not negotiable):
///  * The verses are the Gita's own words, quoted as they stand. Krishna
///    never "says" anything else; HUX's own suggestion is shown apart, as
///    HUX's ("Today's action"), never as scripture.
///  * The Sanskrit is given in Devanagari and in IAST. The English is a
///    plain meaning written for HUX and should be checked by a Sanskrit
///    scholar before release (docs/mind/gita_review.md).
///  * No health claims are made from a verse.
library;

/// Where today's action leads in the app.
enum WisdomLink { breathing, plans, bedtime, none }

/// "How are you feeling?" choices; each maps to one verse.
enum Feeling { angry, anxious, low, cantSleep, restless, overwhelmed }

extension FeelingLabel on Feeling {
  String get label => switch (this) {
        Feeling.angry => 'Angry',
        Feeling.anxious => 'Anxious',
        Feeling.low => 'Low',
        Feeling.cantSleep => "Can't sleep",
        Feeling.restless => 'Restless mind',
        Feeling.overwhelmed => 'Overwhelmed',
      };

  String get tag => name;
}

class GitaVerse {
  final int chapter;
  final int verse;
  final String devanagari;
  final String iast;

  /// Plain-English meaning (HUX's rendering; see the review file).
  final String meaning;

  /// "rest" = suits a low day; feeling names (Feeling.tag) it answers.
  final Set<String> tags;

  /// HUX's suggestion for today (not part of the verse).
  final String action;
  final WisdomLink link;

  const GitaVerse({
    required this.chapter,
    required this.verse,
    required this.devanagari,
    required this.iast,
    required this.meaning,
    this.tags = const {},
    required this.action,
    required this.link,
  });

  /// "Bhagavad Gita 2.47".
  String get ref => 'Bhagavad Gita $chapter.$verse';
  String get id => '$chapter.$verse';
}

const gitaVerses = <GitaVerse>[
  GitaVerse(
    chapter: 2,
    verse: 14,
    devanagari: 'मात्रास्पर्शास्तु कौन्तेय शीतोष्णसुखदुःखदाः ।\nआगमापायिनोऽनित्यास्तांस्तितिक्षस्व भारत ॥ २.१४ ॥',
    iast: 'mātrā-sparśās tu kaunteya śītoṣṇa-sukha-duḥkha-dāḥ\nāgamāpāyino \'nityās tāṁs titikṣasva bhārata',
    meaning: 'Contact of the senses with the world brings cold and heat, pleasure and pain. These come and go; they do not last. Bear them patiently, Arjuna.',
    tags: {'rest', 'low'},
    action: 'Hot, tired or out of sorts? Do today\'s session anyway, gently.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 2,
    verse: 47,
    devanagari: 'कर्मण्येवाधिकारस्ते मा फलेषु कदाचन ।\nमा कर्मफलहेतुर्भूर्मा ते सङ्गोऽस्त्वकर्मणि ॥ २.४७ ॥',
    iast: 'karmaṇy evādhikāras te mā phaleṣu kadācana\nmā karma-phala-hetur bhūr mā te saṅgo \'stv akarmaṇi',
    meaning: 'Your right is to the work alone, never to its fruits. Do not let the fruit be your reason to act, and do not hold on to doing nothing.',
    tags: {'overwhelmed'},
    action: 'Do today\'s session for its own sake. Don\'t check the numbers until tomorrow.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 2,
    verse: 48,
    devanagari: 'योगस्थः कुरु कर्माणि सङ्गं त्यक्त्वा धनञ्जय ।\nसिद्ध्यसिद्ध्योः समो भूत्वा समत्वं योग उच्यते ॥ २.४८ ॥',
    iast: 'yoga-sthaḥ kuru karmāṇi saṅgaṁ tyaktvā dhanañjaya\nsiddhy-asiddhyoḥ samo bhūtvā samatvaṁ yoga ucyate',
    meaning: 'Steady in yoga, do your work, Arjuna, letting go of attachment, the same in success and failure. This evenness is called yoga.',
    tags: {},
    action: 'Finish today\'s session, whatever the pace. Fast or slow, it counts the same.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 2,
    verse: 50,
    devanagari: 'बुद्धियुक्तो जहातीह उभे सुकृतदुष्कृते ।\nतस्माद्योगाय युज्यस्व योगः कर्मसु कौशलम् ॥ २.५० ॥',
    iast: 'buddhi-yukto jahātīha ubhe sukṛta-duṣkṛte\ntasmād yogāya yujyasva yogaḥ karmasu kauśalam',
    meaning: 'One whose understanding is steady leaves behind both good and bad deeds here. So give yourself to yoga: yoga is skill in action.',
    tags: {},
    action: 'Do one thing well today: your session, with full attention.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 2,
    verse: 56,
    devanagari: 'दुःखेष्वनुद्विग्नमनाः सुखेषु विगतस्पृहः ।\nवीतरागभयक्रोधः स्थितधीर्मुनिरुच्यते ॥ २.५६ ॥',
    iast: 'duḥkheṣv anudvigna-manāḥ sukheṣu vigata-spṛhaḥ\nvīta-rāga-bhaya-krodhaḥ sthita-dhīr munir ucyate',
    meaning: 'One whose mind is not shaken in sorrow, who does not crave in joy, free of passion, fear and anger, is called a sage of steady mind.',
    tags: {'anxious'},
    action: 'When something goes wrong today, take two minutes of slow breathing before you act.',
    link: WisdomLink.breathing,
  ),
  GitaVerse(
    chapter: 2,
    verse: 62,
    devanagari: 'ध्यायतो विषयान्पुंसः सङ्गस्तेषूपजायते ।\nसङ्गात्सञ्जायते कामः कामात्क्रोधोऽभिजायते ॥ २.६२ ॥',
    iast: 'dhyāyato viṣayān puṁsaḥ saṅgas teṣūpajāyate\nsaṅgāt sañjāyate kāmaḥ kāmāt krodho \'bhijāyate',
    meaning: 'Dwelling on the objects of the senses, a person grows attached to them. From attachment comes desire, and from desire comes anger.',
    tags: {},
    action: 'Notice one craving today and let it pass with two minutes of breathing.',
    link: WisdomLink.breathing,
  ),
  GitaVerse(
    chapter: 2,
    verse: 63,
    devanagari: 'क्रोधाद्भवति सम्मोहः सम्मोहात्स्मृतिविभ्रमः ।\nस्मृतिभ्रंशाद्बुद्धिनाशो बुद्धिनाशात्प्रणश्यति ॥ २.६३ ॥',
    iast: 'krodhād bhavati sammohaḥ sammohāt smṛti-vibhramaḥ\nsmṛti-bhraṁśād buddhi-nāśo buddhi-nāśāt praṇaśyati',
    meaning: 'From anger comes confusion; from confusion, the memory wavers; when memory fails, understanding is lost; and when understanding is lost, a person is ruined.',
    tags: {'angry'},
    action: 'Angry? Breathe for two minutes before you reply to anyone.',
    link: WisdomLink.breathing,
  ),
  GitaVerse(
    chapter: 3,
    verse: 8,
    devanagari: 'नियतं कुरु कर्म त्वं कर्म ज्यायो ह्यकर्मणः ।\nशरीरयात्रापि च ते न प्रसिद्ध्येदकर्मणः ॥ ३.८ ॥',
    iast: 'niyataṁ kuru karma tvaṁ karma jyāyo hy akarmaṇaḥ\nśarīra-yātrāpi ca te na prasiddhyed akarmaṇaḥ',
    meaning: 'Do your duty, for action is better than inaction. Even the upkeep of your body would not be possible without action.',
    tags: {},
    action: 'Move today, even if it is only a ten-minute walk.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 3,
    verse: 21,
    devanagari: 'यद्यदाचरति श्रेष्ठस्तत्तदेवेतरो जनः ।\nस यत्प्रमाणं कुरुते लोकस्तदनुवर्तते ॥ ३.२१ ॥',
    iast: 'yad yad ācarati śreṣṭhas tat tad evetaro janaḥ\nsa yat pramāṇaṁ kurute lokas tad anuvartate',
    meaning: 'Whatever a leading person does, others follow. Whatever standard they set, the world goes by it.',
    tags: {},
    action: 'Do your session where your family can see it, or invite someone to walk with you.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 3,
    verse: 35,
    devanagari: 'श्रेयान्स्वधर्मो विगुणः परधर्मात्स्वनुष्ठितात् ।\nस्वधर्मे निधनं श्रेयः परधर्मो भयावहः ॥ ३.३५ ॥',
    iast: 'śreyān sva-dharmo viguṇaḥ para-dharmāt sv-anuṣṭhitāt\nsva-dharme nidhanaṁ śreyaḥ para-dharmo bhayāvahaḥ',
    meaning: 'Better your own duty, even done imperfectly, than another\'s duty done well. Better to end in your own duty; another\'s duty brings fear.',
    tags: {},
    action: 'Follow your own plan today. Don\'t compare yourself with anyone else\'s numbers.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 6,
    verse: 5,
    devanagari: 'उद्धरेदात्मनात्मानं नात्मानमवसादयेत् ।\nआत्मैव ह्यात्मनो बन्धुरात्मैव रिपुरात्मनः ॥ ६.५ ॥',
    iast: 'uddhared ātmanātmānaṁ nātmānam avasādayet\nātmaiva hy ātmano bandhur ātmaiva ripur ātmanaḥ',
    meaning: 'Lift yourself up by your own effort; do not let yourself sink. For you alone are your own friend, and you alone are your own enemy.',
    tags: {'low'},
    action: 'Start one small thing you have been putting off: today\'s session.',
    link: WisdomLink.plans,
  ),
  GitaVerse(
    chapter: 6,
    verse: 6,
    devanagari: 'बन्धुरात्मात्मनस्तस्य येनात्मैवात्मना जितः ।\nअनात्मनस्तु शत्रुत्वे वर्तेतात्मैव शत्रुवत् ॥ ६.६ ॥',
    iast: 'bandhur ātmātmanas tasya yenātmaivātmanā jitaḥ\nanātmanas tu śatrutve vartetātmaiva śatru-vat',
    meaning: 'To one who has mastered themselves, the self is a friend. To one who has not, the self behaves like an enemy.',
    tags: {},
    action: 'Keep one promise to yourself today: go to bed at your planned time.',
    link: WisdomLink.bedtime,
  ),
  GitaVerse(
    chapter: 6,
    verse: 16,
    devanagari: 'नात्यश्नतस्तु योगोऽस्ति न चैकान्तमनश्नतः ।\nन चातिस्वप्नशीलस्य जाग्रतो नैव चार्जुन ॥ ६.१६ ॥',
    iast: 'nātyaśnatas tu yogo \'sti na caikāntam anaśnataḥ\nna cāti-svapna-śīlasya jāgrato naiva cārjuna',
    meaning: 'Yoga is not for one who eats too much, nor for one who does not eat at all; not for one who sleeps too much, nor for one who stays awake too long, Arjuna.',
    tags: {'rest'},
    action: 'Eat a moderate dinner tonight, and not too late.',
    link: WisdomLink.none,
  ),
  GitaVerse(
    chapter: 6,
    verse: 17,
    devanagari: 'युक्ताहारविहारस्य युक्तचेष्टस्य कर्मसु ।\nयुक्तस्वप्नावबोधस्य योगो भवति दुःखहा ॥ ६.१७ ॥',
    iast: 'yuktāhāra-vihārasya yukta-ceṣṭasya karmasu\nyukta-svapnāvabodhasya yogo bhavati duḥkha-hā',
    meaning: 'For one who is moderate in eating and recreation, measured in effort at work, and regular in sleeping and waking, yoga ends sorrow.',
    tags: {'rest', 'cantSleep'},
    action: 'Start your wind-down tonight and go to bed at your planned time.',
    link: WisdomLink.bedtime,
  ),
  GitaVerse(
    chapter: 6,
    verse: 26,
    devanagari: 'यतो यतो निश्चलति मनश्चञ्चलमस्थिरम् ।\nततस्ततो नियम्यैतदात्मन्येव वशं नयेत् ॥ ६.२६ ॥',
    iast: 'yato yato niścalati manaś cañcalam asthiram\ntatas tato niyamyaitad ātmany eva vaśaṁ nayet',
    meaning: 'Wherever the restless, unsteady mind wanders, bring it back from there and settle it in the Self.',
    tags: {'rest', 'restless'},
    action: 'Two minutes of breathing. Each time the mind wanders, come back to the breath.',
    link: WisdomLink.breathing,
  ),
  GitaVerse(
    chapter: 6,
    verse: 35,
    devanagari: 'असंशयं महाबाहो मनो दुर्निग्रहं चलम् ।\nअभ्यासेन तु कौन्तेय वैराग्येण च गृह्यते ॥ ६.३५ ॥',
    iast: 'asaṁśayaṁ mahā-bāho mano durnigrahaṁ calam\nabhyāsena tu kaunteya vairāgyeṇa ca gṛhyate',
    meaning: 'Without doubt, mighty-armed one, the mind is restless and hard to hold. But by practice and by letting go, Arjuna, it can be held.',
    tags: {'rest', 'anxious'},
    action: 'Practise two minutes of breathing today, and again tomorrow.',
    link: WisdomLink.breathing,
  ),
  GitaVerse(
    chapter: 17,
    verse: 15,
    devanagari: 'अनुद्वेगकरं वाक्यं सत्यं प्रियहितं च यत् ।\nस्वाध्यायाभ्यसनं चैव वाङ्मयं तप उच्यते ॥ १७.१५ ॥',
    iast: 'anudvega-karaṁ vākyaṁ satyaṁ priya-hitaṁ ca yat\nsvādhyāyābhyasanaṁ caiva vāṅ-mayaṁ tapa ucyate',
    meaning: 'Words that cause no distress, that are true, pleasant and helpful, and the regular reading of scripture: this is called discipline of speech.',
    tags: {},
    action: 'Speak kindly and truly to one person today.',
    link: WisdomLink.none,
  ),
];
