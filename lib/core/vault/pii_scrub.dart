/// Removes personal details from scanned text BEFORE anything leaves the
/// phone (the optional AI helper only ever sees the scrubbed text).
///
/// Removes: patient name fields and honorific + name, phone numbers,
/// email, Aadhaar / ABHA / PAN numbers, hospital and lab IDs (UHID, MRN,
/// IP/OP/Reg/Lab/Sample numbers), address lines, PIN codes. Keeps: age,
/// sex, dates, test names, values, medicines — what the reading needs.
///
/// Rules are deliberately greedy: losing a word of context is fine,
/// sending a name is not.
library;

class PiiScrubber {
  const PiiScrubber._();

  // A labelled field: "Patient Name: Ravi Kumar", "UHID - 12345".
  // The value runs to the next known label, 2+ spaces, or line end.
  static final _labelled = RegExp(
    r"(?<![A-Za-z])(?<!test )(?<!test)(patient'?s?\s*name|pt\.?\s*name|name\s+of\s+(the\s+)?patient|name|father'?s?\s*name|husband'?s?\s*name|guardian|s/o|d/o|w/o|c/o|address|addr\.?|residence|uhid|mrn|mr\.?\s*no\.?|cr\s*no\.?|reg(?:istration)?\.?\s*(?:no\.?|id)|ip\s*no\.?|op\s*no\.?|ipd\s*no\.?|opd\s*no\.?|patient\s*id|pid|lab\s*(?:no\.?|id)|sample\s*(?:no\.?|id)|barcode|accession\s*no\.?|visit\s*(?:no\.?|id)|bill\s*no\.?|aadhaa?r(?:\s*no\.?)?|abha(?:\s*(?:no\.?|id|number))?|mobile(?:\s*no\.?)?|phone(?:\s*no\.?)?|ph\.?\s*no\.?|contact(?:\s*no\.?)?|e-?mail(?:\s*id)?|नाम|मरीज़?\s*का\s*नाम|पता|मोबाइल(?:\s*नं\.?)?|फ़ोन|फोन|पिता\s*का\s*नाम|पति\s*का\s*नाम)\s*[:\-.#]\s*",
    caseSensitive: false,
  );

  static final _nextLabel = RegExp(
    r'\s{2,}|\t|\s+(?=(age|sex|gender|dob|date|ref\.?\s*by|referred|collected|reported|registered|received|doctor|dr\.)\b)',
    caseSensitive: false,
  );

  static final _honorific = RegExp(
    r'\b(Mr|Mrs|Ms|Miss|Master|Mstr|Smt|Shri|Sri|Kum|Kumari|Baby|Baby of|B/O)\.?\s+[A-Z][A-Za-z.\x27]*(\s+[A-Z][A-Za-z.\x27]*){0,3}',
  );

  static final _rules = <(RegExp, String)>[
    (RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+'), '[email]'),
    // ABHA: 14 digits, often 12-3456-7890-1234.
    (RegExp(r'\b\d{2}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b'), '[id]'),
    // Aadhaar: 12 digits, often 4-4-4.
    (RegExp(r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}\b'), '[id]'),
    // PAN.
    (RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b'), '[id]'),
    // Indian mobiles (+91 optional), landlines with STD code.
    (RegExp(r'(?:\+?91[\s-]?)?(?<!\d)[6-9]\d{4}[\s-]?\d{5}(?!\d)'), '[phone]'),
    (RegExp(r'(?<!\d)0\d{2,4}[\s-]\d{6,8}(?!\d)'), '[phone]'),
    // Hindi honorific + name: श्रीमती सीता देवी.
    (RegExp(r'(श्रीमती|श्री|सुश्री|कुमारी)\s+[\u0900-\u097F]+(\s+[\u0900-\u097F]+){0,2}'), '[name]'),
    // PIN code only when labelled (6-digit lab values like platelets exist).
    (RegExp(r'\b(pin(?:\s*code)?|pincode)\s*[:\-]?\s*\d{3}\s?\d{3}\b', caseSensitive: false), '[pin]'),
  ];

  static String scrub(String text) {
    final out = <String>[];
    for (final line in text.split('\n')) {
      out.add(_scrubLine(line));
    }
    var s = out.join('\n');
    for (final (r, repl) in _rules) {
      s = s.replaceAll(r, repl);
    }
    s = s.replaceAll(_honorific, '[name]');
    return s;
  }

  static String _scrubLine(String line) {
    var s = line;
    var from = 0;
    while (true) {
      final m = _labelled.firstMatch(s.substring(from));
      if (m == null) break;
      final start = from + m.start;
      final valueStart = from + m.end;
      final rest = s.substring(valueStart);
      final stop = _nextLabel.firstMatch(rest);
      final valueEnd = valueStart + (stop?.start ?? rest.length);
      final label = s.substring(start, valueStart).trimRight();
      final replacement = '$label [removed]';
      s = s.replaceRange(start, valueEnd, replacement);
      from = start + replacement.length;
      if (from >= s.length) break;
    }
    return s;
  }
}
