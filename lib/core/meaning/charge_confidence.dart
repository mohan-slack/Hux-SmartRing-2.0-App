/// How sure HUX is about today's Charge, and why.
///
/// A number from a night with only sleep, or from a source that rarely
/// sends heart data, should not look as solid as one built on sleep, HRV
/// and resting heart rate over two weeks of steady data. Pure Dart.
library;

import '../ring/ring_models.dart';
import 'baseline.dart';

enum ConfidenceLevel { high, medium, low }

class ChargeConfidence {
  final ConfidenceLevel level;

  /// Plain reasons, most important first (empty when high).
  final List<String> reasons;

  const ChargeConfidence(this.level, [this.reasons = const []]);

  String get label => switch (level) {
        ConfidenceLevel.high => 'High confidence',
        ConfidenceLevel.medium => 'Medium confidence',
        ConfidenceLevel.low => 'Low confidence',
      };

  /// Nights the baseline should hold before we trust it fully.
  static const solidBaselineNights = 10;

  /// Below this share of recent nights, an input is "patchy".
  static const minCoverage = 0.7;

  /// [recentNights]: the main sleep of up to the last 14 nights (before
  /// last night), used to see how often each input actually arrives.
  static ChargeConfidence of({
    required SleepSession? lastNight,
    required PersonalBaseline baseline,
    List<SleepSession> recentNights = const [],
  }) {
    final reasons = <String>[];
    final hasSleep = lastNight != null && lastNight.segments.isNotEmpty;
    final hasHrv = lastNight?.avgHrvMs != null && baseline.medianHrvMs != null;
    final hasHr = lastNight?.avgHeartRateBpm != null && baseline.medianRestingHeartRateBpm != null;
    final inputs = [hasSleep, hasHrv, hasHr].where((x) => x).length;

    var level = switch (inputs) {
      3 => ConfidenceLevel.high,
      2 => ConfidenceLevel.medium,
      _ => ConfidenceLevel.low,
    };

    final nights = PersonalBaseline.mainSleepPerDay(recentNights);
    final everHrv = nights.any((n) => n.avgHrvMs != null) || lastNight?.avgHrvMs != null;
    final everHr = nights.any((n) => n.avgHeartRateBpm != null) || lastNight?.avgHeartRateBpm != null;

    if (!hasHrv) reasons.add(everHrv ? 'No HRV from last night.' : "Your health source doesn't send HRV.");
    if (!hasHr) reasons.add(everHr ? 'No heart rate from last night.' : "Your health source doesn't send heart rate.");
    if (!hasSleep) reasons.add('No sleep recorded last night.');

    if (baseline.daysOfData < solidBaselineNights) {
      reasons.add('Still learning your usual (${baseline.daysOfData} of $solidBaselineNights nights).');
      if (level == ConfidenceLevel.high) level = ConfidenceLevel.medium;
    }

    // Patchy inputs: present tonight, but rarely before.
    if (nights.length >= 5) {
      String? patchy;
      int share(bool Function(SleepSession) has) => nights.where(has).length;
      final hrvN = share((n) => n.avgHrvMs != null), hrN = share((n) => n.avgHeartRateBpm != null);
      if (hasHrv && hrvN / nights.length < minCoverage) {
        patchy = 'HRV arrived on only $hrvN of the last ${nights.length} nights.';
      } else if (hasHr && hrN / nights.length < minCoverage) {
        patchy = 'Heart rate arrived on only $hrN of the last ${nights.length} nights.';
      }
      if (patchy != null) {
        reasons.add(patchy);
        level = level == ConfidenceLevel.high ? ConfidenceLevel.medium : ConfidenceLevel.low;
      }
    }
    return ChargeConfidence(level, reasons);
  }
}
