// Lab-reading test bench runner.
//
//   dart run tool/lab_bench.dart                 # rules + medgemma (if present)
//   dart run tool/lab_bench.dart --dir bench_data --reader rules
//
// Folder layout (git-ignored; de-identified reports only, see
// tool/bench/README.md):
//   bench_data/reports/<id>.txt    report text, one row per line
//   bench_data/truth/<id>.json     hand-typed truth
//   bench_data/medgemma/<id>.json  MedGemma output (tool/bench/run_medgemma.sh)
//
// Writes bench_data/results/<reader>-<date>.md and prints the totals.
// Exit code 1 when a reader misses a target.

import 'dart:convert';
import 'dart:io';

import 'package:hux_app/core/vault/lab_bench.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main(List<String> args) {
  String opt(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final dir = Directory(opt('dir', 'bench_data'));
  final which = opt('reader', 'both');
  final reports = Directory('${dir.path}/reports');
  if (!reports.existsSync()) {
    stderr.writeln('No ${reports.path}/ folder. See tool/bench/README.md.');
    exit(2);
  }

  final ids = [
    for (final f in reports.listSync().whereType<File>())
      if (f.path.endsWith('.txt')) f.uri.pathSegments.last.replaceAll('.txt', ''),
  ]..sort();

  final readers = <String, List<LabValue>? Function(String id, String text)>{
    if (which == 'rules' || which == 'both') 'rules': (id, text) => LabBench.readWithRules(text),
    if (which == 'medgemma' || which == 'both')
      'medgemma': (id, text) {
        final f = File('${dir.path}/medgemma/$id.json');
        if (!f.existsSync()) return null;
        try {
          return LabBench.linesFromJson(jsonDecode(f.readAsStringSync()), fromAi: true);
        } catch (_) {
          return const []; // unreadable output counts as nothing read
        }
      },
  };

  var failed = false;
  for (final entry in readers.entries) {
    final scores = <ReportScore>[];
    final unverified = <String>[];
    var skipped = 0;
    for (final id in ids) {
      final truthFile = File('${dir.path}/truth/$id.json');
      if (!truthFile.existsSync()) {
        skipped++;
        continue;
      }
      final truthRaw = truthFile.readAsStringSync();
      // A draft from tool/bench/draft_truth.dart that isn't fully checked.
      if (RegExp(r'"verify"\s*:\s*true').hasMatch(truthRaw)) {
        unverified.add(id);
        skipped++;
        continue;
      }
      final text = File('${reports.path}/$id.txt').readAsStringSync();
      final read = entry.value(id, text);
      if (read == null) {
        skipped++;
        continue;
      }
      final truth = BenchTruth.fromJson(id, jsonDecode(truthRaw) as Map<String, Object?>);
      scores.add(LabBench.score(truth, read, text));
    }
    if (unverified.isNotEmpty) {
      stdout.writeln('${entry.key}: skipped unchecked drafts: ${unverified.join(', ')}');
    }
    if (scores.isEmpty) {
      stdout.writeln('${entry.key}: no scored reports ($skipped skipped)');
      continue;
    }
    final summary = BenchSummary(entry.key, scores);
    final out = _markdown(summary, skipped);
    final results = Directory('${dir.path}/results')..createSync(recursive: true);
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final file = File('${results.path}/${entry.key}-$day.md')..writeAsStringSync(out);

    final pct = (summary.exactRate() * 100).toStringAsFixed(1);
    stdout.writeln('${entry.key}: ${summary.passes ? 'PASS' : 'FAIL'} — exact $pct% of '
        '${summary.truthLines()} lines, silently wrong ${summary.silent()}, '
        '${scores.length} reports ($skipped skipped) → ${file.path}');
    if (!summary.passes) failed = true;
  }
  exit(failed ? 1 : 0);
}

String _markdown(BenchSummary s, int skipped) {
  final b = StringBuffer();
  String pct(double x) => '${(x * 100).toStringAsFixed(1)}%';
  b.writeln('# Lab bench — ${s.reader}');
  b.writeln();
  b.writeln('Result: **${s.passes ? 'PASS' : 'FAIL'}** (target: ${pct(BenchSummary.exactTarget)} exact, 0 silently wrong)');
  b.writeln();
  b.writeln('| Measure | Value |');
  b.writeln('|---|---|');
  b.writeln('| Reports scored | ${s.reports.length} ($skipped skipped) |');
  b.writeln('| Truth lines | ${s.truthLines()} |');
  b.writeln('| Exact | ${s.count(LineOutcome.exact)} (${pct(s.exactRate())}) |');
  b.writeln('| Flagged for the user | ${s.count(LineOutcome.flagged)} |');
  b.writeln('| Missed | ${s.count(LineOutcome.missed)} |');
  b.writeln('| Silently wrong | ${s.count(LineOutcome.silentWrong)} |');
  b.writeln('| Made-up lines shown as fact | ${s.count(LineOutcome.extraSilent)} |');
  b.writeln('| Extra lines flagged | ${s.count(LineOutcome.extraFlagged)} |');

  void breakdown(String title, String Function(BenchTruth t) key) {
    b.writeln();
    b.writeln('## By $title');
    b.writeln();
    b.writeln('| $title | Reports | Lines | Exact | Silently wrong |');
    b.writeln('|---|---|---|---|---|');
    final groups = s.groupBy(key).entries.toList()..sort((a, c) => a.key.compareTo(c.key));
    for (final g in groups) {
      b.writeln('| ${g.key} | ${g.value.length} | ${s.truthLines(g.value)} | ${pct(s.exactRate(g.value))} | ${s.silent(g.value)} |');
    }
  }

  breakdown('lab', (t) => t.lab);
  breakdown('format', (t) => t.format);
  breakdown('language', (t) => t.language);

  b.writeln();
  b.writeln('## Lines to fix');
  for (final r in s.reports.where((r) => r.notes.isNotEmpty)) {
    b.writeln();
    b.writeln('**${r.id}** (${r.truth.lab}, ${r.truth.format})');
    b.writeln();
    for (final n in r.notes) {
      b.writeln('- `$n`');
    }
  }
  return b.toString();
}
