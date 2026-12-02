/// Scanned text → a draft record for the user to review.
///
/// Order of trust:
/// 1. HUX's own rules on the phone (rx_parser, lab_parser, classifier).
/// 2. Optional AI helper, only with the user's consent, only on text
///    with personal details removed (pii_scrub.dart), and only to fill
///    gaps. Everything it adds is marked "check this".
/// 3. The user confirms every line on the review screen.
library;

import 'doc_classifier.dart';
import 'hindi_text.dart';
import 'lab_parser.dart';
import 'pii_scrub.dart';
import 'rx_parser.dart';
import 'vault_models.dart';

class VaultDraft {
  final VaultDocType type;
  final String title;
  final DateTime date;
  final BodyPart? part;
  final BodySide? side;
  final String findings;
  final List<Medicine> medicines;
  final List<LabValue> labs;
  final DateTime? followUp;
  final String text;

  /// The AI helper added something.
  final bool aiUsed;

  /// The AI helper was wanted but failed (offline, limit) — say so.
  final bool aiFailed;

  const VaultDraft({
    required this.type,
    required this.title,
    required this.date,
    this.part,
    this.side,
    this.findings = '',
    this.medicines = const [],
    this.labs = const [],
    this.followUp,
    required this.text,
    this.aiUsed = false,
    this.aiFailed = false,
  });

  bool get isEmpty => medicines.isEmpty && labs.isEmpty && findings.isEmpty;
}

/// What the AI helper sends back (already range-checked by the server).
class AiDocResult {
  final List<Map<String, Object?>> medicines;
  final List<Map<String, Object?>> labs;
  final String findings;
  final String? date;
  final String? bodyPart;
  final String? side;

  const AiDocResult({
    this.medicines = const [],
    this.labs = const [],
    this.findings = '',
    this.date,
    this.bodyPart,
    this.side,
  });

  static AiDocResult fromJson(Object? raw) {
    if (raw is! Map) return const AiDocResult();
    List<Map<String, Object?>> maps(Object? v) =>
        v is List ? [for (final e in v) if (e is Map) e.cast<String, Object?>()] : const [];
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return AiDocResult(
      medicines: maps(raw['medicines']),
      labs: maps(raw['labs']),
      findings: s(raw['findings']) ?? '',
      date: s(raw['date']),
      bodyPart: s(raw['bodyPart']),
      side: s(raw['side']),
    );
  }
}

abstract class DocStructurer {
  /// [scrubbedText] has personal details removed already.
  Future<AiDocResult> structure(String scrubbedText, VaultDocType type);
}

/// Calls the HUX backend function `doc-read` (AI key lives there).
class RemoteDocStructurer implements DocStructurer {
  static const functionName = 'doc-read';
  static const maxChars = 12000;

  final Future<Object?> Function(String functionName, Map<String, Object?> body) invoke;
  const RemoteDocStructurer(this.invoke);

  @override
  Future<AiDocResult> structure(String scrubbedText, VaultDocType type) async {
    final text = scrubbedText.length > maxChars ? scrubbedText.substring(0, maxChars) : scrubbedText;
    final raw = await invoke(functionName, {'text': text, 'type': type.name});
    if (raw is Map && raw['error'] != null) throw StateError('doc-read: ${raw['error']}');
    return AiDocResult.fromJson(raw);
  }
}

class DocReader {
  final DocStructurer? ai;
  const DocReader({this.ai});

  static String _key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Builds the draft. [hint] = the type the user picked (null = guess).
  Future<VaultDraft> read(String text, {VaultDocType? hint, bool allowAi = false, DateTime? now}) async {
    final today = now ?? DateTime.now();
    // Hindi words → the English the rules read (original text is kept).
    final rules = HindiText.normalize(text);
    final type = hint ?? DocClassifier.guess(rules);
    final date = DocClassifier.date(rules, now: today) ?? DateTime(today.year, today.month, today.day);
    var (part, side) = DocClassifier.bodyPart(rules);

    var meds = type == VaultDocType.prescription || type == VaultDocType.discharge
        ? RxParser.parse(rules, start: date)
        : <Medicine>[];
    var labs = type == VaultDocType.lab || type == VaultDocType.discharge ? LabParser.parse(rules) : <LabValue>[];
    var findings =
        type == VaultDocType.imaging || type == VaultDocType.discharge || type == VaultDocType.other
            ? DocClassifier.findings(text)
            : '';
    final followUp = DocClassifier.followUp(rules, from: date);

    // Ask the helper only when the rules came up short.
    final short = switch (type) {
      VaultDocType.prescription => meds.isEmpty || meds.any((m) => m.needsCheck),
      VaultDocType.lab => labs.length < 3 || labs.any((l) => l.needsCheck),
      VaultDocType.imaging => findings.isEmpty || part == null,
      VaultDocType.discharge => findings.isEmpty || meds.isEmpty,
      VaultDocType.other => findings.isEmpty,
    };
    var aiUsed = false;
    var aiFailed = false;
    final helper = ai;
    if (allowAi && helper != null && short && text.trim().length >= 20) {
      try {
        final res = await helper.structure(PiiScrubber.scrub(text), type);
        final haveMeds = {for (final m in meds) _key(m.name)};
        for (final j in res.medicines) {
          final m = _medFromAi(j, date);
          if (m == null || haveMeds.contains(_key(m.name))) continue;
          meds = [...meds, m];
          aiUsed = true;
        }
        final haveLabs = {for (final l in labs) _key(l.test)};
        for (final j in res.labs) {
          final l = _labFromAi(j);
          if (l == null || haveLabs.contains(_key(l.test))) continue;
          labs = [...labs, l];
          aiUsed = true;
        }
        if (findings.isEmpty && res.findings.isNotEmpty) {
          findings = res.findings;
          aiUsed = true;
        }
        if (part == null) {
          final p = BodyPart.parse(res.bodyPart);
          if (p != null) {
            part = p;
            side = p.paired ? BodySide.parse(res.side) : null;
            aiUsed = true;
          }
        }
      } catch (_) {
        aiFailed = true;
      }
    }

    return VaultDraft(
      type: type,
      title: titleFor(type, text: rules, part: part, labs: labs),
      date: date,
      part: part,
      side: side,
      findings: findings,
      medicines: meds,
      labs: labs,
      followUp: followUp,
      text: text,
      aiUsed: aiUsed,
      aiFailed: aiFailed,
    );
  }

  static String titleFor(VaultDocType type, {String text = '', BodyPart? part, List<LabValue> labs = const []}) {
    switch (type) {
      case VaultDocType.imaging:
        final m = DocClassifier.modality(text) ?? 'Scan';
        return part == null ? '$m report' : '${part.label} $m';
      case VaultDocType.lab:
        if (labs.isEmpty) return 'Lab report';
        final names = labs.map((l) => l.test).toSet().take(2).join(', ');
        return 'Lab report · $names${labs.map((l) => l.test).toSet().length > 2 ? '…' : ''}';
      case VaultDocType.prescription:
      case VaultDocType.discharge:
      case VaultDocType.other:
        return type.label;
    }
  }

  static Medicine? _medFromAi(Map<String, Object?> j, DateTime start) {
    final name = (j['name'] as String?)?.trim() ?? '';
    if (RegExp(r'[A-Za-z]').allMatches(name).length < 2) return null;
    // Re-use HUX's own reading of the pattern so AI text never sets a
    // dose HUX's rules would not.
    final line = [
      j['form'] ?? 'Tab',
      name,
      j['strength'] ?? '',
      j['pattern'] ?? '',
      if (j['asNeeded'] == true) 'SOS',
      if (j['food'] == 'before') 'before food',
      if (j['food'] == 'after') 'after food',
      if (j['days'] is num) 'x ${(j['days'] as num).toInt()} days',
    ].where((e) => '$e'.trim().isNotEmpty).join(' ');
    final m = RxParser.parseLine(line, start: start);
    if (m == null) return null;
    return Medicine(
      name: name[0].toUpperCase() + name.substring(1),
      strength: (j['strength'] as String?)?.trim().isEmpty ?? true ? null : (j['strength'] as String).trim(),
      unit: m.unit,
      dose: m.dose,
      food: m.food,
      days: m.days,
      asNeeded: m.asNeeded,
      start: start,
      rawLine: null,
      needsCheck: true,
      fromAi: true,
    );
  }

  static LabValue? _labFromAi(Map<String, Object?> j) {
    final raw = (j['test'] as String?)?.trim() ?? '';
    final value = j['value'];
    if (raw.length < 2 || value is! num) return null;
    final known = LabCatalog.match(raw);
    final unit = (j['unit'] as String?)?.trim() ?? '';
    final low = j['low'];
    final high = j['high'];
    return LabValue(
      test: known?.$1.name ?? raw,
      raw: raw,
      value: value.toDouble(),
      unit: unit,
      low: low is num ? low.toDouble() : null,
      high: high is num ? high.toDouble() : null,
      needsCheck: true,
      fromAi: true,
    );
  }
}
