/// Rules first; the optional AI helper only fills gaps, only sees
/// scrubbed text, and everything it adds must be checked.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/doc_reader.dart';
import 'package:hux_app/core/vault/vault_models.dart';

class _FakeAi implements DocStructurer {
  String? sent;
  bool fail = false;

  @override
  Future<AiDocResult> structure(String scrubbedText, VaultDocType type) async {
    sent = scrubbedText;
    if (fail) throw StateError('offline');
    return AiDocResult.fromJson({
      'medicines': [
        {'name': 'Azithral 500', 'form': 'tab', 'pattern': '1-0-0', 'food': 'after', 'days': 3},
      ],
      'labs': <Object>[],
      'findings': '',
    });
  }
}

void main() {
  final now = DateTime(2026, 11, 17);
  const messy = 'Patient Name: Ravi Kumar   Age: 45\nDate: 15/11/2026\nRx\nAzithral 500 - one tablet every day for three days';

  test('rules alone: lab report with title, date and flags', () async {
    final draft = await const DocReader().read(
      'Reported on: 12/11/2026\nHaemoglobin 12.1 g/dL 13 - 17\nTSH 3.1 µIU/mL 0.4 - 4.0\nHbA1c 5.4 % 4.0 - 5.6',
      now: now,
    );
    expect(draft.type, VaultDocType.lab);
    expect(draft.date, DateTime(2026, 11, 12));
    expect(draft.labs.length, 3);
    expect(draft.labs.first.flag, LabFlag.low);
    expect(draft.title, 'Lab report · Haemoglobin, TSH…');
  });

  test('X-ray report: body part, side and the impression', () async {
    final draft = await const DocReader().read(
      'X-RAY RIGHT WRIST AP AND LATERAL VIEWS\nIMPRESSION: Undisplaced fracture of the scaphoid.\nDr. K Rao',
      now: now,
    );
    expect(draft.type, VaultDocType.imaging);
    expect(draft.part, BodyPart.wrist);
    expect(draft.side, BodySide.right);
    expect(draft.findings, 'Undisplaced fracture of the scaphoid.');
    expect(draft.title, 'Wrist X-ray');
  });

  test('AI helper fills gaps from scrubbed text; its lines must be checked', () async {
    final ai = _FakeAi();
    final draft = await DocReader(ai: ai).read(messy, hint: VaultDocType.prescription, allowAi: true, now: now);
    expect(ai.sent, isNot(contains('Ravi')));
    final m = draft.medicines.single;
    expect(m.name, 'Azithral 500');
    expect(m.pattern, '1-0-0');
    expect(m.days, 3);
    expect(m.fromAi, isTrue);
    expect(m.needsCheck, isTrue);
    expect(draft.aiUsed, isTrue);
  });

  test('no consent, no AI call', () async {
    final ai = _FakeAi();
    final draft = await DocReader(ai: ai).read(messy, hint: VaultDocType.prescription, now: now);
    expect(ai.sent, isNull);
    expect(draft.aiUsed, isFalse);
  });

  test('AI failure keeps the rules result and says so', () async {
    final ai = _FakeAi()..fail = true;
    final draft = await DocReader(ai: ai).read(messy, hint: VaultDocType.prescription, allowAi: true, now: now);
    expect(draft.aiFailed, isTrue);
  });
}
