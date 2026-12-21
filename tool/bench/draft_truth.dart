// Drafts a truth file from what both readers found, for a person to
// CHECK AGAINST THE PDF. Every line starts with "verify": true, and
// tool/lab_bench.dart skips any truth file that still has one — so an
// unchecked draft can never be scored as truth.
//
//   dart run tool/bench/draft_truth.dart r001            # writes bench_data/truth/r001.json
//   dart run tool/bench/draft_truth.dart r001 --force    # overwrite an existing file
//   dart run tool/bench/draft_truth.dart r001 --dir bench_data
//
// When the two readers disagree on a test, the line keeps both readings
// under "candidates" and takes neither as the answer: you fill it in.
// Tests both readers missed are not in the draft: add them yourself.

import 'dart:convert';
import 'dart:io';

import 'package:hux_app/core/vault/lab_bench.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main(List<String> args) {
  final ids = args.where((a) => !a.startsWith('--') && !_isOptValue(args, a)).toList();
  final force = args.contains('--force');
  final di = args.indexOf('--dir');
  final dir = di >= 0 && di + 1 < args.length ? args[di + 1] : 'bench_data';
  if (ids.isEmpty) {
    stderr.writeln('Usage: dart run tool/bench/draft_truth.dart <id> [--force] [--dir bench_data]');
    exit(2);
  }

  for (final id in ids) {
    final report = File('$dir/reports/$id.txt');
    if (!report.existsSync()) {
      stderr.writeln('$id: no ${report.path}');
      continue;
    }
    final out = File('$dir/truth/$id.json');
    if (out.existsSync() && !force) {
      stderr.writeln('$id: ${out.path} exists — add --force to replace it');
      continue;
    }
    final text = report.readAsStringSync();
    final rules = LabBench.readWithRules(text);
    var ai = <LabValue>[];
    final aiFile = File('$dir/medgemma/$id.json');
    if (aiFile.existsSync()) {
      try {
        ai = LabBench.linesFromJson(jsonDecode(aiFile.readAsStringSync()), fromAi: true);
      } catch (_) {}
    }

    Map<String, Object?> row(LabValue v) =>
        {'test': v.test, 'value': v.value, 'unit': v.unit, 'low': v.low, 'high': v.high};

    final byKey = <String, ({LabValue? rules, LabValue? ai})>{};
    for (final v in rules) {
      byKey.putIfAbsent(LabBench.key(v.test), () => (rules: v, ai: null));
    }
    for (final v in ai) {
      final k = LabBench.key(v.test);
      final had = byKey[k];
      if (had == null) {
        byKey[k] = (rules: null, ai: v);
      } else if (had.ai == null) {
        byKey[k] = (rules: had.rules, ai: v);
      }
    }

    var agreed = 0, differ = 0, one = 0;
    final lines = <Map<String, Object?>>[];
    for (final e in byKey.values) {
      final r = e.rules, a = e.ai;
      if (r != null && a != null && LabBench.exact(r, a)) {
        agreed++;
        lines.add({...row(r), 'verify': true});
      } else if (r != null && a != null) {
        differ++;
        lines.add({
          'test': r.test,
          'value': null,
          'unit': '',
          'low': null,
          'high': null,
          'verify': true,
          'candidates': {'rules': row(r), 'medgemma': row(a)},
        });
      } else {
        one++;
        final v = (r ?? a)!;
        lines.add({...row(v), 'verify': true, 'only': r != null ? 'rules' : 'medgemma'});
      }
    }

    out.parent.createSync(recursive: true);
    out.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'lab': 'unknown',
      'format': 'pdf',
      'language': 'en',
      'note': 'DRAFT. Check every line against the PDF, fix it, then delete "verify" (and "candidates"/"only"). '
          'Delete lines that are not test results. Add tests both readers missed.',
      'lines': lines,
    }));
    stdout.writeln('$id: ${lines.length} lines drafted — $agreed both agree, $differ disagree (you fill), '
        '$one found by one reader only → ${out.path}');
  }
}

bool _isOptValue(List<String> args, String a) {
  final i = args.indexOf(a);
  return i > 0 && args[i - 1] == '--dir';
}
