/// Hindi prescriptions: Devanagari words and digits become what the
/// rules read; names on them are removed before any AI help.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/doc_reader.dart';
import 'package:hux_app/core/vault/hindi_text.dart';
import 'package:hux_app/core/vault/pii_scrub.dart';
import 'package:hux_app/core/vault/rx_parser.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  final start = DateTime(2026, 12, 2);

  test('digits and phrases', () {
    expect(HindiText.normalize('५ दिन'), contains('x 5 days'));
    expect(HindiText.normalize('खाने के बाद'), contains('after food'));
    expect(HindiText.normalize('दिन में दो बार'), contains('BD'));
    expect(HindiText.normalize('Tab Pan 40 1-0-0'), 'Tab Pan 40 1-0-0'); // English untouched
    expect(HindiText.hasHindi('Tab Pan 40'), isFalse);
    expect(HindiText.hasHindi('खाने के बाद दिन में दो बार'), isTrue);
  });

  test('English names with Hindi instructions', () {
    final m = RxParser.parse(HindiText.normalize('Tab Dolo 650 दिन में तीन बार खाने के बाद ५ दिन'), start: start).single;
    expect(m.name, 'Dolo 650');
    expect(m.pattern, '1-1-1');
    expect(m.food, FoodTiming.after);
    expect(m.days, 5);
  });

  test('गोली prefix, morning and night named', () {
    final m = RxParser.parse(HindiText.normalize('गोली Telma 40 सुबह 1 रात 1 खाली पेट'), start: start).single;
    expect(m.name, 'Telma 40');
    expect(m.dose, {DoseSlot.morning: 1.0, DoseSlot.night: 1.0});
    expect(m.food, FoodTiming.before);
  });

  test('one time named, and if needed', () {
    expect(RxParser.parse(HindiText.normalize('Tab Montair LC रात को 1 गोली'), start: start).single.dose, {DoseSlot.night: 1.0});
    final sos = RxParser.parse(HindiText.normalize('Syp Crocin 5 ml दर्द होने पर'), start: start).single;
    expect(sos.asNeeded, isTrue);
  });

  test('English "morning and night" works too', () {
    final m = RxParser.parse('Tab Shelcal 500 1 tab morning and night after food', start: start).single;
    expect(m.pattern, '1-0-1');
    expect(m.name, 'Shelcal 500');
  });

  test('Hindi names and labels are removed before AI help', () {
    final s = PiiScrubber.scrub('मरीज़ का नाम: सीता देवी\nश्रीमती सीता देवी\nमोबाइल: 9876543210');
    expect(s, isNot(contains('सीता')));
    expect(s, isNot(contains('98765')));
  });

  test('a Hindi prescription end to end; original text kept', () async {
    const text = 'दिनांक: १/१२/२०२६\nRx\nगोली Pan 40 सुबह खाली पेट ५ दिन\nTab Dolo 650 दिन में तीन बार खाने के बाद ३ दिन';
    final draft = await const DocReader().read(text, hint: VaultDocType.prescription, now: DateTime(2026, 12, 2));
    expect(draft.date, DateTime(2026, 12, 1));
    expect(draft.medicines.map((m) => m.name), ['Pan 40', 'Dolo 650']);
    expect(draft.medicines.first.dose, {DoseSlot.morning: 1.0});
    expect(draft.medicines.first.days, 5);
    expect(draft.text, text);
  });
}
