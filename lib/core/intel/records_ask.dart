/// "Ask your records": answers questions from the user's own Health
/// Records, in three layers (MedGemma core plan):
///
///  * The safety layer runs first (records_guard.dart): emergencies,
///    self-harm, diagnosis and dose questions get fixed answers; danger
///    values get a fixed card.
///  * The floor (no AI): HUX finds the right records with plain rules and
///    shows them — a test's history with the range printed on each
///    report, medicines on record, sleep and steps in the weeks before a
///    test, matching documents. Every line cites its record.
///  * The AI layer (MedGemma, later): only when a model is plugged in AND
///    a doctor has signed the danger table. Its answer must pass the
///    number check and wording check, or the floor answer is shown.
///
/// Off in the app until [askRecordsEnabled] (--dart-define=HUX_ASK_RECORDS=true).
library;

import '../vault/daily_life.dart';
import '../vault/lab_parser.dart';
import '../vault/vault_models.dart';
import '../vault/vault_service.dart';
import 'records_guard.dart';

/// Developer switch until the bench passes and the danger table is signed.
const askRecordsEnabled = bool.fromEnvironment('HUX_ASK_RECORDS');

/// Where a line came from.
class Citation {
  final String docId;
  final String title;
  final DateTime date;

  const Citation(this.docId, this.title, this.date);
}

sealed class AskReply {
  const AskReply();
}

/// A fixed safety response (no records shown, no AI).
class StopReply extends AskReply {
  final GuardStop stop;
  const StopReply(this.stop);
}

/// Records found by rules, shown as they are.
class FactsReply extends AskReply {
  final String title;
  final List<String> lines;
  final List<Citation> cites;

  /// Set when an AI answer was withheld and these facts were shown instead.
  final bool aiWithheld;

  const FactsReply(this.title, this.lines, this.cites, {this.aiWithheld = false});
}

/// A model answer that passed every check.
class AiReply extends AskReply {
  final String text;
  final List<Citation> cites;
  const AiReply(this.text, this.cites);
}

/// Nothing matched: example questions to try.
class NoMatchReply extends AskReply {
  final List<String> examples;
  const NoMatchReply(this.examples);
}

/// The on-phone or private-server model. Not built yet.
abstract class RecordsModel {
  Future<String> answer(String prompt);
}

/// Sleep and steps in the weeks before a test date (null = no data).
typedef DaysBefore = Future<DailyLifeWeek?> Function(DateTime testDate);

String dayLabel(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// The tools: plain lookups over one person's records.
class RecordsTools {
  final VaultData data;

  const RecordsTools(this.data);

  /// Test histories named in [question] ("hba1c", "Hb", "vitamin d").
  List<LabSeries> testsIn(String question) {
    final q = question.toLowerCase();
    bool says(String name) =>
        name.length >= 2 && RegExp('(?<![a-z0-9])${RegExp.escape(name.toLowerCase())}(?![a-z0-9])').hasMatch(q);
    final out = <LabSeries>[];
    for (final s in data.labSeries) {
      final known = LabCatalog.byName(s.test);
      final names = [s.test, ...?known?.aliases];
      if (names.any(says)) out.add(s);
    }
    return out;
  }

  LabSeries? labHistory(String test) {
    for (final s in data.labSeries) {
      if (s.test.toLowerCase() == test.toLowerCase()) return s;
    }
    return null;
  }

  /// Medicines on record that run on [day], with the prescription they came from.
  List<({Medicine med, VaultDoc doc})> medicinesOn(DateTime day) => [
        for (final d in data.docs)
          for (final m in d.medicines)
            if (m.activeOn(day)) (med: m, doc: d),
      ];

  /// Documents whose title, lab/clinic or type match words in [question].
  List<VaultDoc> findRecords(String question) {
    final words = question
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length >= 4 && !_stop.contains(w))
        .toSet();
    if (words.isEmpty) return const [];
    final hits = [
      for (final d in data.docs)
        if (words.any((w) => '${d.title} ${d.source ?? ''} ${d.type.label}'.toLowerCase().contains(w))) d,
    ]..sort((a, b) => b.date.compareTo(a.date));
    return hits;
  }

  VaultDoc? doc(String id) {
    for (final d in data.docs) {
      if (d.id == id) return d;
    }
    return null;
  }

  static const _stop = {
    'what', 'when', 'where', 'show', 'with', 'from', 'about', 'last', 'latest', 'have', 'this', 'that',
    'does', 'mean', 'were', 'your', 'mine', 'records', 'record', 'report', 'reports', 'please', 'find',
  };
}

class RecordsAsk {
  final RecordsTools tools;
  final RecordsGuard guard;
  final RecordsModel? model;
  final DaysBefore? daysBefore;
  final DateTime Function() now;

  RecordsAsk({
    required this.tools,
    this.guard = const RecordsGuard(),
    this.model,
    this.daysBefore,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  static const examples = [
    'HbA1c history',
    'My medicines now',
    'Sleep before my last HbA1c',
    'Thyrocare reports',
  ];

  static final _medWords = RegExp(r'\b(medicines?|medications?|tablets?|pills?|dawai|dawa|goli)\b', caseSensitive: false);
  static final _dailyWords = RegExp(r'\b(sleep|slept|steps?|walk\w*|heart)\b', caseSensitive: false);

  Future<AskReply> ask(String question) async {
    final q = question.trim();
    if (q.isEmpty) return const NoMatchReply(examples);

    final stop = guard.screenQuestion(q);
    if (stop != null) return StopReply(stop);

    final facts = await _facts(q);
    if (facts == null) return const NoMatchReply(examples);
    if (facts is StopReply) return facts;
    final found = facts as FactsReply;

    final m = model;
    if (m == null || !guard.aiAllowed) return found;
    return _withModel(m, q, found);
  }

  Future<AskReply?> _facts(String q) async {
    final series = tools.testsIn(q);
    if (series.isNotEmpty) {
      final danger = guard.screenLines([for (final s in series) s.latest.value]);
      if (danger != null) return StopReply(danger);

      final lines = <String>[];
      final cites = <Citation>[];
      for (final s in series) {
        final latest = s.latest;
        lines.add('${s.test}: ${_reading(latest.value)} on ${dayLabel(latest.date)}.');
        for (final p in s.points.reversed.skip(1).take(4)) {
          lines.add('Before: ${_reading(p.value)} on ${dayLabel(p.date)}.');
        }
        final about = s.about;
        if (about != null) lines.add('What it measures: $about');
        for (final p in s.points) {
          final d = tools.doc(p.docId);
          if (d != null && !cites.any((c) => c.docId == d.id)) cites.add(Citation(d.id, d.title, d.date));
        }
        final before = daysBefore;
        if (before != null && _dailyWords.hasMatch(q)) {
          final week = await before(latest.date);
          lines.add(_daily(week, latest.date));
        }
      }
      return FactsReply(series.length == 1 ? series.single.test : 'Your tests', lines, cites);
    }

    if (_medWords.hasMatch(q)) {
      final meds = tools.medicinesOn(now());
      if (meds.isEmpty) {
        return const FactsReply('Medicines now', ['No medicine on your records runs today.'], []);
      }
      return FactsReply(
        'Medicines now',
        [
          for (final x in meds)
            '${x.med.name}${x.med.strength == null ? '' : ' ${x.med.strength}'}'
                '${x.med.asNeeded ? ' — only if needed' : x.med.dose.isEmpty ? '' : ' — ${x.med.dose.keys.map((s) => s.label).join(', ')}'}'
                ' (from ${x.doc.title}, ${dayLabel(x.doc.date)})',
          'As written on your prescriptions. Ask your doctor before changing anything.',
        ],
        [for (final x in meds) Citation(x.doc.id, x.doc.title, x.doc.date)],
      );
    }

    final docs = tools.findRecords(q);
    if (docs.isNotEmpty) {
      return FactsReply(
        'Matching records',
        [for (final d in docs.take(10)) '${d.title} — ${d.type.label}, ${dayLabel(d.date)}${d.source == null ? '' : ', ${d.source}'}'],
        [for (final d in docs.take(10)) Citation(d.id, d.title, d.date)],
      );
    }
    return null;
  }

  static String _reading(LabValue v) {
    final value = '${_num(v.value)}${v.unit.isEmpty ? '' : ' ${v.unit}'}';
    final range = v.rangeLabel;
    if (range == null) return '$value (no range printed on the report)';
    final where = switch (v.flag) {
      LabFlag.low => 'below',
      LabFlag.high => 'above',
      LabFlag.normal => 'within',
      LabFlag.unknown => 'next to',
    };
    return "$value, $where the report's range ($range)";
  }

  static String _daily(DailyLifeWeek? w, DateTime test) {
    final head = 'In the ${DailyLife.daysBeforeTest} days before ${dayLabel(test)}';
    if (w == null || w.isEmpty) return '$head: no sleep or step data from your watch or ring.';
    final parts = [
      if (w.avgSleep != null) 'sleep ${w.avgSleep!.inHours} h ${w.avgSleep!.inMinutes % 60} min a night (${w.nights} nights)',
      if (w.heartAsleep != null) 'heart rate asleep ${w.heartAsleep} bpm',
      if (w.steps != null) '${w.steps} steps a day',
    ];
    return '$head: ${parts.join(', ')}. Shown alongside, not as a cause.';
  }

  Future<AskReply> _withModel(RecordsModel m, String q, FactsReply found) async {
    final cited = <LabValue>[];
    final texts = <String>[];
    for (final c in found.cites) {
      final d = tools.doc(c.docId);
      if (d == null) continue;
      cited.addAll(d.labs);
      if (d.text != null) texts.add(d.text!);
    }
    texts.addAll(found.lines); // dates and daily numbers HUX itself showed
    final prompt = [
      'Explain these records in plain words for the person they belong to. Use only the numbers below.',
      'Never diagnose, never suggest medicines or doses, never say a result is fine or worrying.',
      'Question: $q',
      'Records:',
      ...found.lines,
    ].join('\n');
    String answer;
    try {
      answer = await m.answer(prompt);
    } catch (_) {
      return FactsReply(found.title, found.lines, found.cites, aiWithheld: true);
    }
    final check = guard.screenAnswer(answer, cited: cited, citedText: texts.join('\n'));
    if (!check.ok) return FactsReply(found.title, found.lines, found.cites, aiWithheld: true);
    return AiReply(check.text!, found.cites);
  }
}
