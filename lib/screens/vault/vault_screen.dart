/// Health Vault: scan prescriptions, lab reports and X-ray / scan
/// reports; medicine reminders; lab trends. Encrypted on the phone.
library;

import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../../core/intel/records_ask.dart';
import '../../core/journeys/journey_service.dart';
import '../../core/storage/health_store.dart';
import '../../core/vault/daily_life.dart';
import '../../core/vault/doc_reader.dart';
import '../../core/vault/doc_scanner.dart';
import '../../core/vault/incoming_files.dart';
import '../../core/nudges/notifier.dart';
import '../../core/vault/lab_parser.dart';
import '../../core/vault/med_schedule.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';
import 'ask_records_screen.dart';
import 'cabinet_screen.dart';
import 'doctor_summary_sheet.dart';
import 'recovery_screen.dart';
import 'vault_backup_screen.dart';
import 'vault_record_screen.dart';
import 'vault_review_screen.dart';
import 'vault_widgets.dart';

class VaultScreen extends StatefulWidget {
  final VaultService vault;

  /// Camera / gallery + on-phone reading; null = scanning unavailable
  /// (widget tests), typing a record in still works.
  final DocScanner? scanner;

  /// The optional AI helper (backend function `doc-read`).
  final DocStructurer? structurer;

  /// For the Body Map's "switch to Low impact" offer.
  final JourneyService? journeys;

  /// Health data for the doctor summary's 4-week sleep, heart and steps.
  final HealthStore? store;

  /// A PDF or photo shared into HUX from another app (incoming_files.dart):
  /// read and opened for review as soon as Health Records is open.
  final String? incomingPath;

  /// Ask for fingerprint / face / PIN (off in widget tests).
  final bool useDeviceLock;
  final DateTime Function()? now;

  const VaultScreen({
    super.key,
    required this.vault,
    this.scanner,
    this.structurer,
    this.journeys,
    this.store,
    this.incomingPath,
    this.useDeviceLock = true,
    this.now,
  });

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  bool _loading = true;
  bool _locked = false;
  bool _lockedOut = false;
  String? _busy;
  VaultConsent? _consent;
  VaultData _all = VaultData.empty;
  VaultData _data = VaultData.empty;

  /// Whose records are shown: null = the user, else a family member id.
  String? _person;

  // Intro choices.
  bool _aiHelp = false;
  bool _lock = true;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    VaultSecure.screenshots.addListener(_onScreenshot);
    _open();
  }

  @override
  void dispose() {
    // A shared file never opened (Health Records left off): don't keep it.
    final left = _incoming;
    if (left != null) IncomingFiles.discard(left);
    VaultSecure.screenshots.removeListener(_onScreenshot);
    VaultSecure.set(false);
    super.dispose();
  }

  void _onScreenshot() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Screenshot saved to Photos — it shows health information. Delete it there if you don\'t need it.'),
    ));
  }

  Future<void> _open() async {
    final consent = await widget.vault.consent();
    if (consent != null && consent.lock && widget.useDeviceLock && await VaultLock.available()) {
      final ok = await VaultLock.unlock();
      if (!ok) {
        if (mounted) {
          setState(() {
            _loading = false;
            _locked = true;
            _consent = consent;
          });
        }
        return;
      }
    }
    await _reload(consent: consent);
  }

  Future<void> _reload({VaultConsent? consent}) async {
    final c = consent ?? await widget.vault.consent();
    var data = VaultData.empty;
    var lockedOut = false;
    if (c != null) {
      try {
        data = await widget.vault.load();
      } on VaultLockedOut {
        lockedOut = true;
      }
    }
    if (!mounted) return;
    setState(() {
      _consent = c;
      _all = data;
      if (_person != null && data.person(_person) == null) _person = null;
      _data = data.of(_person);
      _lockedOut = lockedOut;
      _locked = false;
      _loading = false;
    });
    if (_incoming != null) WidgetsBinding.instance.addPostFrameCallback((_) => _takeIncoming());
    _checkOnTime(data);
  }

  Future<void> _turnOn() async {
    await widget.vault.saveConsent(VaultConsent(at: _now(), aiHelp: _aiHelp, lock: _lock));
    await _reload();
  }

  Future<VaultDocType?> _pickType() => showModalBottomSheet<VaultDocType?>(
        context: context,
        showDragHandle: true,
        backgroundColor: HuxColors.bg,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('What are you scanning?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: const Text('Let HUX decide'),
                onTap: () => Navigator.pop(c, VaultDocType.other),
              ),
              for (final t in VaultDocType.values.where((t) => t != VaultDocType.other))
                ListTile(
                  leading: Icon(vaultIcon(t), color: vaultTypeColor(t)),
                  title: Text(t.label),
                  onTap: () => Navigator.pop(c, t),
                ),
            ],
          ),
        ),
      );

  /// Android: medicines have reminders on but "Alarms & reminders" is off,
  /// so they may arrive late. Shown as a banner over Today's medicines.
  bool _remindersLate = false;

  Future<void> _checkOnTime(VaultData data) async {
    if (!Platform.isAndroid || !data.medicines.any((m) => m.remind)) return;
    final ok = await LocalNotifier().canDeliverOnTime();
    if (mounted && _remindersLate == ok) setState(() => _remindersLate = !ok);
  }

  Future<void> _allowOnTime() async {
    final ok = await LocalNotifier().requestOnTime();
    if (ok) await widget.vault.syncReminders(); // re-set them as exact
    if (mounted) setState(() => _remindersLate = !ok);
  }

  /// The shared file, once; cleared when it has been handled.
  late String? _incoming = widget.incomingPath;

  Future<void> _scan(ScanSource source) async {
    final scanner = widget.scanner;
    if (scanner == null) return;
    await _read(() => scanner.scan(source));
  }

  /// Opens the shared file once Health Records is on and unlocked.
  Future<void> _takeIncoming() async {
    final path = _incoming;
    final scanner = widget.scanner;
    if (path == null || scanner == null || _consent == null || _locked || _lockedOut) return;
    _incoming = null;
    try {
      await _read(() => scanner.fromFile(path));
    } finally {
      await IncomingFiles.discard(path);
    }
  }

  Future<void> _read(Future<ScannedPages?> Function() get) async {
    final picked = await _pickType();
    if (picked == null || !mounted) return;
    // "Let HUX decide" comes back as `other` and means: guess.
    final hint = picked == VaultDocType.other ? null : picked;
    setState(() => _busy = 'Reading on your phone…');
    try {
      final scanned = await get();
      if (scanned == null) {
        if (mounted) setState(() => _busy = null);
        return;
      }
      final ai = _consent?.aiHelp == true ? widget.structurer : null;
      if (ai != null && mounted) setState(() => _busy = 'Checking the text…');
      final draft = await DocReader(ai: ai).read(scanned.text, hint: hint, allowAi: ai != null, now: _now());
      if (!mounted) return;
      setState(() => _busy = null);
      final saved = await Navigator.of(context).push<VaultDoc>(MaterialPageRoute(
        builder: (_) =>
            VaultReviewScreen(draft: draft, pages: scanned.pages, vault: widget.vault, now: widget.now, personId: _person),
      ));
      if (saved != null) await _reload();
    } on DocScanException catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't read that page. Try again.")));
    }
  }

  Future<void> _typeIn() async {
    final picked = await _pickType();
    if (picked == null || !mounted) return;
    final today = _now();
    final draft = VaultDraft(
      type: picked,
      title: DocReader.titleFor(picked),
      date: DateTime(today.year, today.month, today.day),
      text: '',
    );
    final saved = await Navigator.of(context).push<VaultDoc>(MaterialPageRoute(
      builder: (_) => VaultReviewScreen(draft: draft, pages: const [], vault: widget.vault, now: widget.now, personId: _person),
    ));
    if (saved != null) await _reload();
  }

  Future<void> _openRecord(VaultDoc d) async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => VaultRecordScreen(doc: d, vault: widget.vault)));
    await _reload();
  }


  Future<void> _settings() async {
    final c = _consent;
    if (c == null) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (s) => _VaultSettingsSheet(consent: c),
    );
    if (action == null) return;
    if (action == 'off') {
      if (!mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Turn off Health Records?'),
          content: const Text('Every record, page image and medicine reminder in Health Records is deleted from this phone. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete all')),
          ],
        ),
      );
      if (sure != true) return;
      await widget.vault.withdraw();
    } else if (action == 'ai') {
      await widget.vault.saveConsent(c.copyWith(aiHelp: !c.aiHelp));
    } else if (action == 'lock') {
      await widget.vault.saveConsent(c.copyWith(lock: !c.lock));
    } else if (action == 'coach') {
      await widget.vault.saveConsent(c.copyWith(coach: !c.coach));
    }
    await _reload();
  }

  Future<void> _toggleTaken(Medicine m, DoseSlot s) async {
    final now = _now();
    await widget.vault.setTaken(m, s, now, !_data.isTaken(m, s, now));
    await _reload(consent: _consent);
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _locked
            ? _LockedView(onUnlock: () {
                setState(() => _loading = true);
                _open();
              })
            : _consent == null
                ? _intro()
                : _lockedOut
                    ? _lockedOutView()
                    : _home();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health Records'),
        actions: [
          if (askRecordsEnabled && _consent != null && !_locked)
            IconButton(tooltip: 'Ask your records', onPressed: _ask, icon: const Icon(Icons.manage_search_rounded)),
          if (_consent != null && !_locked)
            IconButton(tooltip: 'Settings', onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(child: body),
          if (_busy != null) HuxBusyOverlay(message: _busy!),
        ],
      ),
    );
  }

  // ---- states ------------------------------------------------------------

  Widget _intro() {
    final text = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: vaultColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(body, style: text.bodyMedium?.copyWith(color: HuxColors.mutedText, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
      children: [
        const HuxHeroCard(
          icon: Icons.lock_rounded,
          color: vaultColor,
          eyebrow: 'New',
          title: 'Your health records, in one safe place',
          subtitle: 'Scan prescriptions, lab reports and X-ray or scan reports like you log a meal.',
        ),
        const SizedBox(height: HuxSpacing.md),
        HuxCard(
          child: Column(
            children: [
              point(Icons.medication_rounded, 'Medicine reminders', 'From your prescription, after you check every line.'),
              point(Icons.show_chart_rounded, 'Lab trends', 'Each test over time, with the range from your own report.'),
              point(Icons.accessibility_new_rounded, 'Records by body part', 'X-ray and scan reports kept with the part they are about.'),
              point(Icons.question_answer_rounded, 'Plain words', "What a test measures and what to ask your doctor. HUX never diagnoses."),
            ],
          ),
        ),
        const VaultSectionTitle('Your privacy'),
        HuxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Records and page images are encrypted and stay on this phone. They are not backed up, '
                'and HUX\'s servers never receive them. Turning Health Records off deletes everything in it.',
                style: text.bodyMedium?.copyWith(height: 1.4),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lock with fingerprint, face or PIN'),
                value: _lock,
                onChanged: (v) => setState(() => _lock = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('AI help for hard-to-read text'),
                subtitle: const Text(
                    'Optional. Only the text, with names, phone numbers and IDs removed, goes to HUX\'s AI service '
                    '(Groq, USA, not kept). Never the images.'),
                value: _aiHelp,
                onChanged: (v) => setState(() => _aiHelp = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: HuxSpacing.lg),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _turnOn,
            icon: const Icon(Icons.lock_rounded),
            label: const Text('Turn on Health Records'),
          ),
        ),
      ],
    );
  }

  Widget _lockedOutView() => const Padding(
        padding: EdgeInsets.all(HuxSpacing.lg),
        child: HuxEmptyState(
          icon: Icons.lock_outline_rounded,
          color: vaultColor,
          title: "Health Records can't be opened on this phone",
          body: 'Its key is missing (for example after restoring the phone). If you saved a backup, turn Health Records off in Settings, turn it on again and restore the backup.',
        ),
      );

  void _choose(String? personId) => setState(() {
        _person = personId;
        _data = _all.of(personId);
      });

  Future<void> _addPerson() async {
    final added = await showModalBottomSheet<VaultPerson>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _AddPersonSheet(vault: widget.vault),
    );
    if (added == null) return;
    await _reload();
    _choose(added.id);
  }

  Future<void> _removePerson(VaultPerson p) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remove ${p.name}?'),
        content: Text("All of ${p.name}'s records, pages and medicine reminders are deleted from this phone. This cannot be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (sure != true) return;
    await widget.vault.removePerson(p.id);
    _person = null;
    await _reload();
  }

  Widget _people() {
    final people = _all.people;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: const Text('Me'), selected: _person == null, onSelected: (_) => _choose(null)),
          ),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onLongPress: () => _removePerson(p),
                child: ChoiceChip(label: Text(p.name), selected: _person == p.id, onSelected: (_) => _choose(p.id)),
              ),
            ),
          if (people.length < MedSchedule.maxPeople)
            ActionChip(
              avatar: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(people.isEmpty ? 'Add a parent or family member' : 'Add'),
              onPressed: _addPerson,
            ),
        ],
      ),
    );
  }

  /// "Ask your records" (developer switch HUX_ASK_RECORDS for now).
  Future<void> _ask() async {
    final store = _person == null ? widget.store : null;
    final who = _all.person(_person);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AskRecordsScreen(
        whose: who == null ? 'Your records' : "${who.name}'s records",
        ask: RecordsAsk(
          tools: RecordsTools(_data),
          now: _now,
          daysBefore: store == null
              ? null
              : (date) async => (await DailyLife.beforeTests(store, [date])).firstOrNull,
        ),
      ),
    ));
  }

  Widget _home() {
    final text = Theme.of(context).textTheme;
    final now = _now();
    final docs = _data.sorted;
    final who = _all.person(_person);
    final today = MedSchedule.today(_data.medicines, now);
    final labs = _data.labSeries;
    final canScan = widget.scanner != null;
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          _people(),
          const SizedBox(height: HuxSpacing.sm),
          HuxHeroCard(
            icon: Icons.lock_rounded,
            color: vaultColor,
            eyebrow: who == null ? 'Encrypted on this phone' : "${who.name}'s records${who.relation.isEmpty ? '' : ' · ${who.relation}'}",
            title: docs.isEmpty ? 'Add the first record' : '${docs.length} ${docs.length == 1 ? 'record' : 'records'}',
            subtitle: who == null
                ? 'Scan a prescription, lab report or X-ray / scan report.'
                : "Scan ${who.name}'s prescriptions and reports. Reminders say their name. Long-press the name to remove.",
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: canScan ? () => _scan(ScanSource.camera) : null,
                    icon: const Icon(Icons.document_scanner_rounded),
                    label: const Text('Scan'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: canScan ? () => _scan(ScanSource.gallery) : null,
                    icon: const Icon(Icons.photo_library_rounded),
                    label: const Text('Photos'),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  tooltip: 'Open a PDF report',
                  onPressed: canScan ? () => _scan(ScanSource.pdf) : null,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  tooltip: 'Type it in',
                  onPressed: _typeIn,
                  icon: const Icon(Icons.edit_note_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
            child: Column(
              children: [
                if (who == null) ...[
                HuxListRow(
                  icon: Icons.trending_up_rounded,
                  color: vaultColor,
                  title: 'Recovery check-ins',
                  subtitle: 'Measured check-ins, body map and pain — week by week',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => RecoveryScreen(vault: widget.vault, journeys: widget.journeys, now: widget.now),
                  )),
                ),
                ],
                HuxListRow(
                  icon: Icons.medication_liquid_rounded,
                  color: vaultColor,
                  title: 'Medicine cabinet',
                  subtitle: 'Packs at home and when they expire',
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CabinetScreen(
                        vault: widget.vault,
                        scanner: widget.scanner,
                        personId: _person,
                        personName: who?.name,
                        now: widget.now,
                      ),
                    ));
                    await _reload();
                  },
                ),
                HuxListRow(
                  icon: Icons.picture_as_pdf_rounded,
                  color: vaultColor,
                  title: 'Doctor summary',
                  subtitle: 'Medicines, results and reports as a PDF',
                  onTap: () => showDoctorSummarySheet(context, widget.vault,
                      now: widget.now, personId: _person, name: who?.name, store: widget.store),
                ),
                HuxListRow(
                  icon: Icons.cloud_upload_rounded,
                  color: vaultColor,
                  title: 'Backup',
                  subtitle: 'Keep a locked copy in case this phone is lost',
                  onTap: () async {
                    final restored = await Navigator.of(context).push<bool>(MaterialPageRoute(
                      builder: (_) => VaultBackupScreen(vault: widget.vault, now: widget.now),
                    ));
                    if (restored == true) await _reload();
                  },
                ),
              ],
            ),
          ),
          if (_remindersLate)
            Padding(
              padding: const EdgeInsets.only(top: HuxSpacing.md),
              child: HuxCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Medicine reminders may arrive late', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      'Switch on "Alarms & reminders" for HUX so doses are reminded on the minute.',
                      style: TextStyle(color: HuxColors.mutedText),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(onPressed: _allowOnTime, child: const Text('Allow on-time reminders')),
                  ],
                ),
              ),
            ),
          if (today.isNotEmpty) ...[
            const VaultSectionTitle("Today's medicines"),
            HuxCard(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 8, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final slot in DoseSlot.values)
                    if (today[slot] != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${slot.label} · ${MedSchedule.timeFor(slot).label}',
                          style: text.labelLarge?.copyWith(color: HuxColors.mutedText, fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final m in today[slot]!)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _data.isTaken(m, slot, now),
                          onChanged: (_) => _toggleTaken(m, slot),
                          title: Text([m.name, if (m.strength != null) m.strength].join(' '),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([
                            '${vaultNum(m.dose[slot] ?? 1.0)} ${m.unit}',
                            if (m.food != FoodTiming.any) m.food.label.toLowerCase(),
                            if (m.daysLeft(now) != null) '${m.daysLeft(now)} ${m.daysLeft(now) == 1 ? 'day' : 'days'} left',
                          ].join(' · ')),
                        ),
                    ],
                ],
              ),
            ),
          ],
          if (labs.isNotEmpty) ...[
            const VaultSectionTitle('Lab results'),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
              child: Column(
                children: [for (final s in labs.take(8)) _LabRow(
                      series: s,
                      // Watch data is the user's own, never a family member's.
                      onTap: () => showLabTrend(context, s, store: _person == null ? widget.store : null),
                    )],
              ),
            ),
          ],
          if (docs.isNotEmpty) ...[
            const VaultSectionTitle('Records'),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
              child: Column(
                children: [
                  for (final d in docs)
                    HuxListRow(
                      icon: vaultIcon(d.type),
                      color: vaultTypeColor(d.type),
                      title: d.title,
                      subtitle: [vaultDate(d.date), if (d.partLabel.isNotEmpty) d.partLabel].join(' · '),
                      onTap: () => _openRecord(d),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: HuxSpacing.lg),
          Text(
            'HUX keeps and explains your records. It does not diagnose or change doses — always follow your doctor.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class _LabRow extends StatelessWidget {
  final LabSeries series;
  final VoidCallback onTap;
  const _LabRow({required this.series, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final latest = series.latest;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(series.test, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${latest.value.valueLabel} · ${vaultDate(latest.date)}',
                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                ],
              ),
            ),
            if (series.points.length >= 2)
              SizedBox(
                width: 64,
                child: HuxSparkline(values: [for (final p in series.points) p.value.value], color: vaultColor, height: 24),
              ),
            const SizedBox(width: 10),
            LabFlagPill(latest.value.flag),
          ],
        ),
      ),
    );
  }
}

class _LockedView extends StatelessWidget {
  final VoidCallback onUnlock;
  const _LockedView({required this.onUnlock});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(HuxSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_rounded, size: 48, color: vaultColor),
              const SizedBox(height: 12),
              const Text('Health Records is locked', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              FilledButton(onPressed: onUnlock, child: const Text('Unlock')),
            ],
          ),
        ),
      );
}

class _VaultSettingsSheet extends StatelessWidget {
  final VaultConsent consent;
  const _VaultSettingsSheet({required this.consent});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Lock with fingerprint, face or PIN'),
              value: consent.lock,
              onChanged: (_) => Navigator.pop(context, 'lock'),
            ),
            SwitchListTile(
              title: const Text('AI help for hard-to-read text'),
              subtitle: const Text('Text only, names and IDs removed first. Never images.'),
              value: consent.aiHelp,
              onChanged: (_) => Navigator.pop(context, 'ai'),
            ),
            SwitchListTile(
              title: const Text('Let the coach know'),
              subtitle: const Text(
                  'A few short lines: medicines you take, results outside range, injured parts, recent pain. '
                  'Never reports or images. The coach never comments on doses.'),
              value: consent.coach,
              onChanged: (_) => Navigator.pop(context, 'coach'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: HuxColors.rundown),
              title: const Text('Turn off and delete Health Records', style: TextStyle(color: HuxColors.rundown)),
              onTap: () => Navigator.pop(context, 'off'),
            ),
          ],
        ),
      );
}

class _AddPersonSheet extends StatefulWidget {
  final VaultService vault;
  const _AddPersonSheet({required this.vault});

  @override
  State<_AddPersonSheet> createState() => _AddPersonSheetState();
}

class _AddPersonSheetState extends State<_AddPersonSheet> {
  final _name = TextEditingController();
  String _relation = 'Mother';
  bool _agreed = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_name.text.trim().isEmpty || !_agreed) return;
    setState(() => _saving = true);
    try {
      final p = await widget.vault.addPerson(_name.text, relation: _relation);
      if (mounted) Navigator.of(context).pop(p);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add a family member', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                "Keep a parent's prescriptions and reports here and get their medicine reminders. "
                'Their records stay encrypted on this phone.',
                style: text.bodyMedium?.copyWith(color: HuxColors.mutedText),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'What you call them (e.g. Amma)'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in VaultPerson.relations)
                    ChoiceChip(label: Text(r), selected: _relation == r, onSelected: (_) => setState(() => _relation = r)),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _agreed,
                onChanged: (v) => setState(() => _agreed = v ?? false),
                title: const Text('They are an adult and have agreed that I keep their health records here.'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving || !_agreed || _name.text.trim().isEmpty ? null : _add,
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
