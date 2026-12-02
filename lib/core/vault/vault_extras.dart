/// Small Vault helpers: follow-up visit reminders and the short summary
/// the coach may see (only if the user allows it). Pure Dart.
library;

import 'med_schedule.dart';
import 'recovery.dart';
import 'vault_models.dart';
import 'vault_service.dart';

class FollowUpReminders {
  const FollowUpReminders._();

  /// Ids 1821..1825 (nudge_planner.dart reserves 1820-1829).
  static const firstId = 1821;
  static const maxReminders = 5;
  static List<int> get allIds => [for (var i = 0; i < maxReminders; i++) firstId + i];

  /// A reminder at 6 PM the evening before each upcoming follow-up (the
  /// soonest five). The text names no condition or doctor.
  /// [whoOf] names the family member a record belongs to (null = the user).
  static List<OnceNudge> plan(List<VaultDoc> docs, DateTime now, {String? Function(VaultDoc)? whoOf}) {
    final ahead = <String, (DateTime, String?)>{};
    for (final d in docs) {
      final f = d.followUp;
      if (f == null) continue;
      final at = DateTime(f.year, f.month, f.day - 1, 18);
      if (!at.isAfter(now)) continue;
      final who = whoOf?.call(d);
      ahead['${at.toIso8601String()}|$who'] = (at, who);
    }
    final sorted = ahead.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    return [
      for (var i = 0; i < sorted.length && i < maxReminders; i++)
        OnceNudge(
          id: firstId + i,
          at: sorted[i].$1,
          title: sorted[i].$2 == null ? 'Follow-up visit tomorrow' : 'Follow-up visit for ${sorted[i].$2} tomorrow',
          body: 'Open HUX for the details and the doctor summary.',
        ),
    ];
  }
}

/// Short lines for the coach, from what the user confirmed in the Vault.
/// Names medicines and body parts, never images, report text or doctors.
class VaultCoachSummary {
  const VaultCoachSummary._();

  static const maxLines = 6;
  static const maxChars = 90;

  static String _month(DateTime d) =>
      '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.year}';

  static String _fit(String s) => s.length <= maxChars ? s : '${s.substring(0, maxChars - 1).trimRight()}…';

  static String _place(BodyPart p, BodySide? s) => p.paired && s != null ? '${s.label.toLowerCase()} ${p.label.toLowerCase()}' : p.label.toLowerCase();

  static List<String> lines(VaultData data, DateTime now) {
    final out = <String>[];

    final meds = [for (final m in data.medicines) if (m.activeOn(now)) m];
    if (meds.isNotEmpty) {
      out.add(_fit('Takes: ${meds.map((m) => m.asNeeded ? '${m.name} (if needed)' : m.name).join(', ')}'));
    }

    final flagged = [
      for (final s in data.labSeries)
        if (s.latest.value.flag == LabFlag.low || s.latest.value.flag == LabFlag.high)
          '${s.test} ${s.latest.value.flag == LabFlag.high ? 'above' : 'below'} range (${_month(s.latest.date)})',
    ];
    if (flagged.isNotEmpty) out.add(_fit('Lab results outside the report range: ${flagged.join('; ')}'));

    final parts = <String>[];
    for (final d in data.sorted) {
      final p = d.part;
      if (p == null || (d.type != VaultDocType.imaging && d.type != VaultDocType.discharge)) continue;
      final name = _place(p, d.side);
      if (parts.any((x) => x.startsWith(name))) continue;
      parts.add('$name (${_month(d.date)})');
    }
    if (parts.isNotEmpty) out.add(_fit('Scan or hospital records about: ${parts.join(', ')}'));

    final pain = [
      for (final p in data.recentPain(now, days: 14))
        if (p.level >= 3) '${_place(p.part, p.side)} ${p.level}/10',
    ];
    if (pain.isNotEmpty) out.add(_fit('Recent pain: ${pain.join(', ')}'));

    final rec = [
      for (final s in data.recoverySeries)
        if (s.trend == RecoveryTrend.better || s.trend == RecoveryTrend.worse)
          '${s.label.toLowerCase()} ${s.kind.formatChange(s.change)} since week 1',
    ];
    if (rec.isNotEmpty) out.add(_fit('Recovery: ${rec.join(', ')}'));

    final next = [
      for (final d in data.docs)
        if (d.followUp != null && !d.followUp!.isBefore(DateTime(now.year, now.month, now.day))) d.followUp!,
    ]..sort();
    if (next.isNotEmpty) out.add('Next follow-up visit: ${next.first.day} ${_month(next.first)}');

    return out.take(maxLines).toList();
  }
}
