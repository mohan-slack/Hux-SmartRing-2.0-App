/// Hindi (Devanagari) on prescriptions and reports, mapped to the words
/// HUX's rules already read: "खाने के बाद" → "after food", "दिन में दो
/// बार" → "BD", "5 दिन" → "x 5 days", Devanagari digits → 0-9.
///
/// Only for parsing: the record keeps the original text, and the user
/// still confirms every line. Medicine names are left as written.
library;

class HindiText {
  const HindiText._();

  static final _devanagari = RegExp(r'[ऀ-ॿ]');

  /// True when the text has a meaningful amount of Hindi script.
  static bool hasHindi(String s) => _devanagari.allMatches(s).length >= 8;

  static const _digits = '०१२३४५६७८९';

  // Longest phrases first. Spelling variants (with / without nukta,
  // chandrabindu) are listed because OCR and handwriting vary.
  static final List<(RegExp, String)> _phrases = [
    (RegExp(r'खाने\s*के\s*(बाद|पश्चात)|भोजन\s*के\s*(बाद|पश्चात)'), ' after food '),
    (RegExp(r'खाने\s*से\s*पहले|खाने\s*के\s*पहले|भोजन\s*से\s*पहले|ख़ाली\s*पेट|खाली\s*पेट'), ' before food '),
    (RegExp(r'दिन\s*में\s*(चार|4)\s*बार'), ' QID '),
    (RegExp(r'दिन\s*में\s*(तीन|3)\s*बार'), ' TDS '),
    (RegExp(r'दिन\s*में\s*(दो|2)\s*बार|सुबह\s*[-–,]?\s*(और|व)?\s*(शाम|रात)'), ' BD '),
    (RegExp(r'दिन\s*में\s*(एक|1)\s*बार|रोज़\s*एक\s*बार|रोज\s*एक\s*बार|रोज़ाना|रोजाना'), ' OD '),
    (RegExp(r'ज़रूरत\s*(पड़ने|पडने)\s*पर|जरूरत\s*(पड़ने|पडने)\s*पर|दर्द\s*होने\s*पर|आवश्यकता\s*होने\s*पर'), ' SOS '),
    (RegExp(r'सोते\s*समय|सोने\s*से\s*पहले'), ' at bedtime '),
    (RegExp(r'सुबह'), ' morning '),
    (RegExp(r'दोपहर'), ' afternoon '),
    (RegExp(r'शाम'), ' evening '),
    (RegExp(r'रात\s*को|रात'), ' night '),
    (RegExp(r'(\d{1,3})\s*(दिन|दिनों)(\s*तक)?'), r' x $1 days '),
    (RegExp(r'(\d{1,3})\s*(हफ़्ते|हफ्ते|हफ़्ता|हफ्ता|सप्ताह)(\s*तक)?'), r' x $1 weeks '),
    (RegExp(r'(\d{1,3})\s*(महीने|महीना|माह)(\s*तक)?'), r' x $1 months '),
    (RegExp(r'^\s*(गोली|टैबलेट|टेबलेट)\.?\s*', multiLine: true), 'Tab '),
    (RegExp(r'^\s*(कैप्सूल)\.?\s*', multiLine: true), 'Cap '),
    (RegExp(r'^\s*(सिरप|पीने\s*की\s*दवा)\.?\s*', multiLine: true), 'Syp '),
    (RegExp(r'^\s*(इंजेक्शन)\.?\s*', multiLine: true), 'Inj '),
    (RegExp(r'^\s*(ड्रॉप्स|ड्रॉप|बूँदें|बूंदें)\.?\s*', multiLine: true), 'Drops '),
    (RegExp(r'(\d)\s*(गोली|गोलियां|गोलियाँ)'), r'$1 tab'),
    (RegExp(r'(\d)\s*(चम्मच)'), r'$1 tsp'),
    (RegExp(r'जारी\s*रखें|लगातार'), ' continue '),
    (RegExp(r'दिनांक|तारीख़|तारीख'), ' Date '),
  ];

  /// Hindi → the English words the parsers know. Latin text passes through.
  static String normalize(String s) {
    if (!_devanagari.hasMatch(s)) return s;
    final b = StringBuffer();
    for (final r in s.runes) {
      final i = _digits.indexOf(String.fromCharCode(r));
      b.write(i >= 0 ? '$i' : String.fromCharCode(r));
    }
    var t = b.toString();
    for (final (re, to) in _phrases) {
      t = t.replaceAllMapped(re, (m) => to.replaceAllMapped(RegExp(r'\$(\d)'), (g) => m.group(int.parse(g.group(1)!)) ?? ''));
    }
    return t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  }
}
