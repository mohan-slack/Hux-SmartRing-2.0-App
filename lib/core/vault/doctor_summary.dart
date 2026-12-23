/// One-page-ish summary to show a doctor: current medicines, latest lab
/// results with the previous value, scan reports in the doctor's own
/// words, recent pain, recovery check-ins and follow-ups.
///
/// Built from what the user confirmed in the Vault, nothing added or
/// interpreted. Pure Dart; doctor_summary_pdf.dart draws it.
library;

import 'daily_life.dart';
import 'recovery.dart';
import 'vault_models.dart';
import 'vault_service.dart';

enum SummarySection {
  medicines('Medicines'),
  labs('Lab results'),
  dailyLife('Sleep, heart and steps'),
  reports('Scan and visit reports'),
  pain('Pain'),
  recovery('Recovery check-ins'),
  followUps('Follow-ups');

  final String label;
  const SummarySection(this.label);
}

class SummaryTable {
  final String title;
  final String? note;
  final List<String> headers;
  final List<List<String>> rows;

  /// Rows to highlight (out-of-range labs).
  final Set<int> flagged;

  const SummaryTable({required this.title, this.note, required this.headers, required this.rows, this.flagged = const {}});
}

class DoctorSummary {
  final String? name;
  final DateTime made;
  final List<SummaryTable> tables;

  const DoctorSummary({this.name, required this.made, required this.tables});

  bool get isEmpty => tables.every((t) => t.rows.isEmpty);

  static const disclaimer =
      'Prepared by the patient with the HUX app, copied from their own documents and confirmed by them. '
      'Please check against the original reports. Not a medical record and not a diagnosis.';

  static String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  static String _n(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  static String _dose(Medicine m) {
    if (m.asNeeded) return 'Only if needed';
    if (m.dose.isEmpty) return 'Not written';
    final per = m.dose.values.toSet();
    final amount = per.length == 1 && per.first != 1 ? ' (${_n(per.first)} ${m.unit} each)' : '';
    return '${m.pattern}$amount';
  }

  /// [months] limits labs, reports and pain to that period (null = all).
  static DoctorSummary build(
    VaultData data, {
    required DateTime now,
    String? name,
    Set<SummarySection> sections = const {...SummarySection.values},
    int? months = 12,
    List<DailyLifeWeek> dailyLife = const [],
  }) {
    final since = months == null ? null : DateTime(now.year, now.month - months, now.day);
    bool inRange(DateTime d) => since == null || !d.isBefore(since);
    final tables = <SummaryTable>[];

    if (sections.contains(SummarySection.medicines)) {
      final meds = data.medicines;
      final current = [for (final m in meds) if (m.activeOn(now)) m];
      final recent = [
        for (final m in meds)
          if (!m.activeOn(now) && m.lastDay != null && now.difference(m.lastDay!).inDays <= 30 && !m.start.isAfter(now)) m,
      ];
      List<String> row(Medicine m) => [
            [m.name, if (m.strength != null) m.strength!].join(' '),
            _dose(m),
            m.food == FoodTiming.any ? '' : m.food.label,
            _date(m.start),
            m.lastDay == null ? 'Ongoing' : _date(m.lastDay!),
          ];
      tables.add(SummaryTable(
        title: 'Current medicines',
        note: 'Doses as written by the doctor: morning-afternoon-night.',
        headers: const ['Medicine', 'Dose', 'Food', 'From', 'Until'],
        rows: [for (final m in current) row(m)],
      ));
      if (recent.isNotEmpty) {
        tables.add(SummaryTable(
          title: 'Finished in the last 30 days',
          headers: const ['Medicine', 'Dose', 'Food', 'From', 'Until'],
          rows: [for (final m in recent) row(m)],
        ));
      }
    }

    if (sections.contains(SummarySection.labs)) {
      final rows = <List<String>>[];
      final flagged = <int>{};
      for (final s in data.labSeries) {
        final pts = [for (final p in s.points) if (inRange(p.date)) p];
        if (pts.isEmpty) continue;
        final last = pts.last;
        final prev = pts.length >= 2 ? pts[pts.length - 2] : null;
        final v = last.value;
        if (v.flag == LabFlag.low || v.flag == LabFlag.high) flagged.add(rows.length);
        rows.add([
          s.test,
          v.valueLabel,
          v.rangeLabel ?? '',
          switch (v.flag) { LabFlag.low => 'Below', LabFlag.high => 'Above', LabFlag.normal => 'In range', LabFlag.unknown => '' },
          _date(last.date),
          prev == null ? '' : '${prev.value.valueLabel} (${_date(prev.date)})',
        ]);
      }
      tables.add(SummaryTable(
        title: 'Latest lab results',
        note: 'Ranges are the ones printed on each report.',
        headers: const ['Test', 'Result', 'Range', 'vs range', 'Date', 'Previous'],
        rows: rows,
        flagged: flagged,
      ));
    }

    if (sections.contains(SummarySection.dailyLife)) {
      String week(DailyLifeWeek w) {
        final end = w.start.add(const Duration(days: 6));
        const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        return w.start.month == end.month
            ? '${w.start.day}-${end.day} ${m[end.month - 1]}'
            : '${w.start.day} ${m[w.start.month - 1]} - ${end.day} ${m[end.month - 1]}';
      }

      String sleep(Duration? d) => d == null ? '' : '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')} m';
      String steps(int? v) => v == null ? '' : v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (x) => '${x[1]},');
      tables.add(SummaryTable(
        title: 'Sleep, heart and steps, last 4 weeks',
        note: "Weekly averages from the patient's own watch or ring (via Apple Health or Health Connect). "
            'Consumer devices: for context, not for diagnosis.',
        headers: const ['Week', 'Sleep a night', 'Heart rate asleep', 'Steps a day', 'Nights measured'],
        rows: [
          for (final w in dailyLife)
            [week(w), sleep(w.avgSleep), w.heartAsleep == null ? '' : '${w.heartAsleep} bpm', steps(w.steps), '${w.nights}'],
        ],
      ));
    }

    if (sections.contains(SummarySection.reports)) {
      final docs = [
        for (final d in data.sorted)
          if ((d.type == VaultDocType.imaging || d.type == VaultDocType.discharge || d.findings.isNotEmpty) && inRange(d.date)) d,
      ];
      tables.add(SummaryTable(
        title: 'Scan and visit reports',
        note: "Findings in the doctor's own words.",
        headers: const ['Date', 'Report', 'Body part', 'Findings'],
        rows: [for (final d in docs) [_date(d.date), d.title, d.partLabel, d.findings]],
      ));
    }

    if (sections.contains(SummarySection.pain)) {
      final pain = data.recentPain(now, days: 30)..sort((a, b) => b.level.compareTo(a.level));
      tables.add(SummaryTable(
        title: 'Pain in the last 30 days',
        note: 'Self-rated, 0 = none, 10 = worst. Latest rating per place.',
        headers: const ['Where', 'Rating', 'Date'],
        rows: [
          for (final p in pain)
            if (p.level > 0)
              [p.part.paired && p.side != null ? '${p.side!.label} ${p.part.label.toLowerCase()}' : p.part.label, '${p.level}/10', _date(p.at)],
        ],
      ));
    }

    if (sections.contains(SummarySection.recovery)) {
      tables.add(SummaryTable(
        title: 'Recovery check-ins',
        note: 'Phone-camera estimates by the patient, same method each week.',
        headers: const ['Measure', 'Week 1', 'Latest', 'Change'],
        rows: [
          for (final s in data.recoverySeries)
            [
              s.label,
              '${s.baseline.valueLabel} (${_date(s.baseline.at)})',
              '${s.latest.valueLabel} (${_date(s.latest.at)})',
              switch (s.trend) {
                RecoveryTrend.first => '',
                RecoveryTrend.same => 'Within measuring noise',
                _ => s.kind.formatChange(s.change),
              },
            ],
        ],
      ));
    }

    if (sections.contains(SummarySection.followUps)) {
      final today = DateTime(now.year, now.month, now.day);
      final ups = [
        for (final d in data.sorted)
          if (d.followUp != null && !d.followUp!.isBefore(today)) d,
      ]..sort((a, b) => a.followUp!.compareTo(b.followUp!));
      tables.add(SummaryTable(
        title: 'Upcoming follow-ups',
        headers: const ['Date', 'From'],
        rows: [for (final d in ups) [_date(d.followUp!), d.title]],
      ));
    }

    return DoctorSummary(
      name: name == null || name.trim().isEmpty ? null : name.trim(),
      made: now,
      tables: [for (final t in tables) if (t.rows.isNotEmpty) t],
    );
  }
}
