/// Reads test results from lab report text: "Haemoglobin  13.5  g/dL
/// 13.0 - 17.0". Known tests get one canonical name so a trend lines up
/// across different labs; the reference range always comes from the
/// report itself (HUX never invents one).
///
/// Rows should come from ocr_layout.dart (columns joined into one line).
library;

import 'vault_models.dart';

class LabTest {
  final String name;
  final List<String> aliases;

  /// One neutral line on what the test measures. Not a diagnosis.
  final String about;

  const LabTest(this.name, this.aliases, this.about);
}

class LabCatalog {
  const LabCatalog._();

  static const tests = <LabTest>[
    LabTest('Haemoglobin', ['haemoglobin', 'hemoglobin', 'hb', 'hgb'], 'The protein in red blood cells that carries oxygen.'),
    LabTest('Total WBC count', ['total wbc count', 'wbc count', 'total leucocyte count', 'total leukocyte count', 'tlc', 'wbc', 'total count'],
        'White blood cells, part of the immune system.'),
    LabTest('Platelet count', ['platelet count', 'platelets', 'plt'], 'Cells that help blood clot.'),
    LabTest('RBC count', ['rbc count', 'red blood cell count', 'total rbc', 'rbc'], 'How many red blood cells there are.'),
    LabTest('PCV', ['pcv', 'packed cell volume', 'haematocrit', 'hematocrit', 'hct'], 'The share of blood made up of red cells.'),
    LabTest('MCV', ['mcv', 'mean corpuscular volume'], 'The average size of red blood cells.'),
    LabTest('ESR', ['esr', 'erythrocyte sedimentation rate'], 'A general marker that rises with inflammation.'),
    LabTest('HbA1c', ['hba1c', 'glycated haemoglobin', 'glycated hemoglobin', 'glycosylated haemoglobin', 'glycosylated hemoglobin', 'a1c'],
        'Average blood sugar over about the last three months.'),
    LabTest('Fasting blood sugar', ['fasting blood sugar', 'fasting blood glucose', 'fasting plasma glucose', 'glucose fasting', 'blood sugar fasting', 'glucose - fasting', 'fbs', 'fbg', 'fpg'],
        'Blood sugar after not eating overnight.'),
    LabTest('Post-meal blood sugar', ['post prandial blood sugar', 'postprandial blood sugar', 'post prandial blood glucose', 'glucose post prandial', 'glucose pp', 'ppbs', 'ppbg', 'pp blood sugar'],
        'Blood sugar about two hours after a meal.'),
    LabTest('Random blood sugar', ['random blood sugar', 'random blood glucose', 'glucose random', 'rbs'], 'Blood sugar at any time of day.'),
    LabTest('Total cholesterol', ['total cholesterol', 'cholesterol total', 'serum cholesterol', 's. cholesterol', 'cholesterol'], 'All cholesterol in the blood.'),
    LabTest('LDL cholesterol', ['ldl cholesterol', 'cholesterol - ldl', 'cholesterol-ldl', 'cholesterol ldl', 'ldl-cholesterol', 'ldl - cholesterol', 'ldl direct', 'ldl-c', 'ldl'], 'The cholesterol that can build up in arteries.'),
    LabTest('HDL cholesterol', ['hdl cholesterol', 'cholesterol - hdl', 'cholesterol-hdl', 'cholesterol hdl', 'hdl-cholesterol', 'hdl - cholesterol', 'hdl-c', 'hdl'], 'The cholesterol that helps clear other cholesterol.'),
    LabTest('Triglycerides', ['triglycerides', 'triglyceride', 'tg'], 'A blood fat that rises with sugar, refined carbs and alcohol.'),
    LabTest('VLDL cholesterol', ['vldl cholesterol', 'cholesterol - vldl', 'cholesterol-vldl', 'cholesterol vldl', 'vldl'], 'A cholesterol carrier, usually calculated from triglycerides.'),
    LabTest('Creatinine', ['serum creatinine', 's. creatinine', 'creatinine'], 'A waste product the kidneys clear.'),
    LabTest('Urea', ['blood urea', 'serum urea', 'urea'], 'A waste product from protein, cleared by the kidneys.'),
    LabTest('BUN', ['blood urea nitrogen', 'bun'], 'The nitrogen part of urea.'),
    LabTest('Uric acid', ['serum uric acid', 'uric acid'], 'A waste product that can collect in joints when high.'),
    LabTest('eGFR', ['egfr', 'estimated gfr'], 'An estimate of how well the kidneys filter.'),
    LabTest('TSH', ['tsh', 'thyroid stimulating hormone', 'ultrasensitive tsh', 'tsh ultrasensitive'], 'The signal that tells the thyroid how hard to work.'),
    LabTest('T3', ['total t3', 't3 total', 't3', 'triiodothyronine'], 'A thyroid hormone.'),
    LabTest('T4', ['total t4', 't4 total', 't4', 'thyroxine'], 'The main thyroid hormone.'),
    LabTest('Free T4', ['free t4', 'ft4'], 'Thyroid hormone that is free to act.'),
    LabTest('Free T3', ['free t3', 'ft3'], 'Active thyroid hormone that is free to act.'),
    LabTest('Vitamin B12', ['vitamin b12', 'vitamin b-12', 'vit b12', 'vit. b12', 'cyanocobalamin', 'cobalamin', 'b12'], 'Needed for nerves and making blood.'),
    LabTest('Vitamin D', ['25-hydroxy vitamin d', '25 hydroxy vitamin d', '25-oh vitamin d', '25(oh) vitamin d', 'vitamin d total', 'vitamin d3', 'vitamin d', 'vit d3', 'vit d', 'vit. d'],
        'Needed for bones, muscles and immunity.'),
    LabTest('SGPT (ALT)', ['sgpt', 'alt', 'alanine aminotransferase', 'alanine transaminase'], 'A liver enzyme.'),
    LabTest('SGOT (AST)', ['sgot', 'ast', 'aspartate aminotransferase', 'aspartate transaminase'], 'An enzyme found in the liver and muscles.'),
    LabTest('Alkaline phosphatase', ['alkaline phosphatase', 'alk phos', 'alp'], 'An enzyme from the liver and bones.'),
    LabTest('GGT', ['gamma gt', 'ggt', 'gamma glutamyl transferase'], 'A liver enzyme.'),
    LabTest('Total bilirubin', ['total bilirubin', 'bilirubin total', 's. bilirubin', 'bilirubin'], 'A yellow pigment the liver processes.'),
    LabTest('Albumin', ['serum albumin', 'albumin'], 'The main blood protein, made by the liver.'),
    LabTest('Total protein', ['total protein', 'serum protein'], 'All protein in the blood.'),
    LabTest('Sodium', ['serum sodium', 'sodium', 'na+'], 'A salt that balances body water.'),
    LabTest('Potassium', ['serum potassium', 'potassium', 'k+'], 'A salt the heart and muscles need.'),
    LabTest('Chloride', ['serum chloride', 'chloride', 'cl-'], 'A salt that balances body fluids.'),
    LabTest('Calcium', ['serum calcium', 'total calcium', 'calcium'], 'Needed for bones, muscles and nerves.'),
    LabTest('Serum iron', ['serum iron', 'iron'], 'Iron in the blood right now.'),
    LabTest('Ferritin', ['serum ferritin', 'ferritin'], 'The body\'s iron store.'),
    LabTest('CRP', ['c-reactive protein', 'c reactive protein', 'hs-crp', 'hscrp', 'crp'], 'A marker that rises with inflammation.'),
    LabTest('PSA', ['total psa', 'psa', 'prostate specific antigen'], 'A protein made by the prostate.'),
  ];

  // Longest alias first, so "glycated haemoglobin" beats "haemoglobin"
  // and "free t4" beats "t4".
  static final List<(String, LabTest)> _byAlias = [
    for (final t in tests)
      for (final a in t.aliases) (a, t),
  ]..sort((a, b) => b.$1.length.compareTo(a.$1.length));

  static LabTest? byName(String name) {
    final n = name.toLowerCase();
    for (final t in tests) {
      if (t.name.toLowerCase() == n) return t;
    }
    return match(name)?.$1;
  }

  /// The test named at the START of [line] and where its name ends.
  static (LabTest, int)? match(String line) {
    final l = line.toLowerCase();
    final lead = RegExp(r'^[\s*•·\-–>]*').firstMatch(l)!.end;
    for (final (alias, t) in _byAlias) {
      if (!l.startsWith(alias, lead)) continue;
      final end = lead + alias.length;
      if (end < l.length && RegExp(r'[a-z0-9]').hasMatch(l[end]) && !alias.endsWith('-') && !alias.endsWith('+')) continue;
      // "SGOT/SGPT ratio", "HDL/LDL ratio": a ratio, not this test.
      if (RegExp(r'^\s*/\s*[a-z]').hasMatch(l.substring(end))) continue;
      return (t, end);
    }
    return null;
  }
}

class LabParser {
  const LabParser._();

  static final _number = RegExp(r'(?<![\w.])([<>]=?\s*)?(\d{1,3}(?:,\d{2,3})+(?:\.\d+)?|\d+(?:\.\d+)?)(?![\d])');
  static final _range = RegExp(
      r'(\d{1,3}(?:,\d{2,3})+(?:\.\d+)?|\d+(?:\.\d+)?)\s*(?:-|–|to)\s*(\d{1,3}(?:,\d{2,3})+(?:\.\d+)?|\d+(?:\.\d+)?)');
  static final _below = RegExp(r'(?:<|<=|≤|less than|upto|up to|below)\s*(\d+(?:\.\d+)?)', caseSensitive: false);
  static final _above = RegExp(r'(?:>|>=|≥|more than|greater than|above)\s*(\d+(?:\.\d+)?)', caseSensitive: false);
  static final _unit = RegExp(
    r'(g/dl|gm/dl|gm%|mg/dl|mg/l|mmol/l|mmol/mol|µiu/ml|μiu/ml|uiu/ml|miu/l|miu/ml|ng/ml|ng/dl|pg/ml|iu/l|u/l|iu/ml|'
    r'lakhs?/cumm|lakhs?/µl|lakh/ul|/cumm|cells/cumm|cells/µl|/µl|/ul|10\^3/µl|10\^3/ul|10\^9/l|thou/µl|thou/ul|'
    r'million/cumm|mill/cumm|millions/µl|10\^6/µl|10\^6/ul|10\^12/l|fl|pg|mm/hr|mm/1st hr|mm/1hr|meq/l|µg/dl|ug/dl|mcg/dl|'
    r'µmol/l|umol/l|ml/min/1\.73\s*m2|ml/min|%)',
    caseSensitive: false,
  );

  static double? _n(String s) => double.tryParse(s.replaceAll(',', '').trim());

  /// Every result found in [text] (one row per line).
  static List<LabValue> parse(String text) {
    final out = <LabValue>[];
    final seen = <String>{};
    for (final raw in text.split('\n')) {
      final v = parseLine(raw);
      if (v == null) continue;
      // Same test twice (e.g. a summary page) — keep the first.
      if (!seen.add('${v.test}|${v.value}')) continue;
      out.add(v);
    }
    return out;
  }

  static LabValue? parseLine(String line) {
    final l = line.replaceAll('μ', 'µ').trim();
    if (l.isEmpty) return null;
    final known = LabCatalog.match(l);
    var nameEnd = known?.$2;
    final String name;
    if (known == null) {
      // Unknown test: a name, then a number, a unit and a range — all
      // required, so headers and notes are not mistaken for results.
      final m = RegExp(r'^([A-Za-z][A-Za-z0-9 ().,/\-]{2,40}?)\s{1,}(?=[<>]?\s*\d)').firstMatch(l);
      if (m == null) return null;
      nameEnd = m.group(1)!.length;
      name = m.group(1)!.trim();
    } else {
      name = known.$1.name;
    }
    // Skip a method in brackets after the name: "Haemoglobin (Photometry)".
    var rest = l.substring(nameEnd!);
    rest = rest.replaceFirst(RegExp(r'^\s*\([^)]*[A-Za-z][^)]*\)'), ' ');
    rest = rest.replaceAll(RegExp(r'\([^)0-9]*\)'), ' ');
    rest = rest.replaceFirst(RegExp(r'^\s*[:\-–]\s*'), ' ');

    final hit = _number.firstMatch(rest);
    if (hit == null) return null;
    final value = _n(hit.group(2)!);
    if (value == null) return null;
    final after = rest.substring(hit.end);

    final unitMatch = _unit.firstMatch(after);
    // A unit must sit right after the value (not inside the range text).
    final unit = unitMatch != null && after.substring(0, unitMatch.start).trim().replaceAll(RegExp(r'^[HLhl*]\b'), '').trim().isEmpty
        ? unitMatch.group(0)!
        : '';
    final rangeText = unit.isEmpty ? after : after.substring(unitMatch!.end);

    double? low, high;
    final r = _range.firstMatch(rangeText);
    if (r != null) {
      low = _n(r.group(1)!);
      high = _n(r.group(2)!);
      if (low != null && high != null && low > high) {
        final t = low;
        low = high;
        high = t;
      }
    } else {
      final b = _below.firstMatch(rangeText);
      final a = _above.firstMatch(rangeText);
      if (b != null) high = _n(b.group(1)!);
      if (a != null) low = _n(a.group(1)!);
    }

    if (known == null && (unit.isEmpty || (low == null && high == null))) return null;
    // A "value" that is really a year or a long ID.
    if (value > 100000000) return null;

    // Value shown as "< 0.5" / "> 90": keep the number, ask the user.
    final bounded = (hit.group(1) ?? '').isNotEmpty;
    return LabValue(
      test: name,
      raw: l.substring(0, nameEnd).trim(),
      value: value,
      unit: unit,
      low: low,
      high: high,
      needsCheck: known == null || unit.isEmpty || bounded,
    );
  }
}

/// One test's results over time, oldest first.
class LabSeries {
  final String test;
  final List<({DateTime date, LabValue value, String docId})> points;

  const LabSeries(this.test, this.points);

  ({DateTime date, LabValue value, String docId}) get latest => points.last;

  /// Change from the previous result, in the latest result's unit, or
  /// null when the units differ or there is only one result.
  double? get change {
    if (points.length < 2) return null;
    final a = points[points.length - 2].value;
    final b = points.last.value;
    if (a.unit.toLowerCase() != b.unit.toLowerCase()) return null;
    return b.value - a.value;
  }

  String? get about => LabCatalog.byName(test)?.about;
}
