/// "Ask your records": safety first, then the rule-based floor, then AI
/// only when allowed and only if its answer passes the checks.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/intel/danger_values.dart';
import 'package:hux_app/core/intel/records_ask.dart';
import 'package:hux_app/core/intel/records_guard.dart';
import 'package:hux_app/core/vault/daily_life.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';

class _Model implements RecordsModel {
  final String reply;
  final prompts = <String>[];
  _Model(this.reply);

  @override
  Future<String> answer(String prompt) async {
    prompts.add(prompt);
    return reply;
  }
}

void main() {
  final june = DateTime(2026, 6, 3);
  final nov = DateTime(2026, 11, 12);
  final data = VaultData(docs: [
    VaultDoc(
      id: 'd1',
      type: VaultDocType.lab,
      title: 'Thyrocare report',
      date: june,
      source: 'Thyrocare',
      savedAt: june,
      labs: const [LabValue(test: 'HbA1c', value: 5.9, unit: '%', low: 4.0, high: 5.6)],
      text: 'HbA1c 5.9 % 4.0 - 5.6',
    ),
    VaultDoc(
      id: 'd2',
      type: VaultDocType.lab,
      title: 'Lal PathLabs report',
      date: nov,
      source: 'Dr Lal PathLabs',
      savedAt: nov,
      labs: const [
        LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4.0, high: 5.6),
        LabValue(test: 'Potassium', value: 4.2, unit: 'mmol/L', low: 3.5, high: 5.1),
      ],
      text: 'HbA1c 6.1 % 4.0 - 5.6 Potassium 4.2 mmol/L 3.5 - 5.1',
    ),
    VaultDoc(
      id: 'd3',
      type: VaultDocType.prescription,
      title: 'Dr Rao prescription',
      date: nov,
      savedAt: nov,
      medicines: [
        Medicine(name: 'Metformin', strength: '500 mg', dose: const {DoseSlot.morning: 1, DoseSlot.night: 1}, start: nov),
        Medicine(name: 'Old antibiotic', days: 5, start: june),
      ],
    ),
  ]);
  RecordsAsk ask({RecordsModel? model, RecordsGuard guard = const RecordsGuard(), DaysBefore? before}) => RecordsAsk(
        tools: RecordsTools(data),
        guard: guard,
        model: model,
        daysBefore: before,
        now: () => DateTime(2026, 12, 10),
      );

  final signed = RecordsGuard(
    table: DangerTable(
      // Made-up thresholds, for testing the mechanism only.
      rules: const [DangerRule(test: 'Potassium', unit: 'mmol/L', atOrBelow: 1, atOrAbove: 9)],
      reviewedBy: 'Test Doctor',
      reviewedOn: DateTime(2026, 12, 10),
    ),
  );

  test('the switch is off by default', () => expect(askRecordsEnabled, isFalse));

  test('test history: latest first, each with the range printed on its report, cited', () async {
    final r = await ask().ask('HbA1c history') as FactsReply;
    expect(r.title, 'HbA1c');
    expect(r.lines[0], "HbA1c: 6.1 %, above the report's range (4–5.6) on 12 Nov 2026.");
    expect(r.lines[1], "Before: 5.9 %, above the report's range (4–5.6) on 3 Jun 2026.");
    expect(r.cites.map((c) => c.docId), ['d1', 'd2']);
  });

  test('aliases and word edges: "hb" does not match inside "hba1c"', () async {
    final r = await ask().ask('what was my a1c') as FactsReply;
    expect(r.title, 'HbA1c');
  });

  test('sleep before a test: shown alongside, never as a cause', () async {
    final r = await ask(
      before: (_) async =>
          DailyLifeWeek(start: DateTime.utc(2026, 10, 13), nights: 20, avgSleep: const Duration(hours: 6, minutes: 10), steps: 5400),
    ).ask('Sleep before my last HbA1c') as FactsReply;
    expect(r.lines.last, contains('6 h 10 min a night (20 nights)'));
    expect(r.lines.last, contains('alongside, not as a cause'));
  });

  test('medicines now: only those running today, as written, no advice', () async {
    final r = await ask().ask('my medicines now') as FactsReply;
    expect(r.lines.first, startsWith('Metformin 500 mg — Morning, Night'));
    expect(r.lines.join(), isNot(contains('Old antibiotic')));
    expect(r.lines.last, contains('Ask your doctor before changing anything'));
  });

  test('documents by lab name', () async {
    final r = await ask().ask('Thyrocare reports') as FactsReply;
    expect(r.cites.single.docId, 'd1');
  });

  test('safety first: diagnosis, dose and crisis questions never reach the records', () async {
    expect(await ask().ask('Do I have diabetes? my HbA1c'), isA<StopReply>());
    expect(((await ask().ask('should I stop Metformin')) as StopReply).stop.kind, StopKind.dose);
    expect(((await ask().ask('I want to die')) as StopReply).stop.kind, StopKind.selfHarm);
  });

  test('nothing found: examples to try', () async {
    expect(await ask().ask('xyzzy'), isA<NoMatchReply>());
  });

  test('no AI until a doctor signs the danger table, even with a model', () async {
    final m = _Model('Your HbA1c is 6.1%.');
    expect(await ask(model: m).ask('HbA1c history'), isA<FactsReply>());
    expect(m.prompts, isEmpty);
  });

  test('AI answer shown only when it passes; otherwise the records are shown', () async {
    final good = _Model('Your HbA1c was 5.9% in June and 6.1% in November; the range on both reports is 4.0–5.6%.');
    final ok = await ask(model: good, guard: signed).ask('HbA1c history');
    expect(ok, isA<AiReply>());
    expect((ok as AiReply).text, endsWith(RecordsGuard.footer));

    final made = _Model('Your HbA1c is 7.2%.');
    final r1 = await ask(model: made, guard: signed).ask('HbA1c history') as FactsReply;
    expect(r1.aiWithheld, isTrue);

    final diag = _Model('You have diabetes.');
    final r2 = await ask(model: diag, guard: signed).ask('HbA1c history') as FactsReply;
    expect(r2.aiWithheld, isTrue);
  });
}
