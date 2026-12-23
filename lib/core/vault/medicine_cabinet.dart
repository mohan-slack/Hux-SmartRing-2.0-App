/// Medicine cabinet: strips, bottles and tubes at home with their expiry
/// date, read from a photo of the pack ("EXP 08/2027", "Use before AUG
/// 27", "Exp. 31.08.2027"). Reminders a month before and on the day.
library;

import 'med_schedule.dart';

class StockItem {
  final String id;
  final String name;

  /// Last usable day (a month-only date means the end of that month).
  final DateTime expiry;
  final String? personId;
  final DateTime addedAt;

  const StockItem({required this.id, required this.name, required this.expiry, this.personId, required this.addedAt});

  /// Days until expiry (negative = expired).
  int daysLeft(DateTime now) => DateTime(expiry.year, expiry.month, expiry.day).difference(DateTime(now.year, now.month, now.day)).inDays;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'exp': expiry.toIso8601String().substring(0, 10),
        if (personId != null) 'person': personId,
        'added': addedAt.toUtc().toIso8601String(),
      };

  static StockItem? fromJson(Map<String, Object?> j) {
    final exp = DateTime.tryParse((j['exp'] as String?) ?? '');
    final id = j['id'] as String?;
    if (exp == null || id == null) return null;
    return StockItem(
      id: id,
      name: (j['name'] as String?) ?? 'Medicine',
      expiry: exp,
      personId: j['person'] as String?,
      addedAt: DateTime.tryParse((j['added'] as String?) ?? '')?.toLocal() ?? exp,
    );
  }
}

class ExpiryReader {
  const ExpiryReader._();

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static final _label = RegExp(
    r'\b(exp(?:iry)?\.?\s*(?:date)?|e\.?\s*d\.?|use\s*(?:before|by)|best\s*before|bb|expires?)\b\s*[:\-.]?\s*',
    caseSensitive: false,
  );
  static final _mfg = RegExp(r'\b(mfg|mfd|mft|manufactured|date\s*of\s*mfg|pkd|packed)\b', caseSensitive: false);

  static DateTime _endOfMonth(int y, int m) => DateTime(y, m + 1, 0);

  static int _year(int y) => y < 100 ? 2000 + y : y;

  /// Date at the START of [s], or null.
  static DateTime? _dateAt(String s) {
    final t = s.trim();
    // 31/08/2027, 31.08.27
    var m = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b').firstMatch(t);
    if (m != null) {
      final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), y = _year(int.parse(m.group(3)!));
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
    }
    // 08/2027, 08-27, 8.2027
    m = RegExp(r'^(\d{1,2})\s*[/\-.]\s*(\d{4}|\d{2})\b').firstMatch(t);
    if (m != null) {
      final mo = int.parse(m.group(1)!), y = _year(int.parse(m.group(2)!));
      if (mo >= 1 && mo <= 12) return _endOfMonth(y, mo);
    }
    // AUG 2027, Aug.27, AUG'27, August 2027, 31 AUG 2027
    m = RegExp(r"^(?:(\d{1,2})\s*)?([a-z]{3})[a-z]*[\s\-./']*(\d{4}|\d{2})\b", caseSensitive: false).firstMatch(t);
    if (m != null) {
      final mo = _months[m.group(2)!.toLowerCase()];
      if (mo != null) {
        final y = _year(int.parse(m.group(3)!));
        final d = m.group(1) == null ? null : int.parse(m.group(1)!);
        return d == null ? _endOfMonth(y, mo) : DateTime(y, mo, d);
      }
    }
    return null;
  }

  /// The expiry date printed on a pack, or null. Labelled dates win;
  /// manufacturing dates are never taken.
  static DateTime? find(String text) {
    for (final line in text.split('\n')) {
      for (final m in _label.allMatches(line)) {
        final d = _dateAt(line.substring(m.end));
        if (d != null) return d;
      }
    }
    // Unlabelled: the latest date on the pack that is not on a MFG line.
    DateTime? best;
    for (final line in text.split('\n')) {
      if (_mfg.hasMatch(line)) continue;
      for (var i = 0; i < line.length; i++) {
        if (i > 0 && RegExp(r'[0-9A-Za-z]').hasMatch(line[i - 1])) continue;
        final d = _dateAt(line.substring(i));
        if (d != null && (best == null || d.isAfter(best))) best = d;
      }
    }
    return best;
  }

  /// A likely medicine name: the first line that looks like a brand with
  /// a strength or a dose form, else the first line of letters.
  static String? name(String text) {
    final lines = [for (final l in text.split('\n')) l.trim()];
    for (final l in lines) {
      if (_label.hasMatch(l) || _mfg.hasMatch(l)) continue;
      if (RegExp(r'^[A-Za-z][A-Za-z\- ]{2,24}\s*\d+(\.\d+)?\s*(mg|mcg|g|ml|iu)?\b', caseSensitive: false).hasMatch(l) ||
          RegExp(r'\b(tablets?|capsules?|syrup|suspension|cream|ointment|gel|drops)\b', caseSensitive: false).hasMatch(l)) {
        return l.length > 40 ? l.substring(0, 40) : l;
      }
    }
    for (final l in lines) {
      if (RegExp(r'[A-Za-z]{3,}').hasMatch(l) && !_label.hasMatch(l) && !_mfg.hasMatch(l)) {
        return l.length > 40 ? l.substring(0, 40) : l;
      }
    }
    return null;
  }
}

class CabinetReminders {
  const CabinetReminders._();

  /// Ids 1830-1834 (nudge_planner.dart).
  static const firstId = 1830;
  static const maxReminders = 5;
  static List<int> get allIds => [for (var i = 0; i < maxReminders; i++) firstId + i];

  /// 10:00 thirty days before expiry, and 10:00 on the day — soonest five.
  /// The text names no medicine.
  static List<OnceNudge> plan(List<StockItem> items, DateTime now) {
    final times = <(DateTime, bool)>{};
    for (final it in items) {
      final e = it.expiry;
      final month = DateTime(e.year, e.month, e.day - 30, 10);
      final day = DateTime(e.year, e.month, e.day, 10);
      if (month.isAfter(now)) times.add((month, false));
      if (day.isAfter(now)) times.add((day, true));
    }
    final sorted = times.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    return [
      for (var i = 0; i < sorted.length && i < maxReminders; i++)
        OnceNudge(
          id: firstId + i,
          at: sorted[i].$1,
          title: sorted[i].$2 ? 'A medicine expires today' : 'A medicine expires in a month',
          body: sorted[i].$2
              ? "Open HUX's medicine cabinet to see which one. Don't use expired medicine."
              : "Open HUX's medicine cabinet to see which one, and get a fresh pack if you need it.",
        ),
    ];
  }
}
