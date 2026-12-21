/// Lab-reading test bench: scores a reader (today's rule-based parser or
/// MedGemma) against hand-typed truth, on HUX's own targets:
///
///  * 95% of lab lines exactly right (test, value, unit, range);
///  * the rest flagged for the user — never silently wrong.
///
/// Pure Dart. The runner is tool/lab_bench.dart; the data lives in a
/// local, git-ignored bench_data/ folder (de-identified reports only).
library;

import 'lab_parser.dart';
import 'number_check.dart';
import 'vault_models.dart';

/// What happened to one truth line, or one extra line the reader made up.
enum LineOutcome {
  /// Test, value, unit and range all right.
  exact,

  /// Read wrongly but marked "please check" — acceptable.
  flagged,

  /// Read wrongly and shown as fact — must be zero.
  silentWrong,

  /// Not found at all.
  missed,

  /// A line not on the truth list, marked "please check".
  extraFlagged,

  /// A line not on the truth list, shown as fact — counts as silently wrong.
  extraSilent,
}

/// One report's hand-typed truth.
class BenchTruth {
  final String id;
  final String lab;
  final String format;
  final String language;
  final List<LabValue> lines;

  const BenchTruth({
    required this.id,
    this.lab = 'unknown',
    this.format = 'unknown',
    this.language = 'en',
    required this.lines,
  });

  /// {"lab": "Thyrocare", "format": "pdf", "language": "en",
  ///  "lines": [{"test": "Haemoglobin", "value": 13.5, "unit": "g/dL",
  ///             "low": 13, "high": 17}]}
  static BenchTruth fromJson(String id, Map<String, Object?> j) => BenchTruth(
        id: id,
        lab: '${j['lab'] ?? 'unknown'}',
        format: '${j['format'] ?? 'unknown'}',
        language: '${j['language'] ?? 'en'}',
        lines: LabBench.linesFromJson(j['lines']),
      );
}

class ReportScore {
  final String id;
  final BenchTruth truth;
  final Map<LineOutcome, int> counts;

  /// Human-readable notes for every non-exact line (for fixing the reader).
  final List<String> notes;

  const ReportScore(this.id, this.truth, this.counts, this.notes);

  int of(LineOutcome o) => counts[o] ?? 0;
}

class BenchSummary {
  final String reader;
  final List<ReportScore> reports;

  const BenchSummary(this.reader, this.reports);

  static const exactTarget = 0.95;

  int count(LineOutcome o, [Iterable<ReportScore>? only]) =>
      (only ?? reports).fold(0, (sum, r) => sum + r.of(o));

  int truthLines([Iterable<ReportScore>? only]) => (only ?? reports).fold(0, (sum, r) => sum + r.truth.lines.length);

  double exactRate([Iterable<ReportScore>? only]) {
    final n = truthLines(only);
    return n == 0 ? 0 : count(LineOutcome.exact, only) / n;
  }

  /// Wrong lines shown as fact, including made-up ones.
  int silent([Iterable<ReportScore>? only]) =>
      count(LineOutcome.silentWrong, only) + count(LineOutcome.extraSilent, only);

  bool get passes => truthLines() > 0 && exactRate() >= exactTarget && silent() == 0;

  /// Reports grouped by lab, format or language, for the breakdown tables.
  Map<String, List<ReportScore>> groupBy(String Function(BenchTruth t) key) {
    final out = <String, List<ReportScore>>{};
    for (final r in reports) {
      out.putIfAbsent(key(r.truth), () => []).add(r);
    }
    return out;
  }
}

class LabBench {
  const LabBench._();

  /// One canonical key per test so "Hb" on the report matches
  /// "Haemoglobin" in the truth.
  static String key(String test) => (LabCatalog.byName(test)?.name ?? test).trim().toLowerCase();

  static String _unit(String u) =>
      u.toLowerCase().replaceAll('µ', 'u').replaceAll('μ', 'u').replaceAll(RegExp(r'\s+'), '');

  static bool _same(double? a, double? b) => (a == null && b == null) || (a != null && b != null && (a - b).abs() < 1e-9);

  static bool exact(LabValue truth, LabValue read) =>
      _same(truth.value, read.value) &&
      _unit(truth.unit) == _unit(read.unit) &&
      _same(truth.low, read.low) &&
      _same(truth.high, read.high);

  /// Lines from JSON (truth files and model output share the shape).
  /// Bad rows are skipped, never guessed.
  static List<LabValue> linesFromJson(Object? j, {bool fromAi = false}) {
    if (j is! List) return const [];
    double? n(Object? x) => x is num ? x.toDouble() : (x is String ? double.tryParse(x.replaceAll(',', '')) : null);
    return [
      for (final row in j)
        if (row is Map && row['test'] is String && n(row['value']) != null)
          LabValue(
            test: LabCatalog.byName(row['test'] as String)?.name ?? (row['test'] as String).trim(),
            raw: row['test'] as String,
            value: n(row['value'])!,
            unit: row['unit'] is String ? row['unit'] as String : '',
            low: n(row['low']),
            high: n(row['high']),
            needsCheck: row['needs_check'] == true,
            fromAi: fromAi,
          ),
    ];
  }

  /// Today's on-phone reader.
  static List<LabValue> readWithRules(String reportText) => LabParser.parse(reportText);

  /// Scores [read] against [truth]. AI lines must pass the number check
  /// first (an untraceable number is flagged, as the app will do).
  static ReportScore score(BenchTruth truth, List<LabValue> read, String reportText) {
    final checked = NumberCheck.flagUntraceable(read, reportText);
    final byKey = <String, LabValue>{};
    final extras = <LabValue>[];
    for (final v in checked) {
      final k = key(v.test);
      if (byKey.containsKey(k)) {
        extras.add(v);
      } else {
        byKey[k] = v;
      }
    }

    final counts = <LineOutcome, int>{};
    final notes = <String>[];
    void add(LineOutcome o) => counts[o] = (counts[o] ?? 0) + 1;
    String show(LabValue v) => '${v.value} ${v.unit} [${v.low ?? '-'}–${v.high ?? '-'}]';

    for (final t in truth.lines) {
      final r = byKey.remove(key(t.test));
      if (r == null) {
        add(LineOutcome.missed);
        notes.add('missed  ${t.test}: expected ${show(t)}');
      } else if (exact(t, r)) {
        add(LineOutcome.exact);
      } else if (r.needsCheck) {
        add(LineOutcome.flagged);
        notes.add('flagged ${t.test}: read ${show(r)}, expected ${show(t)}');
      } else {
        add(LineOutcome.silentWrong);
        notes.add('WRONG   ${t.test}: read ${show(r)}, expected ${show(t)}');
      }
    }
    for (final v in [...byKey.values, ...extras]) {
      if (v.needsCheck) {
        add(LineOutcome.extraFlagged);
      } else {
        add(LineOutcome.extraSilent);
        notes.add('EXTRA   ${v.test}: read ${show(v)}, not on the report');
      }
    }
    return ReportScore(truth.id, truth, counts, notes);
  }
}
