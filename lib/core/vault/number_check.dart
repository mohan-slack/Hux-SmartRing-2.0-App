/// The number check from the safety layer: every number HUX shows from a
/// report (a value, a range end) must appear on the report itself. A
/// number that doesn't is never shown as fact — the line is flagged for
/// the user to check.
///
/// Used for AI-read lines (MedGemma) and by the lab test bench
/// (tool/lab_bench.dart). Pure Dart.
library;

import 'vault_models.dart';

class NumberCheck {
  const NumberCheck._();

  static final _number = RegExp(r'\d{1,3}(?:,\d{2,3})+(?:\.\d+)?|\d+(?:\.\d+)?');

  /// Every number printed in [text] ("1,50,000" → 150000, "13.50" → 13.5).
  static Set<double> numbersIn(String text) => {
        for (final m in _number.allMatches(text))
          if (double.tryParse(m.group(0)!.replaceAll(',', '')) case final v?) v,
      };

  /// True when [v]'s value and range ends all appear in [source].
  static bool traceable(LabValue v, String source) => traceableIn(v, numbersIn(source));

  /// Same, against numbers already pulled from the report.
  static bool traceableIn(LabValue v, Set<double> printed) {
    bool on(double? n) => n == null || printed.any((p) => (p - n).abs() < 1e-9);
    return on(v.value) && on(v.low) && on(v.high);
  }

  /// [lines] with any untraceable line marked needsCheck.
  static List<LabValue> flagUntraceable(List<LabValue> lines, String source) {
    final printed = numbersIn(source);
    return [
      for (final v in lines)
        traceableIn(v, printed) || v.needsCheck
            ? v
            : LabValue(
                test: v.test,
                raw: v.raw,
                value: v.value,
                unit: v.unit,
                low: v.low,
                high: v.high,
                needsCheck: true,
                fromAi: v.fromAi,
              ),
    ];
  }
}
