/// Guesses what kind of health document some scanned text is, its date,
/// the body part it is about, and (for X-ray / scan reports) the
/// doctor's own impression. Pure rules, runs on the phone, no AI.
library;

import 'vault_models.dart';

class DocClassifier {
  const DocClassifier._();

  static final _signals = <VaultDocType, List<RegExp>>{
    VaultDocType.prescription: [
      RegExp(r'\brx\b', caseSensitive: false),
      RegExp(r'^\s*(?:\d+[.)]\s*)?(tab|cap|syp|syr|inj|oint)\b', caseSensitive: false, multiLine: true),
      RegExp(r'\b\d\s*-\s*\d\s*-\s*\d\b'),
      RegExp(r'\b(od|bd|tds|tid|qid|hs|sos)\b', caseSensitive: false),
      RegExp(r'\b(after|before) (food|meals?)\b', caseSensitive: false),
      RegExp(r'\b(prescription|advice|adv\.)\b', caseSensitive: false),
    ],
    VaultDocType.lab: [
      RegExp(r'\b(reference|ref\.?|biological ref\w*)\s*(range|interval|value)', caseSensitive: false),
      RegExp(r'\b(laboratory|pathology|diagnostics?|specimen|sample (type|collected))\b', caseSensitive: false),
      RegExp(r'\b(ha?emoglobin|hba1c|creatinine|cholesterol|tsh|platelet|wbc|glucose|bilirubin)\b', caseSensitive: false),
      RegExp(r'\b(mg/dl|g/dl|u/l|iu/l|ng/ml|pg/ml|mmol/l|µiu/ml|uiu/ml)\b', caseSensitive: false),
      RegExp(r'\btest\s*name\b', caseSensitive: false),
    ],
    VaultDocType.imaging: [
      RegExp(r'\b(x-?ray|radiograph|skiagram|ct scan|cect|ncct|hrct|mri|usg|ultrasound|sonography|mammogra\w*|doppler)\b',
          caseSensitive: false),
      RegExp(r'\b(impression|opinion|conclusion)\s*[:\-]', caseSensitive: false),
      RegExp(r'\b(ap|pa|lateral|oblique)\s+views?\b', caseSensitive: false),
      RegExp(r'\b(radiolog\w*|imaging)\b', caseSensitive: false),
      RegExp(r'\b(fracture|soft tissue|cortex|cortical|joint space|lesion)\b', caseSensitive: false),
    ],
    VaultDocType.discharge: [
      RegExp(r'\bdischarge (summary|date|advice)\b', caseSensitive: false),
      RegExp(r'\bdate of (admission|discharge)\b', caseSensitive: false),
      RegExp(r'\b(course in (the )?hospital|hospital course)\b', caseSensitive: false),
      RegExp(r'\b(follow[- ]?up|review after)\b', caseSensitive: false),
    ],
  };

  static VaultDocType guess(String text) {
    var best = VaultDocType.other;
    var bestScore = 0;
    for (final e in _signals.entries) {
      var score = 0;
      for (final r in e.value) {
        score += r.allMatches(text).take(4).length;
      }
      // Discharge summaries also list medicines and tests: a clear
      // discharge heading wins.
      if (e.key == VaultDocType.discharge && score > 0) score += 2;
      if (score > bestScore) {
        best = e.key;
        bestScore = score;
      }
    }
    return bestScore >= 2 ? best : VaultDocType.other;
  }

  /// "X-ray", "CT", "MRI", "Ultrasound" — for titles.
  static String? modality(String text) {
    final t = text.toLowerCase();
    if (RegExp(r'\b(mri|magnetic resonance)\b').hasMatch(t)) return 'MRI';
    if (RegExp(r'\b(ct|cect|ncct|hrct|computed tomography)\b').hasMatch(t)) return 'CT';
    if (RegExp(r'\b(usg|ultrasound|sonography|doppler)\b').hasMatch(t)) return 'Ultrasound';
    if (RegExp(r'\b(x-?ray|radiograph|skiagram)\b').hasMatch(t)) return 'X-ray';
    return null;
  }

  // Order matters: specific phrases before general words.
  static final _parts = <(RegExp, BodyPart)>[
    (RegExp(r'\b(nasal|nose|pns|paranasal|sinus(es)?|septum)\b'), BodyPart.nose),
    (RegExp(r'\b(orbit|eye|retina|fundus)\b'), BodyPart.eyes),
    (RegExp(r'\b(ear|mastoid|tympan\w*)\b'), BodyPart.ears),
    (RegExp(r'\b(opg|dental|teeth|tooth|mandible|jaw)\b'), BodyPart.mouth),
    (RegExp(r'\b(face|facial|zygom\w*|maxill\w*)\b'), BodyPart.face),
    (RegExp(r'\b(brain|skull|head|cranial)\b'), BodyPart.head),
    (RegExp(r'\b(cervical spine|c-?spine|neck|thyroid)\b'), BodyPart.neck),
    (RegExp(r'\b(lumbar|lumbo-?sacral|ls spine|l-?spine|sacrum|coccyx)\b'), BodyPart.lowerBack),
    (RegExp(r'\b(thoracic spine|dorsal spine|d-?spine)\b'), BodyPart.upperBack),
    (RegExp(r'\b(spine|vertebra\w*|disc)\b'), BodyPart.spine),
    (RegExp(r'\b(shoulder|clavicle|scapula|rotator)\b'), BodyPart.shoulder),
    (RegExp(r'\b(humerus|upper arm)\b'), BodyPart.upperArm),
    (RegExp(r'\b(elbow|olecranon)\b'), BodyPart.elbow),
    (RegExp(r'\b(forearm|radius|ulna)\b'), BodyPart.forearm),
    (RegExp(r'\b(wrist|scaphoid|carpal)\b'), BodyPart.wrist),
    (RegExp(r'\b(hand|finger|thumb|metacarpal|phalan\w*)\b'), BodyPart.hand),
    (RegExp(r'\b(echo|ecg|ekg|heart|cardiac|coronary)\b'), BodyPart.heart),
    (RegExp(r'\b(lungs?|pulmonary|hrct thorax)\b'), BodyPart.lungs),
    (RegExp(r'\b(chest|cxr|thorax|ribs?)\b'), BodyPart.chest),
    (RegExp(r'\b(abdomen|abdominal|liver|kidney|renal|gall ?bladder|pelvis usg|kub)\b'), BodyPart.abdomen),
    (RegExp(r'\b(hip|pelvis|pelvic|acetabul\w*)\b'), BodyPart.hip),
    (RegExp(r'\b(femur|thigh)\b'), BodyPart.thigh),
    (RegExp(r'\b(knee|patella|menisc\w*|acl|pcl)\b'), BodyPart.knee),
    (RegExp(r'\b(tibia|fibula|shin|leg)\b'), BodyPart.leg),
    (RegExp(r'\b(ankle|malleol\w*)\b'), BodyPart.ankle),
    (RegExp(r'\b(foot|feet|heel|calcane\w*|toe|metatarsal)\b'), BodyPart.foot),
    (RegExp(r'\b(skin|derma\w*|rash)\b'), BodyPart.skin),
  ];

  /// Body part and side named in the text, or (null, null).
  static (BodyPart?, BodySide?) bodyPart(String text) {
    final t = text.toLowerCase();
    BodyPart? part;
    for (final (r, p) in _parts) {
      if (r.hasMatch(t)) {
        part = p;
        break;
      }
    }
    if (part == null || !part.paired) return (part, null);
    final left = RegExp(r'\b(left|lt\.?)\b|\(l\)').hasMatch(t);
    final right = RegExp(r'\b(right|rt\.?)\b|\(r\)').hasMatch(t);
    final side = left && right
        ? BodySide.both
        : left
            ? BodySide.left
            : right
                ? BodySide.right
                : null;
    return (part, side);
  }

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static final _numericDate = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b');
  static final _wordDate = RegExp(r'\b(\d{1,2})(?:st|nd|rd|th)?[\s\-/]*([a-z]{3})[a-z]*[\s\-/,]*(\d{2,4})\b', caseSensitive: false);

  static DateTime? _parseAt(String s) {
    final n = _numericDate.firstMatch(s);
    final w = _wordDate.firstMatch(s);
    // Take whichever comes first in the string.
    if (n != null && (w == null || n.start <= w.start)) {
      // India writes day first.
      return _make(int.parse(n.group(3)!), int.parse(n.group(2)!), int.parse(n.group(1)!));
    }
    if (w != null) {
      final m = _months[w.group(2)!.toLowerCase()];
      if (m != null) return _make(int.parse(w.group(3)!), m, int.parse(w.group(1)!));
    }
    return null;
  }

  static DateTime? _make(int y, int m, int d) {
    if (y < 100) y += 2000;
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) return null;
    final dt = DateTime(y, m, d);
    return dt.month == m ? dt : null;
  }

  /// The document's own date: a labelled report / collection / visit
  /// date first, else the first plausible date that is not a birth date.
  /// Never in the future (relative to [now]).
  static DateTime? date(String text, {DateTime? now}) {
    final today = now ?? DateTime.now();
    bool ok(DateTime? d) => d != null && !d.isAfter(today.add(const Duration(days: 1)));
    final lines = text.split('\n');
    for (final label in [
      RegExp(r'\b(report(ed)?|result)\s*(date|on)?\b', caseSensitive: false),
      RegExp(r'\b(collect(ed|ion)?|sample|receiv(ed)?)\s*(date|on)?\b', caseSensitive: false),
      RegExp(r'\b(date of discharge|discharged on)\b', caseSensitive: false),
      RegExp(r'\b(date|dated|dt)\b', caseSensitive: false),
    ]) {
      for (final line in lines) {
        final m = label.firstMatch(line);
        if (m == null) continue;
        if (RegExp(r'\b(dob|birth)\b', caseSensitive: false).hasMatch(line)) continue;
        final d = _parseAt(line.substring(m.start));
        if (ok(d)) return d;
      }
    }
    for (final line in lines) {
      if (RegExp(r'\b(dob|birth)\b', caseSensitive: false).hasMatch(line)) continue;
      final d = _parseAt(line);
      if (ok(d)) return d;
    }
    return null;
  }

  /// "Review after 2 weeks" / "Follow up on 12/01/2027" → a date.
  static DateTime? followUp(String text, {required DateTime from}) {
    final m = RegExp(r'\b(follow[- ]?up|review|revisit|next visit)\b[^\n]*', caseSensitive: false).firstMatch(text);
    if (m == null) return null;
    final line = m.group(0)!;
    final abs = _parseAt(line);
    if (abs != null && abs.isAfter(from)) return abs;
    final rel = RegExp(r'(?:after|in)\s+(\d{1,3})\s*(days?|weeks?|wks?|months?)', caseSensitive: false).firstMatch(line);
    if (rel == null) return null;
    final n = int.parse(rel.group(1)!);
    final u = rel.group(2)!.toLowerCase();
    final days = u.startsWith('d') ? n : (u.startsWith('w') ? n * 7 : n * 30);
    final base = DateTime(from.year, from.month, from.day);
    return base.add(Duration(days: days));
  }

  /// The doctor's own words from an X-ray / scan / visit report: the
  /// Impression (preferred) or Findings section, trimmed.
  static String findings(String text, {int max = 600}) {
    for (final head in [
      RegExp(r'^\s*(impression|opinion|conclusion|diagnosis|final diagnosis)\s*[:\-]?\s*', caseSensitive: false, multiLine: true),
      RegExp(r'^\s*(findings?|observations?|report)\s*[:\-]\s*', caseSensitive: false, multiLine: true),
    ]) {
      final m = head.firstMatch(text);
      if (m == null) continue;
      final rest = text.substring(m.end);
      // Stop at the next heading-like line or a signature block.
      final stop = RegExp(
        r'^\s*(advice|advise|recommend\w*|findings?|impression|technique|clinical (history|details)|dr\.?\s|consultant|radiologist|signature|end of report|note\s*:)',
        caseSensitive: false,
        multiLine: true,
      ).firstMatch(rest);
      var body = (stop == null ? rest : rest.substring(0, stop.start)).trim();
      body = body.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n{3,}'), '\n\n');
      if (body.isEmpty) continue;
      return body.length > max ? '${body.substring(0, max).trimRight()}…' : body;
    }
    return '';
  }
}
