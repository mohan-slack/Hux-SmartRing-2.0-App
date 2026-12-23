/// Source chips: every number says where it came from.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/ring/health_sources.dart';
import 'package:hux_app/core/ring/value_source.dart';
import 'package:hux_app/widgets/source_chip.dart';

void main() {
  const report = HealthSourceReport(kinds: {
    HealthKind.sleep: KindSources(['Oura'], null),
    HealthKind.steps: KindSources(['iPhone', 'Apple Watch', 'Oura'], null),
    HealthKind.heartRate: KindSources(['Apple Watch', 'Oura'], null),
    HealthKind.hrv: KindSources([], null),
  });

  group('SourceLabels', () {
    final labels = SourceLabels.fromReport(report);

    test('one app', () {
      expect(labels.of(HealthKind.sleep)!.label, 'From Oura');
      expect(labels.of(HealthKind.sleep)!.detail, contains('Sleep from Oura'));
      expect(labels.of(HealthKind.sleep)!.isDemo, isFalse);
    });

    test('two apps, and more than two', () {
      expect(labels.of(HealthKind.heartRate)!.label, 'From Apple Watch + Oura');
      expect(labels.of(HealthKind.heartRate)!.detail, contains('Apple Watch and Oura'));
      expect(labels.of(HealthKind.steps)!.label, 'From iPhone + Apple Watch +1');
      expect(labels.of(HealthKind.steps)!.detail, contains('iPhone, Apple Watch and Oura'));
    });

    test('nothing sent: no chip, never a made-up source', () {
      expect(labels.of(HealthKind.hrv), isNull);
      expect(labels.of(HealthKind.spo2), isNull);
      expect(SourceLabels.empty.of(HealthKind.sleep), isNull);
    });

    test('demo mode labels everything as demo, even with a report', () {
      for (final k in HealthKind.values) {
        expect(SourceLabels.demoData.of(k)!.label, 'Demo data');
        expect(SourceLabels.demoData.of(k)!.isDemo, isTrue);
      }
    });
  });

  group('SourceChip', () {
    testWidgets('shows the label and opens sources on tap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SourceChip(SourceLabels.fromReport(report).of(HealthKind.sleep), onTap: () => taps++),
        ),
      ));
      expect(find.text('From Oura'), findsOneWidget);
      await tester.tap(find.text('From Oura'));
      expect(taps, 1);
    });

    testWidgets('no source: renders nothing', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SourceChip(null))));
      expect(find.byType(Text), findsNothing);
    });
  });
}
