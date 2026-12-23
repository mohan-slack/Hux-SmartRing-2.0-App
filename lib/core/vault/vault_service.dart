/// The Health Vault: encrypted records on the phone, medicine reminders,
/// lab trends, consent.
///
/// Storage: every record lives in ONE encrypted blob in the app's
/// settings table (key [blobKey]); page images are separate encrypted
/// files. "Delete my data" wipes the settings table, and [wipe] removes
/// the image files and forgets the key, so nothing readable remains.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../face/face_check.dart';
import '../face/face_ratios.dart';
import '../nudges/notifier.dart';
import '../nudges/nudge_planner.dart';
import '../storage/health_store.dart';
import 'lab_parser.dart';
import 'med_schedule.dart';
import 'medicine_cabinet.dart';
import 'personal_fit.dart';
import 'recovery.dart';
import 'vault_backup.dart';
import 'vault_extras.dart';
import 'vault_crypto.dart';
import 'vault_models.dart';

class VaultConsent {
  final DateTime at;

  /// The user allowed the AI helper (text only, personal details removed).
  final bool aiHelp;

  /// Ask for fingerprint / face / PIN when opening the Vault.
  final bool lock;

  /// The coach may see a short summary (vault_extras.dart).
  final bool coach;

  const VaultConsent({required this.at, this.aiHelp = false, this.lock = true, this.coach = false});

  VaultConsent copyWith({bool? aiHelp, bool? lock, bool? coach}) =>
      VaultConsent(at: at, aiHelp: aiHelp ?? this.aiHelp, lock: lock ?? this.lock, coach: coach ?? this.coach);

  Map<String, Object?> toJson() => {'at': at.toUtc().toIso8601String(), 'ai': aiHelp, 'lock': lock, 'coach': coach};

  static VaultConsent? fromJson(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map<String, Object?>;
      final at = DateTime.tryParse((j['at'] as String?) ?? '');
      if (at == null) return null;
      return VaultConsent(at: at.toLocal(), aiHelp: j['ai'] == true, lock: j['lock'] != false, coach: j['coach'] == true);
    } catch (_) {
      return null;
    }
  }
}

class VaultData {
  final List<VaultDoc> docs;

  /// "yyyy-mm-dd" → medicine key + "#" + slot name, for ticked doses.
  final Map<String, Set<String>> taken;

  /// Body Map pain ratings, oldest first.
  final List<PainEntry> pain;

  /// Mirror personal fit (proportions and hand nudges), if made.
  final PersonalFit? fit;

  /// Weekly recovery check-ins, oldest first.
  final List<RecoveryEntry> recovery;

  /// Family members whose records are kept here (with their permission).
  final List<VaultPerson> people;

  /// Medicine packs at home with expiry dates.
  final List<StockItem> cabinet;

  /// Weekly Face check scans, oldest first (core/face/face_check.dart).
  final List<FaceCheck> faceChecks;

  /// Debug-build accuracy sessions (core/face/face_ratios.dart): numbers
  /// only, participant codes, never names, photos or face shapes.
  final List<AccuracySession> accuracy;

  const VaultData({
    this.docs = const [],
    this.taken = const {},
    this.pain = const [],
    this.fit,
    this.recovery = const [],
    this.people = const [],
    this.cabinet = const [],
    this.faceChecks = const [],
    this.accuracy = const [],
  });

  /// The records of one person: null = the user (with pain, fit and
  /// recovery), else that family member (records and ticks only).
  VaultData of(String? personId) => VaultData(
        docs: [for (final d in docs) if (d.personId == personId) d],
        taken: taken,
        pain: personId == null ? pain : const [],
        fit: personId == null ? fit : null,
        recovery: personId == null ? recovery : const [],
        people: people,
        cabinet: [for (final c in cabinet) if (c.personId == personId) c],
        faceChecks: personId == null ? faceChecks : const [],
        accuracy: personId == null ? accuracy : const [],
      );

  VaultPerson? person(String? id) => id == null ? null : people.where((p) => p.id == id).firstOrNull;

  VaultData copyWith({
    List<VaultDoc>? docs,
    Map<String, Set<String>>? taken,
    List<PainEntry>? pain,
    PersonalFit? fit,
    List<RecoveryEntry>? recovery,
    List<VaultPerson>? people,
    List<StockItem>? cabinet,
    List<FaceCheck>? faceChecks,
    List<AccuracySession>? accuracy,
  }) =>
      VaultData(
        docs: docs ?? this.docs,
        taken: taken ?? this.taken,
        pain: pain ?? this.pain,
        fit: fit ?? this.fit,
        recovery: recovery ?? this.recovery,
        people: people ?? this.people,
        cabinet: cabinet ?? this.cabinet,
        faceChecks: faceChecks ?? this.faceChecks,
        accuracy: accuracy ?? this.accuracy,
      );

  List<RecoverySeries> get recoverySeries => RecoverySeries.group(recovery);

  /// Records about [part] (and [side] when the part is paired), newest first.
  /// A record with no side, or "both", counts for either side.
  List<VaultDoc> recordsFor(BodyPart part, [BodySide? side]) => [
        for (final d in sorted)
          if (d.part == part && (side == null || d.side == null || d.side == side || d.side == BodySide.both)) d,
      ];

  /// Ratings for that place, newest first.
  List<PainEntry> painFor(BodyPart part, [BodySide? side]) =>
      [for (final p in pain.reversed) if (p.isAt(part, side)) p];

  /// Latest rating per place within [days], for shading the map.
  List<PainEntry> recentPain(DateTime now, {int days = 14}) {
    final cutoff = now.subtract(Duration(days: days));
    final latest = <String, PainEntry>{};
    for (final p in pain) {
      if (p.at.isBefore(cutoff)) continue;
      latest['${p.part.name}|${p.side?.name}'] = p;
    }
    return latest.values.toList();
  }

  static const empty = VaultData();

  /// Newest first.
  List<VaultDoc> get sorted => [...docs]..sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.savedAt.compareTo(a.savedAt);
    });

  List<Medicine> get medicines => [for (final d in docs) ...d.medicines];

  List<LabSeries> get labSeries {
    final by = <String, List<({DateTime date, LabValue value, String docId})>>{};
    for (final d in docs) {
      for (final l in d.labs) {
        (by[l.test] ??= []).add((date: d.date, value: l, docId: d.id));
      }
    }
    final out = [
      for (final e in by.entries) LabSeries(e.key, e.value..sort((a, b) => a.date.compareTo(b.date))),
    ];
    // Out-of-range first, then most recent.
    int rank(LabSeries s) => s.latest.value.flag == LabFlag.low || s.latest.value.flag == LabFlag.high ? 0 : 1;
    out.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.latest.date.compareTo(a.latest.date);
    });
    return out;
  }

  bool isTaken(Medicine m, DoseSlot s, DateTime day) => taken[_dayKey(day)]?.contains('${m.key}#${s.name}') ?? false;

  Map<String, Object?> toJson() => {
        'v': 1,
        'docs': [for (final d in docs) d.toJson()],
        'taken': {for (final e in taken.entries) e.key: e.value.toList()},
        if (pain.isNotEmpty) 'pain': [for (final p in pain) p.toJson()],
        if (fit != null) 'fit': fit!.toJson(),
        if (recovery.isNotEmpty) 'recovery': [for (final r in recovery) r.toJson()],
        if (people.isNotEmpty) 'people': [for (final p in people) p.toJson()],
        if (cabinet.isNotEmpty) 'cabinet': [for (final c in cabinet) c.toJson()],
        if (faceChecks.isNotEmpty) 'face': [for (final f in faceChecks) f.toJson()],
        if (accuracy.isNotEmpty) 'acc': [for (final a in accuracy) a.toJson()],
      };

  static VaultData fromJson(Map<String, Object?> j) => VaultData(
        docs: [
          for (final d in (j['docs'] as List?) ?? const [])
            if (d is Map) VaultDoc.fromJson(d.cast<String, Object?>()),
        ],
        taken: {
          for (final e in ((j['taken'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is List) e.key as String: {for (final x in e.value as List) if (x is String) x},
        },
        pain: [
          for (final p in (j['pain'] as List?) ?? const [])
            if (p is Map) ?PainEntry.fromJson(p.cast<String, Object?>()),
        ],
        fit: PersonalFit.fromJson(j['fit']),
        recovery: [
          for (final r in (j['recovery'] as List?) ?? const [])
            if (r is Map) ?RecoveryEntry.fromJson(r.cast<String, Object?>()),
        ],
        people: [
          for (final p in (j['people'] as List?) ?? const [])
            if (p is Map) ?VaultPerson.fromJson(p.cast<String, Object?>()),
        ],
        cabinet: [
          for (final c in (j['cabinet'] as List?) ?? const [])
            if (c is Map) ?StockItem.fromJson(c.cast<String, Object?>()),
        ],
        faceChecks: [
          for (final f in (j['face'] as List?) ?? const [])
            if (f is Map) ?FaceCheck.fromJson(f.cast<String, Object?>()),
        ],
        accuracy: [
          for (final a in (j['acc'] as List?) ?? const [])
            if (a is Map) ?AccuracySession.fromJson(a.cast<String, Object?>()),
        ],
      );
}

String _dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The vault exists but could not be decrypted (key lost or record damaged).
class VaultLockedOut implements Exception {
  const VaultLockedOut();
}

class VaultService {
  static const blobKey = 'vault_v1';
  static const consentKey = 'vault_consent_v1';

  /// Ticks are kept this long.
  static const keepTakenDays = 60;

  final HealthStore _store;
  final VaultCipher _cipher;
  final VaultFiles _files;
  final Notifier? _notifier;
  final DateTime Function() _now;
  final Random _rnd;

  VaultData? _cache;

  VaultService(
    this._store,
    this._cipher,
    this._files, {
    Notifier? notifier,
    DateTime Function()? now,
    Random? random,
  })  : _notifier = notifier,
        _now = now ?? DateTime.now,
        _rnd = random ?? Random.secure();

  // ---- consent -----------------------------------------------------------

  Future<VaultConsent?> consent() async => VaultConsent.fromJson(await _store.readSetting(consentKey));

  Future<void> saveConsent(VaultConsent c) => _store.writeSetting(consentKey, jsonEncode(c.toJson()));

  /// Turning the Vault off deletes everything in it.
  Future<void> withdraw() async {
    await wipe();
    await _store.writeSetting(consentKey, '');
  }

  // ---- data --------------------------------------------------------------

  Future<VaultData> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final raw = await _store.readSetting(blobKey);
    if (raw == null || raw.isEmpty) return _cache = VaultData.empty;
    try {
      final plain = await _cipher.open(base64Decode(raw));
      return _cache = VaultData.fromJson(jsonDecode(utf8.decode(plain)) as Map<String, Object?>);
    } on VaultCryptoException {
      throw const VaultLockedOut();
    } on FormatException {
      throw const VaultLockedOut();
    }
  }

  Future<void> _persist(VaultData data) async {
    final sealed = await _cipher.seal(utf8.encode(jsonEncode(data.toJson())));
    await _store.writeSetting(blobKey, base64Encode(sealed));
    _cache = data;
  }

  String newId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(16, (_) => chars[_rnd.nextInt(chars.length)]).join();
  }

  /// Saves (or replaces, same id) a reviewed record. [pages] are JPEG
  /// bytes of the scanned pages, encrypted before they touch the disk.
  Future<VaultDoc> save(VaultDoc doc, {List<Uint8List> pages = const []}) async {
    final data = await load();
    final ids = [...doc.imageIds];
    for (final p in pages) {
      final id = newId();
      await _files.write(id, await _cipher.seal(p));
      ids.add(id);
    }
    final saved = doc.copyWith(imageIds: ids);
    final docs = [for (final d in data.docs) if (d.id != doc.id) d, saved];
    await _persist(data.copyWith(docs: docs));
    await syncReminders();
    return saved;
  }

  Future<void> delete(String docId) async {
    final data = await load();
    final doc = data.docs.where((d) => d.id == docId).firstOrNull;
    if (doc == null) return;
    for (final id in doc.imageIds) {
      await _files.delete(id);
    }
    await _persist(data.copyWith(docs: [for (final d in data.docs) if (d.id != docId) d]));
    await syncReminders();
  }

  /// Decrypted page image, or null if missing.
  Future<Uint8List?> page(String imageId) async {
    final sealed = await _files.read(imageId);
    return sealed == null ? null : _cipher.open(sealed);
  }

  /// Turns one medicine's reminders on or off.
  Future<void> setRemind(String docId, Medicine med, bool on) async {
    final data = await load();
    final docs = [
      for (final d in data.docs)
        d.id != docId
            ? d
            : d.copyWith(medicines: [for (final m in d.medicines) m.key == med.key ? m.copyWith(remind: on) : m]),
    ];
    await _persist(data.copyWith(docs: docs));
    await syncReminders();
  }

  Future<void> setTaken(Medicine m, DoseSlot slot, DateTime day, bool taken) async {
    final data = await load();
    final cutoff = _dayKey(_now().subtract(const Duration(days: keepTakenDays)));
    final map = <String, Set<String>>{
      for (final e in data.taken.entries)
        if (e.key.compareTo(cutoff) >= 0) e.key: {...e.value},
    };
    final key = _dayKey(day);
    final set = map[key] ??= <String>{};
    final tick = '${m.key}#${slot.name}';
    taken ? set.add(tick) : set.remove(tick);
    if (set.isEmpty) map.remove(key);
    await _persist(data.copyWith(taken: map));
  }

  /// Pain ratings are kept this long.
  static const keepPainDays = 365;

  /// Logs a 0-10 pain rating for a body part (Body Map).
  Future<PainEntry> logPain(BodyPart part, BodySide? side, int level) async {
    final data = await load();
    final now = _now();
    final entry = PainEntry(part: part, side: part.paired ? side : null, level: level < 0 ? 0 : (level > 10 ? 10 : level), at: now);
    final cutoff = now.subtract(const Duration(days: keepPainDays));
    await _persist(data.copyWith(pain: [for (final p in data.pain) if (!p.at.isBefore(cutoff)) p, entry]));
    return entry;
  }

  /// Adds a family member (up to [MedSchedule.maxPeople]).
  Future<VaultPerson> addPerson(String name, {String relation = ''}) async {
    final data = await load();
    if (data.people.length >= MedSchedule.maxPeople) {
      throw StateError('Up to ${MedSchedule.maxPeople} family members');
    }
    final p = VaultPerson(id: newId(), name: name.trim(), relation: relation);
    await _persist(data.copyWith(people: [...data.people, p]));
    return p;
  }

  /// Removes a family member AND all their records, pages and reminders.
  Future<void> removePerson(String personId) async {
    final data = await load();
    for (final d in data.docs) {
      if (d.personId != personId) continue;
      for (final id in d.imageIds) {
        await _files.delete(id);
      }
    }
    await _persist(VaultData(
      docs: [for (final d in data.docs) if (d.personId != personId) d],
      taken: data.taken,
      pain: data.pain,
      fit: data.fit,
      recovery: data.recovery,
      people: [for (final p in data.people) if (p.id != personId) p],
      cabinet: [for (final c in data.cabinet) if (c.personId != personId) c],
    ));
    await syncReminders();
  }

  /// Adds a pack to the medicine cabinet.
  Future<StockItem> addStock(String name, DateTime expiry, {String? personId}) async {
    final data = await load();
    final item = StockItem(id: newId(), name: name.trim(), expiry: expiry, personId: personId, addedAt: _now());
    await _persist(data.copyWith(cabinet: [...data.cabinet, item]));
    await syncReminders();
    return item;
  }

  Future<void> removeStock(String id) async {
    final data = await load();
    await _persist(data.copyWith(cabinet: [for (final c in data.cabinet) if (c.id != id) c]));
    await syncReminders();
  }

  /// Adds weekly recovery check-in results.
  Future<void> addRecovery(List<RecoveryEntry> entries) async {
    final data = await load();
    await _persist(data.copyWith(recovery: [...data.recovery, ...entries]));
  }

  /// Stores a swelling photo (JPEG, EXIF already stripped), encrypted.
  /// Returns its id for [RecoveryEntry.photoId].
  Future<String> savePhoto(Uint8List jpeg) async {
    final id = newId();
    await _files.write(id, await _cipher.seal(jpeg));
    return id;
  }

  /// Removes one check-in result (e.g. a wrong try) and its photo.
  Future<void> deleteRecovery(RecoveryEntry e) async {
    final data = await load();
    for (final r in data.recovery) {
      if (r.kind == e.kind && r.side == e.side && r.at == e.at && r.photoId != null) await _files.delete(r.photoId!);
    }
    await _persist(data.copyWith(recovery: [
      for (final r in data.recovery)
        if (!(r.kind == e.kind && r.side == e.side && r.at == e.at)) r,
    ]));
  }

  /// Saves the Mirror personal fit (replaces the old one).
  Future<void> saveFit(PersonalFit fit) async {
    final data = await load();
    await _persist(data.copyWith(fit: fit));
  }

  // ---- reminders ---------------------------------------------------------

  /// Re-plans medicine reminders. Call on app open and after changes.
  Future<void> syncReminders() async {
    final n = _notifier;
    if (n == null) return;
    for (final id in [...MedReminderPlan.allIds, ...FollowUpReminders.allIds, ...CabinetReminders.allIds]) {
      await n.cancel(id);
    }
    if ((await consent()) == null) return;
    final VaultData data;
    try {
      data = await load();
    } on VaultLockedOut {
      return;
    }
    final now = _now();
    final plans = [
      MedSchedule.plan(data.of(null).medicines, now),
      for (var i = 0; i < data.people.length && i < MedSchedule.maxPeople; i++)
        MedSchedule.plan(data.of(data.people[i].id).medicines, now, person: i + 1, who: data.people[i].name),
    ];
    for (final plan in plans) {
      for (final d in plan.daily) {
        await n.scheduleDaily(d);
      }
      for (final o in plan.once) {
        await n.scheduleOnce(id: o.id, at: o.at, title: o.title, body: o.body);
      }
    }
    for (final o in [
      ...FollowUpReminders.plan(data.docs, now, whoOf: (d) => data.person(d.personId)?.name),
      ...CabinetReminders.plan(data.cabinet, now),
    ]) {
      await n.scheduleOnce(id: o.id, at: o.at, title: o.title, body: o.body);
    }
  }

  /// Lines for the coach, only when the user allowed it; else empty.
  Future<List<String>> coachLines() async {
    final c = await consent();
    if (c == null || !c.coach) return const [];
    try {
      return VaultCoachSummary.lines((await load()).of(null), _now());
    } on VaultLockedOut {
      return const [];
    }
  }

  // ---- face check -----------------------------------------------------------

  /// Saves a Face check scan and sets the weekly reminder for 7 days later,
  /// same time of day. The reminder text never mentions the body.
  Future<void> addFaceCheck(FaceCheck check) async {
    final data = await load();
    await _persist(data.copyWith(faceChecks: [...data.faceChecks, check]..sort((a, b) => a.at.compareTo(b.at))));
    final n = _notifier;
    if (n == null) return;
    try {
      await n.scheduleOnce(
        id: NudgeIds.faceCheck,
        at: check.at.add(const Duration(days: FaceCheckSeries.everyDays)),
        title: 'Weekly check-in',
        body: 'Time for your 3-second scan with HUX.',
      );
    } catch (_) {
      // A reminder that can't be set never blocks saving.
    }
  }

  // ---- accuracy sessions (debug builds) -------------------------------------

  Future<void> addAccuracy(AccuracySession session) async {
    final data = await load();
    await _persist(data.copyWith(accuracy: [...data.accuracy, session]..sort((a, b) => a.at.compareTo(b.at))));
  }

  Future<void> clearAccuracy() async {
    final data = await load();
    await _persist(data.copyWith(accuracy: const []));
  }

  /// Removes one scan (e.g. a bad try).
  Future<void> deleteFaceCheck(DateTime at) async {
    final data = await load();
    await _persist(data.copyWith(faceChecks: [for (final f in data.faceChecks) if (f.at != at) f]));
    if ((await load()).faceChecks.isEmpty) {
      try {
        await _notifier?.cancel(NudgeIds.faceCheck);
      } catch (_) {}
    }
  }

  // ---- backup / restore ----------------------------------------------------

  /// When the user last saved a backup file (local time), or null.
  static const lastBackupKey = 'vault_last_backup_v1';

  /// Same rule as the image folder's file names (vault_crypto.dart).
  static final _safeImageId = RegExp(r'^[a-z0-9_-]{4,64}$');

  Future<DateTime?> lastBackup() async =>
      DateTime.tryParse((await _store.readSetting(lastBackupKey)) ?? '')?.toLocal();

  Set<String> _imageIds(VaultData d) => {
        for (final doc in d.docs) ...doc.imageIds,
        for (final r in d.recovery)
          if (r.photoId != null) r.photoId!,
      };

  /// Every record, family member, check-in and photo, locked with
  /// [password] (vault_backup.dart). The caller saves the bytes as a file.
  Future<Uint8List> makeBackup(String password, {int iterations = VaultBackup.defaultIterations}) async {
    final data = await load();
    final images = <String, Uint8List>{};
    for (final id in _imageIds(data)) {
      final sealed = await _files.read(id);
      if (sealed == null) continue; // already missing on this phone
      images[id] = await _cipher.open(sealed);
    }
    final bytes = await VaultBackup.seal(
      VaultBackupPayload(made: _now(), vault: data.toJson(), images: images),
      password,
      iterations: iterations,
    );
    await _store.writeSetting(lastBackupKey, _now().toUtc().toIso8601String());
    return bytes;
  }

  /// Opens a backup file without changing anything, so the screen can say
  /// what's in it before the user confirms.
  Future<VaultBackupPayload> readBackup(List<int> bytes, String password) => VaultBackup.open(bytes, password);

  /// Replaces the records on this phone with [backup]'s, re-locked with
  /// this phone's key, and re-plans reminders. Returns the record count.
  Future<int> restoreBackup(VaultBackupPayload backup) async {
    final next = VaultData.fromJson(backup.vault);
    VaultData old;
    try {
      old = await load();
    } on VaultLockedOut {
      old = VaultData.empty;
    }
    final keep = _imageIds(next);
    for (final e in backup.images.entries) {
      if (!_safeImageId.hasMatch(e.key) || !keep.contains(e.key)) continue;
      await _files.write(e.key, await _cipher.seal(e.value));
    }
    for (final id in _imageIds(old).difference(keep)) {
      await _files.delete(id);
    }
    await _persist(next);
    await syncReminders();
    return next.docs.length;
  }

  // ---- delete / export ---------------------------------------------------

  /// Removes every record, image and reminder, and forgets the key.
  Future<void> wipe() async {
    final n = _notifier;
    if (n != null) {
      for (final id in [...MedReminderPlan.allIds, ...FollowUpReminders.allIds, ...CabinetReminders.allIds, NudgeIds.faceCheck]) {
        try {
          await n.cancel(id);
        } catch (_) {}
      }
    }
    await _files.deleteAll();
    await _store.writeSetting(blobKey, '');
    _cache = null;
    await _cipher.forget();
  }

  /// Readable copy for "Download my data" (records, not images).
  Future<Map<String, Object?>> export() async {
    try {
      final data = await load();
      return {'records': [for (final d in data.sorted) d.toJson()..remove('images')]};
    } on VaultLockedOut {
      return {'records': 'could not be decrypted on this phone'};
    }
  }
}
