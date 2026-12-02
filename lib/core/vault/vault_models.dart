/// HUX Health Vault — the records a user scans: prescriptions, lab
/// reports, X-ray / CT / MRI reports, discharge summaries.
///
/// Rules (see the "HUX Scan & Body Map" plan):
/// - HUX copies what the document says and explains it in plain words.
///   It never diagnoses, never sets or changes a dose, never reads the
///   image itself.
/// - Nothing scanned is used until the user has reviewed it.
/// - Everything is stored encrypted on the phone (vault_service.dart).
library;

enum VaultDocType {
  prescription('Prescription'),
  lab('Lab report'),
  imaging('X-ray or scan report'),
  discharge('Discharge or visit summary'),
  other('Other document');

  final String label;
  const VaultDocType(this.label);

  static VaultDocType parse(String? s) => values.firstWhere((v) => v.name == s, orElse: () => other);
}

/// Where on the body a record belongs (the Body Map in Phase 1b pins
/// records to these). [paired] parts take a [BodySide].
enum BodyPart {
  wholeBody('Whole body'),
  head('Head'),
  face('Face'),
  eyes('Eyes'),
  ears('Ears'),
  nose('Nose and sinuses'),
  mouth('Mouth and teeth'),
  neck('Neck'),
  shoulder('Shoulder', paired: true),
  upperArm('Upper arm', paired: true),
  elbow('Elbow', paired: true),
  forearm('Forearm', paired: true),
  wrist('Wrist', paired: true),
  hand('Hand and fingers', paired: true),
  chest('Chest'),
  heart('Heart'),
  lungs('Lungs'),
  abdomen('Abdomen'),
  upperBack('Upper back'),
  lowerBack('Lower back'),
  spine('Spine'),
  hip('Hip and pelvis', paired: true),
  thigh('Thigh', paired: true),
  knee('Knee', paired: true),
  leg('Lower leg', paired: true),
  ankle('Ankle', paired: true),
  foot('Foot and toes', paired: true),
  skin('Skin');

  final String label;
  final bool paired;
  const BodyPart(this.label, {this.paired = false});

  static BodyPart? parse(String? s) {
    for (final v in values) {
      if (v.name == s) return v;
    }
    return null;
  }
}

enum BodySide {
  left('Left'),
  right('Right'),
  both('Both');

  final String label;
  const BodySide(this.label);

  static BodySide? parse(String? s) {
    for (final v in values) {
      if (v.name == s) return v;
    }
    return null;
  }
}

/// The four daily dose times of an Indian "1-0-1" pattern (a 3-part
/// pattern uses morning, afternoon, night).
enum DoseSlot {
  morning('Morning', 8, 0),
  afternoon('Afternoon', 13, 30),
  evening('Evening', 18, 0),
  night('Night', 21, 30);

  final String label;
  final int hour;
  final int minute;
  const DoseSlot(this.label, this.hour, this.minute);
}

enum FoodTiming {
  before('Before food'),
  after('After food'),
  any('');

  final String label;
  const FoodTiming(this.label);

  static FoodTiming parse(String? s) => values.firstWhere((v) => v.name == s, orElse: () => any);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String _num(double v) {
  if (v == 0.5) return '½';
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toString();
}

class Medicine {
  /// As written on the prescription, e.g. "Pan 40" or "Augmentin 625".
  final String name;

  /// "500 mg", if written separately.
  final String? strength;

  /// tablet, capsule, ml, drop, puff, apply, injection, sachet, spray.
  final String unit;

  /// Amount per dose slot. Empty = no schedule written (or only "as needed").
  final Map<DoseSlot, double> dose;
  final FoodTiming food;

  /// Course length in days; null = ongoing or not written.
  final int? days;

  /// SOS / PRN / "if needed": never reminded.
  final bool asNeeded;

  /// First day of the course (local date).
  final DateTime start;

  /// User's choice: remind me for this one.
  final bool remind;

  /// The line it was read from, shown on the review screen.
  final String? rawLine;

  /// HUX was unsure (no clear schedule, or read by AI): the user must
  /// confirm this one before saving.
  final bool needsCheck;

  /// Filled in by the AI helper rather than HUX's own rules.
  final bool fromAi;

  Medicine({
    required this.name,
    this.strength,
    this.unit = 'tablet',
    this.dose = const {},
    this.food = FoodTiming.any,
    this.days,
    this.asNeeded = false,
    required DateTime start,
    bool? remind,
    this.rawLine,
    this.needsCheck = false,
    this.fromAi = false,
  })  : start = _day(start),
        remind = remind ?? (dose.isNotEmpty && !asNeeded);

  /// Last day the course runs (inclusive), or null if ongoing.
  DateTime? get lastDay => days == null || days! < 1 ? null : start.add(Duration(days: days! - 1));

  bool activeOn(DateTime day) {
    final d = _day(day);
    if (d.isBefore(start)) return false;
    final last = lastDay;
    return last == null || !d.isAfter(last);
  }

  /// Days left including today; null if ongoing; 0 once finished.
  int? daysLeft(DateTime now) {
    final last = lastDay;
    if (last == null) return null;
    final left = last.difference(_day(now)).inDays + 1;
    return left < 0 ? 0 : left;
  }

  bool get ongoing => lastDay == null;

  /// Doses are given at these slots, in day order.
  List<DoseSlot> get slots => [for (final s in DoseSlot.values) if ((dose[s] ?? 0) > 0) s];

  /// "1-0-1", or "1-0-0-1" when an evening dose is used.
  String get pattern {
    if (dose.isEmpty) return '';
    final four = (dose[DoseSlot.evening] ?? 0) > 0;
    final order = four ? DoseSlot.values : const [DoseSlot.morning, DoseSlot.afternoon, DoseSlot.night];
    return order.map((s) => _num(dose[s] ?? 0.0)).join('-');
  }

  /// "1-0-1 · After food · 5 days".
  String get scheduleLabel {
    final parts = <String>[
      if (asNeeded) 'Only if needed' else if (pattern.isNotEmpty) pattern,
      if (food != FoodTiming.any) food.label,
      if (days != null) '$days ${days == 1 ? 'day' : 'days'}' else if (!asNeeded && dose.isNotEmpty) 'Ongoing',
    ];
    return parts.isEmpty ? 'Schedule not written' : parts.join(' · ');
  }

  /// Stable key for "taken" ticks.
  String get key => '${name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}|${start.toIso8601String().substring(0, 10)}';

  Medicine copyWith({
    String? name,
    String? strength,
    String? unit,
    Map<DoseSlot, double>? dose,
    FoodTiming? food,
    int? days,
    bool clearDays = false,
    bool? asNeeded,
    DateTime? start,
    bool? remind,
    bool? needsCheck,
  }) =>
      Medicine(
        name: name ?? this.name,
        strength: strength ?? this.strength,
        unit: unit ?? this.unit,
        dose: dose ?? this.dose,
        food: food ?? this.food,
        days: clearDays ? null : (days ?? this.days),
        asNeeded: asNeeded ?? this.asNeeded,
        start: start ?? this.start,
        remind: remind ?? this.remind,
        rawLine: rawLine,
        needsCheck: needsCheck ?? this.needsCheck,
        fromAi: fromAi,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (strength != null) 'strength': strength,
        'unit': unit,
        'dose': {for (final e in dose.entries) e.key.name: e.value},
        'food': food.name,
        if (days != null) 'days': days,
        'asNeeded': asNeeded,
        'start': start.toIso8601String().substring(0, 10),
        'remind': remind,
        if (rawLine != null) 'raw': rawLine,
        if (needsCheck) 'check': true,
        if (fromAi) 'ai': true,
      };

  static Medicine fromJson(Map<String, Object?> j) {
    final d = <DoseSlot, double>{};
    final raw = j['dose'];
    if (raw is Map) {
      for (final s in DoseSlot.values) {
        final v = raw[s.name];
        if (v is num && v > 0) d[s] = v.toDouble();
      }
    }
    return Medicine(
      name: (j['name'] as String?) ?? '',
      strength: j['strength'] as String?,
      unit: (j['unit'] as String?) ?? 'tablet',
      dose: d,
      food: FoodTiming.parse(j['food'] as String?),
      days: (j['days'] as num?)?.toInt(),
      asNeeded: j['asNeeded'] == true,
      start: DateTime.tryParse((j['start'] as String?) ?? '') ?? DateTime.now(),
      remind: j['remind'] as bool?,
      rawLine: j['raw'] as String?,
      needsCheck: j['check'] == true,
      fromAi: j['ai'] == true,
    );
  }
}

enum LabFlag {
  low('Below range'),
  normal('In range'),
  high('Above range'),
  unknown('No range on report');

  final String label;
  const LabFlag(this.label);
}

class LabValue {
  /// Canonical name when HUX knows the test (so trends line up across
  /// labs), else the name as printed.
  final String test;

  /// As printed on the report.
  final String raw;
  final double value;
  final String unit;

  /// The reference range printed on THIS report. HUX never invents one.
  final double? low;
  final double? high;
  final bool needsCheck;
  final bool fromAi;

  const LabValue({
    required this.test,
    String? raw,
    required this.value,
    this.unit = '',
    this.low,
    this.high,
    this.needsCheck = false,
    this.fromAi = false,
  }) : raw = raw ?? test;

  LabFlag get flag {
    if (low == null && high == null) return LabFlag.unknown;
    if (low != null && value < low!) return LabFlag.low;
    if (high != null && value > high!) return LabFlag.high;
    return LabFlag.normal;
  }

  String get valueLabel => '${_num(value)}${unit.isEmpty ? '' : ' $unit'}';

  String? get rangeLabel {
    if (low != null && high != null) return '${_num(low!)}–${_num(high!)}';
    if (high != null) return 'below ${_num(high!)}';
    if (low != null) return 'above ${_num(low!)}';
    return null;
  }

  LabValue copyWith({String? test, double? value, String? unit, double? low, double? high, bool clearRange = false, bool? needsCheck}) =>
      LabValue(
        test: test ?? this.test,
        raw: raw,
        value: value ?? this.value,
        unit: unit ?? this.unit,
        low: clearRange ? null : (low ?? this.low),
        high: clearRange ? null : (high ?? this.high),
        needsCheck: needsCheck ?? this.needsCheck,
        fromAi: fromAi,
      );

  Map<String, Object?> toJson() => {
        'test': test,
        if (raw != test) 'raw': raw,
        'value': value,
        if (unit.isNotEmpty) 'unit': unit,
        if (low != null) 'low': low,
        if (high != null) 'high': high,
        if (needsCheck) 'check': true,
        if (fromAi) 'ai': true,
      };

  static LabValue fromJson(Map<String, Object?> j) => LabValue(
        test: (j['test'] as String?) ?? '',
        raw: j['raw'] as String?,
        value: ((j['value'] as num?) ?? 0).toDouble(),
        unit: (j['unit'] as String?) ?? '',
        low: (j['low'] as num?)?.toDouble(),
        high: (j['high'] as num?)?.toDouble(),
        needsCheck: j['check'] == true,
        fromAi: j['ai'] == true,
      );
}

class VaultDoc {
  final String id;
  final VaultDocType type;
  final String title;

  /// Date on the document (report / prescription date).
  final DateTime date;
  final BodyPart? part;
  final BodySide? side;

  /// Lab, hospital or clinic name, if the user keeps it.
  final String? source;

  /// The doctor's own words (impression, findings, advice), never ours.
  final String findings;
  final List<Medicine> medicines;
  final List<LabValue> labs;

  /// Encrypted page images (vault_files.dart ids).
  final List<String> imageIds;
  final DateTime? followUp;
  final String? note;

  /// Text read from the pages on the phone (kept so it can be re-read).
  final String? text;
  final DateTime savedAt;

  /// Whose record: null = the user, else a [VaultPerson.id].
  final String? personId;

  const VaultDoc({
    required this.id,
    required this.type,
    required this.title,
    required this.date,
    this.part,
    this.side,
    this.source,
    this.findings = '',
    this.medicines = const [],
    this.labs = const [],
    this.imageIds = const [],
    this.followUp,
    this.note,
    this.text,
    required this.savedAt,
    this.personId,
  });

  String get partLabel {
    final p = part;
    if (p == null) return '';
    final s = side;
    return p.paired && s != null ? '${s.label} ${p.label.toLowerCase()}' : p.label;
  }

  VaultDoc copyWith({List<String>? imageIds, List<Medicine>? medicines}) => VaultDoc(
        id: id,
        type: type,
        title: title,
        date: date,
        part: part,
        side: side,
        source: source,
        findings: findings,
        medicines: medicines ?? this.medicines,
        labs: labs,
        imageIds: imageIds ?? this.imageIds,
        followUp: followUp,
        note: note,
        text: text,
        savedAt: savedAt,
        personId: personId,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'date': date.toIso8601String().substring(0, 10),
        if (part != null) 'part': part!.name,
        if (side != null) 'side': side!.name,
        if (source != null) 'source': source,
        if (findings.isNotEmpty) 'findings': findings,
        if (medicines.isNotEmpty) 'medicines': [for (final m in medicines) m.toJson()],
        if (labs.isNotEmpty) 'labs': [for (final l in labs) l.toJson()],
        if (imageIds.isNotEmpty) 'images': imageIds,
        if (followUp != null) 'followUp': followUp!.toIso8601String().substring(0, 10),
        if (note != null) 'note': note,
        if (text != null) 'text': text,
        'savedAt': savedAt.toUtc().toIso8601String(),
        if (personId != null) 'person': personId,
      };

  static VaultDoc fromJson(Map<String, Object?> j) {
    List<Map<String, Object?>> maps(Object? v) =>
        v is List ? [for (final e in v) if (e is Map) e.cast<String, Object?>()] : const [];
    return VaultDoc(
      id: (j['id'] as String?) ?? '',
      type: VaultDocType.parse(j['type'] as String?),
      title: (j['title'] as String?) ?? '',
      date: DateTime.tryParse((j['date'] as String?) ?? '') ?? DateTime.now(),
      part: BodyPart.parse(j['part'] as String?),
      side: BodySide.parse(j['side'] as String?),
      source: j['source'] as String?,
      findings: (j['findings'] as String?) ?? '',
      medicines: [for (final m in maps(j['medicines'])) Medicine.fromJson(m)],
      labs: [for (final l in maps(j['labs'])) LabValue.fromJson(l)],
      imageIds: [for (final i in (j['images'] as List?) ?? const []) if (i is String) i],
      followUp: DateTime.tryParse((j['followUp'] as String?) ?? ''),
      note: j['note'] as String?,
      text: j['text'] as String?,
      savedAt: DateTime.tryParse((j['savedAt'] as String?) ?? '')?.toLocal() ?? DateTime.now(),
      personId: j['person'] as String?,
    );
  }
}

/// One pain rating for a body part (Body Map). 0 = none, 10 = worst.
class PainEntry {
  final BodyPart part;
  final BodySide? side;
  final int level;
  final DateTime at;

  const PainEntry({required this.part, this.side, required this.level, required this.at});

  /// Same place on the body (an unsided entry matches either side).
  bool isAt(BodyPart p, BodySide? s) => part == p && (side == null || s == null || side == s || side == BodySide.both);

  Map<String, Object?> toJson() => {
        'part': part.name,
        if (side != null) 'side': side!.name,
        'level': level,
        'at': at.toUtc().toIso8601String(),
      };

  static PainEntry? fromJson(Map<String, Object?> j) {
    final part = BodyPart.parse(j['part'] as String?);
    final at = DateTime.tryParse((j['at'] as String?) ?? '');
    final level = (j['level'] as num?)?.toInt();
    if (part == null || at == null || level == null) return null;
    return PainEntry(part: part, side: BodySide.parse(j['side'] as String?), level: level < 0 ? 0 : (level > 10 ? 10 : level), at: at.toLocal());
  }
}

/// A family member whose records the user keeps (e.g. a parent), with
/// their permission. Medicines and results only — the Body Map, Mirror
/// and recovery check-ins are for the user.
class VaultPerson {
  final String id;
  final String name;
  final String relation;

  const VaultPerson({required this.id, required this.name, this.relation = ''});

  static const relations = ['Mother', 'Father', 'Spouse', 'Grandparent', 'Sibling', 'Other'];

  Map<String, Object?> toJson() => {'id': id, 'name': name, if (relation.isNotEmpty) 'relation': relation};

  static VaultPerson? fromJson(Map<String, Object?> j) {
    final id = j['id'] as String?;
    final name = (j['name'] as String?)?.trim();
    if (id == null || name == null || name.isEmpty) return null;
    return VaultPerson(id: id, name: name, relation: (j['relation'] as String?) ?? '');
  }
}
