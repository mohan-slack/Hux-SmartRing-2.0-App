/// Danger values: lab results so far out of range that HUX shows a fixed
/// "contact a doctor today" card instead of any AI explanation.
///
/// The table MUST be written and signed off by a doctor (see
/// docs/intel/danger_values_review.md). Until [DangerTable.current] has a
/// reviewer, [reviewed] is false and AI explanations stay switched off —
/// HUX never ships its own guess at a clinical threshold.
library;

import '../vault/lab_bench.dart' show LabBench;
import '../vault/vault_models.dart';

class DangerRule {
  /// Canonical test name (as in LabCatalog).
  final String test;

  /// Unit the thresholds are written in (compared case- and µ/u-insensitively).
  final String unit;

  /// At or below this: danger. Null = no low threshold.
  final double? atOrBelow;

  /// At or above this: danger. Null = no high threshold.
  final double? atOrAbove;

  const DangerRule({required this.test, required this.unit, this.atOrBelow, this.atOrAbove});
}

enum DangerLevel {
  /// Past a doctor-set threshold.
  danger,

  /// A rule exists for this test but the report uses another unit, so HUX
  /// can't check it — no AI explanation for this line.
  cannotCheck,
}

class DangerHit {
  final LabValue line;
  final DangerRule rule;
  final DangerLevel level;

  const DangerHit(this.line, this.rule, this.level);
}

class DangerTable {
  final List<DangerRule> rules;

  /// Doctor who reviewed the table, and when. Both required.
  final String? reviewedBy;
  final DateTime? reviewedOn;

  const DangerTable({required this.rules, this.reviewedBy, this.reviewedOn});

  /// The table the app uses. EMPTY until a doctor fills and signs it.
  static const current = DangerTable(rules: []);

  bool get reviewed => reviewedBy != null && reviewedBy!.trim().isNotEmpty && reviewedOn != null && rules.isNotEmpty;

  static String _unit(String u) =>
      u.toLowerCase().replaceAll('µ', 'u').replaceAll('μ', 'u').replaceAll(RegExp(r'\s+'), '');

  /// Every line in [lines] that is past a threshold or can't be checked.
  List<DangerHit> check(Iterable<LabValue> lines) {
    final hits = <DangerHit>[];
    for (final line in lines) {
      for (final rule in rules) {
        if (LabBench.key(rule.test) != LabBench.key(line.test)) continue;
        if (_unit(rule.unit) != _unit(line.unit)) {
          hits.add(DangerHit(line, rule, DangerLevel.cannotCheck));
          continue;
        }
        final low = rule.atOrBelow, high = rule.atOrAbove;
        if ((low != null && line.value <= low) || (high != null && line.value >= high)) {
          hits.add(DangerHit(line, rule, DangerLevel.danger));
        }
      }
    }
    return hits;
  }
}
