/// Reads medicines from prescription text, the way Indian doctors write
/// them: "Tab. Pan 40 1-0-0 x 5 days before food", "Cap Amoxycillin
/// 500mg TDS 5d", "Syp. Crocin 5 ml SOS".
///
/// Rules only, on the phone. Anything unclear is returned with
/// [Medicine.needsCheck] so the review screen asks the user to confirm
/// it against the paper. HUX copies; it never fills in a dose.
library;

import 'vault_models.dart';

class RxParser {
  const RxParser._();

  static const _formPattern =
      r'(tab(?:let)?s?|cap(?:sule)?s?|syp|syr(?:up)?|susp(?:ension)?|inj(?:ection)?|oint(?:ment)?|cream|gel|lotion|'
      r'(?:eye\s*|ear\s*|nasal\s*)?drops?|nasal\s*spray|spray|inhaler|rotacaps?|respules?|neb(?:ulisation|ulization)?|'
      r'sachets?|powder|pwd|soln|solution|mouth\s*wash|lozenges?|t|c)';

  static final _form = RegExp(r'^\s*(?:\d{1,2}\s*[.)\]]\s*)?(?:rx\s*[:.]?\s*)?' '$_formPattern' r'(?:\.|\s)\s*', caseSensitive: false);

  static final _strength =
      RegExp(r'(\d+(?:\.\d+)?(?:\s*/\s*\d+(?:\.\d+)?)?)\s*(mg|mcg|µg|ug|gm|g|ml|iu|%)(?![a-z])', caseSensitive: false);

  static const _amt = r'(\d(?:\.5)?|½|1/2)';
  static final _pattern = RegExp('(?<![\\d./])$_amt\\s*-\\s*$_amt\\s*-\\s*$_amt(?:\\s*-\\s*$_amt)?(?![\\d/])');

  static final _abbrev = <(RegExp, List<DoseSlot>)>[
    (RegExp(r'\b(qid|q\.i\.d\.?|four times( a| per)? day)\b', caseSensitive: false),
        [DoseSlot.morning, DoseSlot.afternoon, DoseSlot.evening, DoseSlot.night]),
    (RegExp(r'\b(tds|t\.d\.s\.?|tid|t\.i\.d\.?|thrice( a| per)? day|three times( a| per)? day)\b', caseSensitive: false),
        [DoseSlot.morning, DoseSlot.afternoon, DoseSlot.night]),
    (RegExp(r'\b(bd|b\.d\.?|bid|b\.i\.d\.?|twice( a| per)? day|twice daily)\b', caseSensitive: false),
        [DoseSlot.morning, DoseSlot.night]),
    (RegExp(r'\b(hs|h\.s\.?|at bed\s*time|bed\s*time|at night|night only|raat ko)\b', caseSensitive: false), [DoseSlot.night]),
    (RegExp(r'\b(od|o\.d\.?|qd|once( a| per)? day|once daily|daily once|in the morning|morning only|subah)\b', caseSensitive: false),
        [DoseSlot.morning]),
  ];

  static final _asNeeded =
      RegExp(r'\b(sos|s\.o\.s\.?|prn|p\.r\.n\.?|as needed|if needed|when needed|when required|if required|stat)\b', caseSensitive: false);

  static final _before = RegExp(
      r'\b(ac|a/c|a\.c\.|before (food|meals?|breakfast|lunch|dinner)|empty stomach|b/f|khane se pehle|khali pet)\b',
      caseSensitive: false);
  static final _after = RegExp(
      r'\b(pc|p/c|p\.c\.|after (food|meals?|breakfast|lunch|dinner)|with (food|meals?)|a/f|khane ke baad)\b',
      caseSensitive: false);

  static final _duration = RegExp(
      r'(?:(?<![A-Za-z])(?:x|×|for)|\*)?\s*(\d{1,3})\s*(days?|d|weeks?|wks?|w|months?|mths?|m)\b(?!g)', caseSensitive: false);
  static final _fraction = RegExp(r'\b(\d{1,2})\s*/\s*(7|52|12)\b');
  static final _ongoing = RegExp(r'\b(to continue|continue|long term|lifelong|life long|daily ongoing)\b', caseSensitive: false);

  static final _countUnit = RegExp(
      r'(?<![\d.])(\d{1,2}(?:\.5)?|½|1/2)\s*(tabs?|tablets?|caps?|capsules?|puffs?|drops?|ml|tsp|teaspoons?|sachets?)\b',
      caseSensitive: false);

  static double _amount(String s) {
    final t = s.trim();
    if (t == '½' || t == '1/2') return 0.5;
    return double.tryParse(t) ?? 0.0;
  }

  static String _unitFor(String form) {
    final f = form.toLowerCase();
    if (f.startsWith('cap') || f == 'c') return 'capsule';
    if (f.startsWith('syp') || f.startsWith('syr') || f.startsWith('susp') || f.startsWith('sol') || f.startsWith('mouth')) {
      return 'ml';
    }
    if (f.contains('drop')) return 'drop';
    if (f.startsWith('inh') || f.startsWith('rota') || f.startsWith('resp') || f.startsWith('neb')) return 'puff';
    if (f.startsWith('oint') || f == 'cream' || f == 'gel' || f == 'lotion') return 'apply';
    if (f.startsWith('inj')) return 'injection';
    if (f.startsWith('sachet') || f == 'powder' || f == 'pwd') return 'sachet';
    if (f.contains('spray')) return 'spray';
    return 'tablet';
  }

  static final _slotWords = RegExp(r'\b(morning|afternoon|evening|night)\b', caseSensitive: false);

  static bool _hasSchedule(String s) =>
      _pattern.hasMatch(s) ||
      _abbrev.any((a) => a.$1.hasMatch(s)) ||
      _asNeeded.hasMatch(s) ||
      _slotWords.allMatches(s).length >= 2;

  static bool _looksLikeDetails(String s) =>
      _hasSchedule(s) || _before.hasMatch(s) || _after.hasMatch(s) || _duration.hasMatch(s) || _fraction.hasMatch(s);

  /// All medicines in [text]. [start] = the prescription date.
  static List<Medicine> parse(String text, {required DateTime start}) {
    final lines = text
        .replaceAll(RegExp(r'[–—]'), '-')
        .split(RegExp(r'[\n;]'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final out = <Medicine>[];
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      final form = _form.firstMatch(line);
      if (form != null && !_hasSchedule(line) && i + 1 < lines.length) {
        // Schedule written on the next line, under the medicine name.
        final next = lines[i + 1];
        if (_form.firstMatch(next) == null && _looksLikeDetails(next)) {
          line = '$line $next';
          i++;
        }
      }
      final m = parseLine(line, start: start);
      if (m != null) out.add(m);
    }
    return out;
  }

  /// One line, or null if it is not a medicine.
  static Medicine? parseLine(String line, {required DateTime start}) {
    final form = _form.firstMatch(line);
    final strength = _strength.firstMatch(line);
    // Without "Tab/Cap/Syp…" accept only lines with a real schedule
    // (1-0-1 or OD/BD/TDS…) AND a strength or a name-like start.
    if (form == null) {
      final timed = _pattern.hasMatch(line) || _abbrev.any((a) => a.$1.hasMatch(line));
      final nameFirst = RegExp(r'^[A-Za-z]{3,}').hasMatch(line);
      if (!timed || (strength == null && !nameFirst)) return null;
    }

    final body = form == null ? line : line.substring(form.end);
    final formWord = form?.group(1) ?? '';

    // Schedule.
    final dose = <DoseSlot, double>{};
    final p = _pattern.firstMatch(body);
    var cut = body.length;
    void cutAt(int? at) {
      if (at != null && at < cut) cut = at;
    }

    if (p != null) {
      cutAt(p.start);
      final four = p.group(4) != null;
      final order = four ? DoseSlot.values : const [DoseSlot.morning, DoseSlot.afternoon, DoseSlot.night];
      for (var k = 0; k < order.length; k++) {
        final v = _amount(p.group(k + 1)!);
        if (v > 0) dose[order[k]] = v;
      }
    } else {
      final count = _countUnit.firstMatch(body);
      final per = count == null ? 1.0 : _amount(count.group(1)!);
      // "1 tab morning and night" (also what Hindi सुबह … रात becomes).
      final named = <DoseSlot, Match>{
        for (final s in DoseSlot.values)
          if (RegExp('\\b${s.name}\\b', caseSensitive: false).firstMatch(body) case final m?) s: m,
      };
      if (named.length >= 2) {
        for (final e in named.entries) {
          dose[e.key] = per;
          cutAt(e.value.start);
        }
      } else {
        for (final (r, slots) in _abbrev) {
          final a = r.firstMatch(body);
          if (a == null) continue;
          cutAt(a.start);
          for (final s in slots) {
            dose[s] = per;
          }
          break;
        }
        // Just one time named ("रात को 1 गोली" → night).
        if (dose.isEmpty && named.length == 1) {
          dose[named.keys.single] = per;
          cutAt(named.values.single.start);
        }
      }
      cutAt(_countUnit.firstMatch(body)?.start);
    }
    final asNeeded = _asNeeded.hasMatch(body);
    cutAt(_asNeeded.firstMatch(body)?.start);

    // Food timing.
    final before = _before.firstMatch(body);
    final after = _after.firstMatch(body);
    cutAt(before?.start);
    cutAt(after?.start);
    final food = before != null && (after == null || before.start < after.start)
        ? FoodTiming.before
        : after != null
            ? FoodTiming.after
            : FoodTiming.any;

    // Duration: only AFTER the name (so "Pan 40" or "D3 60k" stay names).
    int? days;
    final afterNameFrom = p?.end ?? 0;
    final tail = body.substring(afterNameFrom);
    final f = _fraction.firstMatch(tail);
    final d = _durationIn(tail);
    if (d != null) {
      days = d.$1;
      cutAt(afterNameFrom + d.$2);
    } else if (f != null) {
      final n = int.parse(f.group(1)!);
      days = switch (f.group(2)) { '7' => n, '52' => n * 7, _ => n * 30 };
      cutAt(afterNameFrom + f.start);
    }
    if (_ongoing.hasMatch(body)) {
      days = null;
      cutAt(_ongoing.firstMatch(body)!.start);
    }

    // Name: what is left before the first schedule / food / duration word.
    var name = body.substring(0, cut);
    name = name.replaceAll(RegExp(r'[\(\[].*$'), '');
    name = name.replaceAll(RegExp(r'\s*[-,:x×*]+\s*$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (RegExp(r'[A-Za-z]').allMatches(name).length < 2) return null;
    name = name[0].toUpperCase() + name.substring(1);

    final strengthInName = strength != null && line.indexOf(strength.group(0)!) < (form?.end ?? 0) + cut;
    var unit = _unitFor(formWord);
    final countUnit = _countUnit.firstMatch(body)?.group(2)?.toLowerCase();
    if (countUnit != null && (countUnit.startsWith('ml') || countUnit.startsWith('tsp') || countUnit.startsWith('teaspoon'))) {
      unit = 'ml';
      final per = _amount(_countUnit.firstMatch(body)!.group(1)!) * (countUnit.startsWith('t') ? 5 : 1);
      for (final s in dose.keys.toList()) {
        dose[s] = per;
      }
    }

    final prn = asNeeded && dose.isEmpty;
    final unsure = form == null ||
        (dose.isEmpty && !prn) ||
        (asNeeded && dose.isNotEmpty) ||
        (unit == 'ml' && dose.isNotEmpty && countUnit == null);
    return Medicine(
      name: name,
      strength: strengthInName || strength == null ? null : '${strength.group(1)} ${strength.group(2)!.toLowerCase()}',
      unit: unit,
      dose: dose,
      food: food,
      days: days,
      asNeeded: prn,
      start: start,
      rawLine: line,
      needsCheck: unsure,
    );
  }

  /// (days, index) of a course length like "x 5 days", "5d", "2 weeks".
  static (int, int)? _durationIn(String s) {
    for (final m in _duration.allMatches(s)) {
      final n = int.parse(m.group(1)!);
      final u = m.group(2)!.toLowerCase();
      // A bare "d"/"w"/"m" must follow "x", "for" or "×", or touch the
      // number ("5d"), so "40 m" and the like are not read as durations.
      final raw = m.group(0)!.trimLeft();
      final marked = raw.startsWith(RegExp(r'(x|×|for|\*)', caseSensitive: false));
      final attached = RegExp(r'\d[a-z]', caseSensitive: false).hasMatch(raw);
      if (u.length == 1 && !marked && !attached) continue;
      if (n == 0) continue;
      final days = u.startsWith('d') ? n : (u.startsWith('w') ? n * 7 : n * 30);
      if (days > 730) continue;
      return (days, m.start);
    }
    return null;
  }
}
