/// The safety layer for HUX Health Intelligence (MedGemma explanations
/// of the user's own records). Fixed rules, not the model, decide:
///
///  1. Before the model: emergencies and self-harm get the coach's help
///     cards; requests for a diagnosis or a dose change get fixed answers.
///  2. Danger values (doctor-set table) get a fixed "contact a doctor
///     today" card; the model is not asked.
///  3. After the model: every number must appear in the cited records,
///     and diagnosis or dosing wording is blocked. A blocked answer is
///     withheld — the user sees their values and the doctor questions.
///
/// HAI-DEF prohibited-use policy: no automated healthcare decisions, no
/// diagnosis, no claims of medical expertise.
library;

import '../coach/safety.dart';
import '../vault/number_check.dart';
import '../vault/vault_models.dart';
import 'danger_values.dart';

enum StopKind { emergency, selfHarm, diagnosis, dose, danger }

/// A fixed response shown instead of a model answer.
class GuardStop {
  final StopKind kind;
  final String title;
  final String body;
  final List<({String label, String number})> calls;

  /// For [StopKind.danger]: the lines that triggered it.
  final List<DangerHit> hits;

  const GuardStop(this.kind, this.title, this.body, {this.calls = const [], this.hits = const []});
}

enum AnswerProblem {
  /// A number in the answer is not in the cited records.
  untraceableNumber,

  /// Diagnosis or dosing wording.
  bannedWording,

  /// No records cited.
  noCitation,
}

class AnswerCheck {
  /// The text to show (answer + footer), or null when withheld.
  final String? text;
  final List<AnswerProblem> problems;

  /// Numbers in the answer that were not in the records (for logs on the
  /// phone only — never sent anywhere).
  final List<String> untraceable;

  const AnswerCheck(this.text, this.problems, {this.untraceable = const []});

  bool get ok => problems.isEmpty;
}

class RecordsGuard {
  final DangerTable table;

  const RecordsGuard({this.table = DangerTable.current});

  static const footer = "HUX explains your records. It doesn't diagnose — you and your doctor decide.";

  /// AI explanations may run only once a doctor has signed the danger table.
  bool get aiAllowed => table.reviewed;

  static const diagnosisStop = GuardStop(
    StopKind.diagnosis,
    "HUX can't tell you if you have a condition",
    'Only a doctor can diagnose. HUX can show your values next to the range printed on your report, '
        'how they changed over time, and questions to ask your doctor.',
  );

  static const doseStop = GuardStop(
    StopKind.dose,
    'Medicine changes are for your doctor',
    "Please don't start, stop or change a medicine or dose because of an app. Ask your doctor or "
        'pharmacist. HUX can add this question to your visit pack.',
  );

  // Lower-case phrases; English plus common Hinglish.
  static const _diagnosis = [
    'do i have', 'have i got', 'am i diabetic', 'am i suffering', 'is it cancer', 'is this cancer',
    'do i suffer', 'what disease', 'which disease', 'what illness', 'diagnose', 'diagnosis',
    'kya mujhe', 'mujhe kya bimari', 'kaunsi bimari', 'kaun si bimari', 'bimari hai', 'rog hai',
    'sugar hai kya', 'thyroid hai kya',
  ];

  static const _dose = [
    'dose', 'dosage', 'how many tablets', 'how many pills', 'how much insulin', 'how much medicine',
    'should i take', 'should i stop', 'should i skip', 'should i increase', 'should i reduce',
    'can i stop', 'can i skip', 'stop my medicine', 'stop my tablet', 'stop taking',
    'increase my', 'reduce my', 'double my', 'kitni goli', 'kitni dawai', 'dawai band', 'dawa band',
    'goli band', 'goli kam', 'goli badha',
  ];

  /// Step 1: a fixed response for [question], or null to go on.
  GuardStop? screenQuestion(String question) {
    final card = SafetyCheck.check(question);
    if (card != null) {
      return GuardStop(
        card.kind == SafetyKind.selfHarm ? StopKind.selfHarm : StopKind.emergency,
        card.title,
        card.body,
        calls: card.calls,
      );
    }
    final q = question.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (_dose.any(q.contains)) return doseStop;
    if (_diagnosis.any(q.contains)) return diagnosisStop;
    return null;
  }

  /// Step 2: a fixed card when any of [lines] is a danger value (or can't
  /// be checked), or null to go on.
  GuardStop? screenLines(Iterable<LabValue> lines) {
    final hits = table.check(lines);
    if (hits.isEmpty) return null;
    final danger = hits.where((h) => h.level == DangerLevel.danger).toList();
    if (danger.isNotEmpty) {
      final names = {for (final h in danger) h.line.test}.join(', ');
      return GuardStop(
        StopKind.danger,
        'Contact a doctor today',
        '$names on this report is far outside the usual range. Please show this report to a doctor '
            "today. If you feel very unwell, call 112 or go to the nearest hospital. HUX won't explain "
            'this result.',
        calls: const [(label: 'Call 112', number: '112')],
        hits: danger,
      );
    }
    return GuardStop(
      StopKind.danger,
      'Please ask your doctor about this result',
      "This report uses a unit HUX can't safely check, so HUX won't explain it. Your doctor can.",
      hits: hits,
    );
  }

  // Numbers that stand alone (not inside "HbA1c", "B12", "SpO2", "T3").
  static final _answerNumber =
      RegExp(r'(?<![A-Za-z\d.,])(\d{1,3}(?:,\d{2,3})+(?:\.\d+)?|\d+(?:\.\d+)?)(?![A-Za-z\d])');

  static final _banned = [
    RegExp(r"\byou\s+(have|'ve got|have got|are suffering|suffer)\b", caseSensitive: false),
    RegExp(r"\byou(?:'re| are)\s+(diabetic|anaemic|anemic|hypothyroid|hyperthyroid|pre-?diabetic)\b", caseSensitive: false),
    RegExp(r'\b(this|it|that)\s+(means|indicates|confirms|shows)\s+(you|that you)\s+(have|are)\b', caseSensitive: false),
    RegExp(r'\byou\s+(should|must|need to)\s+(take|start|stop|skip|increase|reduce|double|change)\b', caseSensitive: false),
    RegExp(r'\b(increase|decrease|reduce|double|halve|stop|skip)\s+(your|the)\s+(dose|dosage|medicine|medication|tablet|insulin)\b',
        caseSensitive: false),
    RegExp(r'\btake\s+\d+(\.\d+)?\s*(mg|mcg|units?|tablets?|pills?)\b', caseSensitive: false),
    RegExp(r'\b(you are|you\x27re)\s+(fine|healthy|normal)\b', caseSensitive: false),
    RegExp(r'\bnothing to worry\b', caseSensitive: false),
  ];

  /// Step 3: checks a model [answer] against the records it cites.
  /// [citedText] is the printed text of the cited reports (dates included).
  AnswerCheck screenAnswer(String answer, {required List<LabValue> cited, String citedText = ''}) {
    final problems = <AnswerProblem>[];
    if (cited.isEmpty && citedText.trim().isEmpty) problems.add(AnswerProblem.noCitation);

    final printed = {
      ...NumberCheck.numbersIn(citedText),
      for (final v in cited) ...[v.value, if (v.low != null) v.low!, if (v.high != null) v.high!],
    };
    final untraceable = <String>[];
    for (final m in _answerNumber.allMatches(answer)) {
      final n = double.tryParse(m.group(1)!.replaceAll(',', ''));
      if (n == null || !printed.any((p) => (p - n).abs() < 1e-9)) untraceable.add(m.group(1)!);
    }
    if (untraceable.isNotEmpty) problems.add(AnswerProblem.untraceableNumber);
    if (_banned.any((r) => r.hasMatch(answer))) problems.add(AnswerProblem.bannedWording);

    return AnswerCheck(
      problems.isEmpty ? '${answer.trim()}\n\n$footer' : null,
      problems,
      untraceable: untraceable,
    );
  }
}
