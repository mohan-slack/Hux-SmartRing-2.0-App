/// Check and save a scanned document. Nothing is saved or acted on until
/// the user has looked at every line HUX was unsure about.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/vault/doc_reader.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import 'vault_widgets.dart';

class VaultReviewScreen extends StatefulWidget {
  final VaultDraft draft;
  final List<Uint8List> pages;
  final VaultService vault;
  final DateTime Function()? now;

  /// Whose record this is: null = the user, else a family member id.
  final String? personId;

  const VaultReviewScreen({super.key, required this.draft, required this.pages, required this.vault, this.now, this.personId});

  @override
  State<VaultReviewScreen> createState() => _VaultReviewScreenState();
}

class _VaultReviewScreenState extends State<VaultReviewScreen> {
  late VaultDocType _type = widget.draft.type;
  late final _title = TextEditingController(text: widget.draft.title);
  late DateTime _date = widget.draft.date;
  late BodyPart? _part = widget.draft.part;
  late BodySide? _side = widget.draft.side;
  late final _findings = TextEditingController(text: widget.draft.findings);
  late DateTime? _followUp = widget.draft.followUp;
  late List<Medicine> _meds = [...widget.draft.medicines];
  late List<LabValue> _labs = [...widget.draft.labs];
  final _confirmed = <Object>{};
  bool _saving = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void dispose() {
    _title.dispose();
    _findings.dispose();
    super.dispose();
  }

  int get _unchecked =>
      _meds.where((m) => m.needsCheck && !_confirmed.contains(m)).length +
      _labs.where((l) => l.needsCheck && !_confirmed.contains(l)).length;

  bool get _showMeds =>
      _meds.isNotEmpty || _type == VaultDocType.prescription || _type == VaultDocType.discharge;
  bool get _showLabs => _labs.isNotEmpty || _type == VaultDocType.lab;

  Future<void> _save() async {
    if (_unchecked > 0 || _title.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final doc = VaultDoc(
        id: widget.vault.newId(),
        type: _type,
        title: _title.text.trim(),
        date: _date,
        part: _part,
        side: _part?.paired == true ? _side : null,
        findings: _findings.text.trim(),
        // Saved = confirmed by the user.
        medicines: [for (final m in _meds) m.copyWith(start: _date, needsCheck: false)],
        labs: [for (final l in _labs) l.copyWith(needsCheck: false)],
        followUp: _followUp,
        text: widget.draft.text.isEmpty ? null : widget.draft.text,
        savedAt: _now(),
        personId: widget.personId,
      );
      final saved = await widget.vault.save(doc, pages: widget.pages);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
    }
  }

  Future<void> _pickDate({required bool followUp}) async {
    final initial = followUp ? (_followUp ?? _now().add(const Duration(days: 7))) : _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1990),
      lastDate: followUp ? DateTime(_now().year + 3) : _now(),
    );
    if (picked == null) return;
    setState(() {
      if (followUp) {
        _followUp = picked;
      } else {
        _date = picked;
      }
    });
  }

  Future<void> _editMed([int? index]) async {
    final m = await showMedicineEditor(context, index == null ? null : _meds[index], start: _date);
    if (m == null) return;
    setState(() {
      if (index == null) {
        _meds = [..._meds, m];
      } else {
        _meds = [..._meds]..[index] = m;
      }
      _confirmed.add(m);
    });
  }

  Future<void> _editLab([int? index]) async {
    final l = await showLabEditor(context, index == null ? null : _labs[index]);
    if (l == null) return;
    setState(() {
      if (index == null) {
        _labs = [..._labs, l];
      } else {
        _labs = [..._labs]..[index] = l;
      }
      _confirmed.add(l);
    });
  }

  void _openPage(int i) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text('Page ${i + 1}')),
          body: InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(widget.pages[i]))),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final unchecked = _unchecked;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Check and save')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 120),
          children: [
            HuxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Check every line against the paper',
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                    widget.draft.text.trim().isEmpty
                        ? "HUX couldn't read text on this page. You can type the details in, or save it as an image."
                        : 'HUX read this on your phone. Fix anything that is wrong — HUX copies what the doctor wrote and never changes a dose.',
                    style: text.bodyMedium?.copyWith(color: HuxColors.mutedText, height: 1.4),
                  ),
                  if (widget.draft.aiUsed) ...[
                    const SizedBox(height: 6),
                    Text('Some lines were filled in with AI help, using the text only with names and IDs removed.',
                        style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                  ],
                  if (widget.draft.aiFailed) ...[
                    const SizedBox(height: 6),
                    Text("AI help wasn't available just now, so some lines may be missing.",
                        style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                  ],
                ],
              ),
            ),
            if (widget.pages.isNotEmpty) ...[
              const SizedBox(height: HuxSpacing.md),
              SizedBox(
                height: 120,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.pages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Semantics(
                    button: true,
                    label: 'Open page ${i + 1}',
                    child: GestureDetector(
                      onTap: () => _openPage(i),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(widget.pages[i], height: 120, width: 90, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const VaultSectionTitle('Details'),
            HuxCard(
              child: Column(
                children: [
                  DropdownButtonFormField<VaultDocType>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [for (final t in VaultDocType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                    onChanged: (t) => setState(() => _type = t ?? _type),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Name for this record'),
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date on the document'),
                    subtitle: Text(vaultDate(_date)),
                    trailing: const Icon(Icons.edit_calendar_rounded),
                    onTap: () => _pickDate(followUp: false),
                  ),
                  DropdownButtonFormField<BodyPart?>(
                    initialValue: _part,
                    decoration: const InputDecoration(labelText: 'Body part'),
                    items: [
                      const DropdownMenuItem<BodyPart?>(value: null, child: Text('Not about one part')),
                      for (final p in BodyPart.values) DropdownMenuItem<BodyPart?>(value: p, child: Text(p.label)),
                    ],
                    onChanged: (p) => setState(() => _part = p),
                  ),
                  if (_part?.paired == true) ...[
                    const SizedBox(height: 12),
                    SegmentedButton<BodySide>(
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      segments: [for (final s in BodySide.values) ButtonSegment(value: s, label: Text(s.label))],
                      selected: {if (_side != null) _side!},
                      onSelectionChanged: (s) => setState(() => _side = s.isEmpty ? null : s.first),
                    ),
                  ],
                ],
              ),
            ),
            if (_showMeds) ...[
              VaultSectionTitle('Medicines',
                  trailing: TextButton.icon(
                      onPressed: () => _editMed(), icon: const Icon(Icons.add_rounded), label: const Text('Add'))),
              if (_meds.isEmpty)
                HuxCard(
                  child: Text('No medicines found. Tap Add to type one in.',
                      style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
                ),
              for (var i = 0; i < _meds.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _MedCard(
                    med: _meds[i],
                    confirmed: _confirmed.contains(_meds[i]),
                    onConfirm: () => setState(() => _confirmed.add(_meds[i])),
                    onEdit: () => _editMed(i),
                    onDelete: () => setState(() => _meds = [..._meds]..removeAt(i)),
                  ),
                ),
            ],
            if (_showLabs) ...[
              VaultSectionTitle('Test results',
                  trailing: TextButton.icon(
                      onPressed: () => _editLab(), icon: const Icon(Icons.add_rounded), label: const Text('Add'))),
              if (_labs.isEmpty)
                HuxCard(
                  child: Text('No results found. Tap Add to type one in.',
                      style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
                ),
              for (var i = 0; i < _labs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _LabCard(
                    lab: _labs[i],
                    confirmed: _confirmed.contains(_labs[i]),
                    onConfirm: () => setState(() => _confirmed.add(_labs[i])),
                    onEdit: () => _editLab(i),
                    onDelete: () => setState(() => _labs = [..._labs]..removeAt(i)),
                  ),
                ),
            ],
            const VaultSectionTitle("Doctor's words"),
            HuxCard(
              child: TextField(
                controller: _findings,
                minLines: 2,
                maxLines: 8,
                decoration: const InputDecoration(
                  hintText: 'Impression, findings or advice, as written',
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Follow-up date'),
                subtitle: Text(_followUp == null ? 'None' : vaultDate(_followUp!)),
                trailing: _followUp == null
                    ? const Icon(Icons.add_rounded)
                    : IconButton(
                        tooltip: 'Remove follow-up',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _followUp = null),
                      ),
                onTap: () => _pickDate(followUp: true),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 8, HuxSpacing.lg, HuxSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (unchecked > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Check the $unchecked ${unchecked == 1 ? 'line' : 'lines'} marked in amber to save.',
                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _saving || unchecked > 0 || _title.text.trim().isEmpty ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.lock_rounded),
                    label: const Text('Save to records'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MedCard extends StatelessWidget {
  final Medicine med;
  final bool confirmed;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MedCard({required this.med, required this.confirmed, required this.onConfirm, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return HuxCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text([med.name, if (med.strength != null) med.strength].join(' '),
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(med.scheduleLabel, style: text.bodyMedium?.copyWith(color: HuxColors.ink)),
                    if (med.rawLine != null)
                      Text('Read as: ${med.rawLine}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                  ],
                ),
              ),
              IconButton(tooltip: 'Edit', onPressed: onEdit, icon: const Icon(Icons.edit_rounded)),
              IconButton(tooltip: 'Remove', onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded)),
            ],
          ),
          if (med.needsCheck)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: VaultCheckStrip(confirmed: confirmed, fromAi: med.fromAi, onConfirm: onConfirm),
            ),
        ],
      ),
    );
  }
}

class _LabCard extends StatelessWidget {
  final LabValue lab;
  final bool confirmed;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _LabCard({required this.lab, required this.confirmed, required this.onConfirm, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final range = lab.rangeLabel;
    return HuxCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lab.test, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      [lab.valueLabel, if (range != null) 'range $range'].join(' · '),
                      style: text.bodyMedium?.copyWith(color: HuxColors.ink),
                    ),
                    const SizedBox(height: 4),
                    LabFlagPill(lab.flag),
                  ],
                ),
              ),
              IconButton(tooltip: 'Edit', onPressed: onEdit, icon: const Icon(Icons.edit_rounded)),
              IconButton(tooltip: 'Remove', onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded)),
            ],
          ),
          if (lab.needsCheck)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: VaultCheckStrip(confirmed: confirmed, fromAi: lab.fromAi, onConfirm: onConfirm),
            ),
        ],
      ),
    );
  }
}

// ---- editors -----------------------------------------------------------

const _units = ['tablet', 'capsule', 'ml', 'drop', 'puff', 'apply', 'injection', 'sachet', 'spray'];

/// Add or edit one medicine. Returns null when cancelled.
Future<Medicine?> showMedicineEditor(BuildContext context, Medicine? med, {required DateTime start}) =>
    showModalBottomSheet<Medicine>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _MedicineEditor(med: med, start: start),
    );

class _MedicineEditor extends StatefulWidget {
  final Medicine? med;
  final DateTime start;
  const _MedicineEditor({required this.med, required this.start});

  @override
  State<_MedicineEditor> createState() => _MedicineEditorState();
}

class _MedicineEditorState extends State<_MedicineEditor> {
  late final _name = TextEditingController(text: widget.med?.name ?? '');
  late final _strength = TextEditingController(text: widget.med?.strength ?? '');
  late final _days = TextEditingController(text: widget.med?.days?.toString() ?? '');
  late String _unit = _units.contains(widget.med?.unit) ? widget.med!.unit : 'tablet';
  late final Map<DoseSlot, double> _dose = {...?widget.med?.dose};
  late bool _asNeeded = widget.med?.asNeeded ?? false;
  late FoodTiming _food = widget.med?.food ?? FoodTiming.any;
  late bool _remind = widget.med?.remind ?? true;

  @override
  void dispose() {
    _name.dispose();
    _strength.dispose();
    _days.dispose();
    super.dispose();
  }

  List<double> get _amounts => _unit == 'ml' ? const [0, 2.5, 5, 7.5, 10, 15, 20] : const [0, 0.5, 1, 1.5, 2, 3];

  void _done() {
    final name = _name.text.trim();
    if (name.length < 2) return;
    final days = int.tryParse(_days.text.trim());
    final dose = {for (final e in _dose.entries) if (e.value > 0) e.key: e.value};
    Navigator.of(context).pop(Medicine(
      name: name,
      strength: _strength.text.trim().isEmpty ? null : _strength.text.trim(),
      unit: _unit,
      dose: _asNeeded ? const {} : dose,
      food: _food,
      days: days != null && days > 0 && days <= 730 ? days : null,
      asNeeded: _asNeeded,
      start: widget.med?.start ?? widget.start,
      remind: _remind && !_asNeeded && dose.isNotEmpty,
      rawLine: widget.med?.rawLine,
    ));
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
              Text(widget.med == null ? 'Add medicine' : 'Edit medicine',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Copy it exactly as the doctor wrote it.', style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: _strength, decoration: const InputDecoration(labelText: 'Strength (e.g. 500 mg)')),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: _unit,
                    items: [for (final u in _units) DropdownMenuItem(value: u, child: Text(u))],
                    onChanged: (u) => setState(() {
                      _unit = u ?? _unit;
                      _dose.clear();
                    }),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Only if needed (SOS)'),
                value: _asNeeded,
                onChanged: (v) => setState(() => _asNeeded = v),
              ),
              if (!_asNeeded) ...[
                Text('How much at each time', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                for (final s in DoseSlot.values)
                  Row(
                    children: [
                      Expanded(child: Text(s.label, style: text.bodyLarge)),
                      DropdownButton<double>(
                        value: _amounts.contains(_dose[s] ?? 0.0) ? (_dose[s] ?? 0.0) : 0.0,
                        items: [
                          for (final a in _amounts)
                            DropdownMenuItem(value: a, child: Text(a == 0 ? 'None' : '${vaultNum(a)} $_unit')),
                        ],
                        onChanged: (a) => setState(() => _dose[s] = a ?? 0.0),
                      ),
                    ],
                  ),
              ],
              const SizedBox(height: 8),
              SegmentedButton<FoodTiming>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: FoodTiming.any, label: Text('Any time')),
                  ButtonSegment(value: FoodTiming.before, label: Text('Before food')),
                  ButtonSegment(value: FoodTiming.after, label: Text('After food')),
                ],
                selected: {_food},
                onSelectionChanged: (s) => setState(() => _food = s.first),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'For how many days (leave empty if ongoing)'),
              ),
              if (!_asNeeded)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remind me'),
                  subtitle: const Text("Reminders don't show the medicine's name on the lock screen."),
                  value: _remind,
                  onChanged: (v) => setState(() => _remind = v),
                ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _done, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Add or edit one test result. Returns null when cancelled.
Future<LabValue?> showLabEditor(BuildContext context, LabValue? lab) => showModalBottomSheet<LabValue>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _LabEditor(lab: lab),
    );

class _LabEditor extends StatefulWidget {
  final LabValue? lab;
  const _LabEditor({required this.lab});

  @override
  State<_LabEditor> createState() => _LabEditorState();
}

class _LabEditorState extends State<_LabEditor> {
  late final _test = TextEditingController(text: widget.lab?.test ?? '');
  late final _value = TextEditingController(text: widget.lab == null ? '' : vaultNum(widget.lab!.value));
  late final _unit = TextEditingController(text: widget.lab?.unit ?? '');
  late final _low = TextEditingController(text: widget.lab?.low == null ? '' : vaultNum(widget.lab!.low!));
  late final _high = TextEditingController(text: widget.lab?.high == null ? '' : vaultNum(widget.lab!.high!));

  @override
  void dispose() {
    for (final c in [_test, _value, _unit, _low, _high]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', ''));

  void _done() {
    final value = _n(_value);
    if (_test.text.trim().length < 2 || value == null) return;
    Navigator.of(context).pop(LabValue(
      test: _test.text.trim(),
      raw: widget.lab?.raw,
      value: value,
      unit: _unit.text.trim(),
      low: _n(_low),
      high: _n(_high),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const numKeys = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.lab == null ? 'Add result' : 'Edit result', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Copy the value and the range printed on the report.',
                  style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
              const SizedBox(height: 12),
              TextField(controller: _test, decoration: const InputDecoration(labelText: 'Test')),
              Row(
                children: [
                  Expanded(child: TextField(controller: _value, keyboardType: numKeys, decoration: const InputDecoration(labelText: 'Result'))),
                  const SizedBox(width: 12),
                  Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unit'))),
                ],
              ),
              Row(
                children: [
                  Expanded(child: TextField(controller: _low, keyboardType: numKeys, decoration: const InputDecoration(labelText: 'Range from'))),
                  const SizedBox(width: 12),
                  Expanded(child: TextField(controller: _high, keyboardType: numKeys, decoration: const InputDecoration(labelText: 'Range to'))),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _done, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}
