/// Nothing that identifies the user leaves the phone.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/pii_scrub.dart';

void main() {
  test('labelled name, keeps age and sex', () {
    final s = PiiScrubber.scrub('Patient Name: Ravi Kumar   Age: 45 Y   Sex: M');
    expect(s, isNot(contains('Ravi')));
    expect(s, contains('[removed]'));
    expect(s, contains('Age: 45'));
  });

  test('honorific names, phones and email', () {
    final s = PiiScrubber.scrub('Mr. Suresh Reddy, 9876543210, suresh@gmail.com');
    expect(s, isNot(contains('Suresh')));
    expect(s, isNot(contains('98765')));
    expect(s, isNot(contains('gmail')));
  });

  test('ID numbers', () {
    expect(PiiScrubber.scrub('Aadhaar: 1234 5678 9012'), isNot(contains('5678')));
    expect(PiiScrubber.scrub('id 1234 5678 9012 end'), 'id [id] end');
    expect(PiiScrubber.scrub('UHID: AB12345  Date: 12/11/2026'), 'UHID: [removed]  Date: 12/11/2026');
    expect(PiiScrubber.scrub('PAN ABCDE1234F'), 'PAN [id]');
  });

  test('medical content is kept', () {
    const lines = 'Test Name: Haemoglobin\nHaemoglobin 13.5 g/dL 13.0 - 17.0\nPlatelet count 250000 /cumm\nTab Pan 40 1-0-0';
    expect(PiiScrubber.scrub(lines), lines);
  });
}
