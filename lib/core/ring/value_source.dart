/// Source chips: every health number on screen says where it came from
/// ("From Oura", "From Apple Watch + iPhone", "Demo data"), so a user
/// never has to guess whether HUX measured, borrowed or simulated it.
///
/// Built from [HealthSourceReport] (which app wrote each kind of data).
/// Pure Dart; the chip widget is lib/widgets/source_chip.dart.
library;

import 'health_sources.dart';

enum SourceKind {
  /// Sent by an app or device through Apple Health / Health Connect.
  device,

  /// Simulated (demo mode).
  demo,
}

class ValueSource {
  final SourceKind kind;

  /// Short chip text, e.g. "From Oura".
  final String label;

  /// Longer text for screen readers and the tap sheet.
  final String detail;

  const ValueSource(this.kind, this.label, this.detail);

  bool get isDemo => kind == SourceKind.demo;
}

class SourceLabels {
  final Map<HealthKind, ValueSource> _byKind;
  final bool demo;

  const SourceLabels._(this._byKind, {this.demo = false});

  /// Nothing known yet: no chips.
  static const empty = SourceLabels._({});

  /// Demo mode: every value is simulated, and says so.
  static const demoData = SourceLabels._({}, demo: true);

  static const _demo = ValueSource(SourceKind.demo, 'Demo data', 'Simulated demo data, not from any device');

  /// At most two names on a chip; the rest become "+N".
  static const maxNames = 2;

  factory SourceLabels.fromReport(HealthSourceReport report) => SourceLabels._({
        for (final k in HealthKind.values)
          if (report.of(k).received) k: _device(k, report.of(k).sources),
      });

  static ValueSource _device(HealthKind kind, List<String> names) {
    final shown = names.take(maxNames).join(' + ');
    final more = names.length - maxNames;
    final label = 'From $shown${more > 0 ? ' +$more' : ''}';
    final all = names.length == 1
        ? names.single
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    return ValueSource(SourceKind.device, label, '${kind.label} from $all, through your phone\'s health app');
  }

  /// The chip for [kind], or null when no source is known (no chip shown).
  ValueSource? of(HealthKind kind) => demo ? _demo : _byKind[kind];
}
