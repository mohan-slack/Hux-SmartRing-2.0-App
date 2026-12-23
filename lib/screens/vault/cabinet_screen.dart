/// Medicine cabinet: packs at home and when they expire.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/vault/doc_scanner.dart';
import '../../core/vault/medicine_cabinet.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import 'vault_widgets.dart';

class CabinetScreen extends StatefulWidget {
  final VaultService vault;
  final DocScanner? scanner;
  final String? personId;
  final String? personName;
  final DateTime Function()? now;

  const CabinetScreen({super.key, required this.vault, this.scanner, this.personId, this.personName, this.now});

  @override
  State<CabinetScreen> createState() => _CabinetScreenState();
}

class _CabinetScreenState extends State<CabinetScreen> {
  List<StockItem> _items = const [];
  bool _busy = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final d = (await widget.vault.load()).of(widget.personId);
      if (mounted) setState(() => _items = [...d.cabinet]..sort((a, b) => a.expiry.compareTo(b.expiry)));
    } on VaultLockedOut {
      // The Vault screen explains.
    }
  }

  Future<void> _scan() async {
    final s = widget.scanner;
    if (s == null) return;
    setState(() => _busy = true);
    try {
      final pages = await s.scan(ScanSource.camera);
      if (!mounted) return;
      setState(() => _busy = false);
      if (pages == null) return;
      await _confirm(name: ExpiryReader.name(pages.text), expiry: ExpiryReader.find(pages.text), fromScan: true);
    } on DocScanException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't read the pack. Try again or add it by hand.")));
    }
  }

  Future<void> _confirm({String? name, DateTime? expiry, bool fromScan = false}) async {
    final result = await showModalBottomSheet<(String, DateTime)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _StockSheet(name: name, expiry: expiry, fromScan: fromScan, now: _now()),
    );
    if (result == null) return;
    await widget.vault.addStock(result.$1, result.$2, personId: widget.personId);
    await _reload();
  }

  Future<void> _remove(StockItem it) async {
    await widget.vault.removeStock(it.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = _now();
    final who = widget.personName;
    return Scaffold(
      appBar: AppBar(title: Text(who == null ? 'Medicine cabinet' : "$who's medicine cabinet")),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.scanner == null || _busy ? null : _scan,
        icon: const Icon(Icons.document_scanner_rounded),
        label: const Text('Scan a pack'),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 100),
            children: [
              const HuxHeroCard(
                icon: Icons.medication_liquid_rounded,
                color: vaultColor,
                eyebrow: 'At home',
                title: 'Know what has expired',
                subtitle: 'Photograph the side of a strip or box where EXP is printed. HUX reminds you a month before.',
              ),
              const SizedBox(height: HuxSpacing.md),
              if (_items.isEmpty)
                const HuxEmptyState(
                  icon: Icons.medication_rounded,
                  color: vaultColor,
                  title: 'No packs yet',
                  body: 'Scan a pack, or add one by hand.',
                )
              else
                HuxCard(
                  padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
                  child: Column(
                    children: [
                      for (final it in _items)
                        Builder(builder: (_) {
                          final left = it.daysLeft(now);
                          final (label, color) = left < 0
                              ? ('Expired ${vaultDate(it.expiry)}', HuxColors.rundown)
                              : left <= 30
                                  ? (left == 0 ? 'Expires today' : 'Expires in $left ${left == 1 ? 'day' : 'days'}', HuxColors.stretched)
                                  : ('Good until ${vaultDate(it.expiry)}', HuxColors.recharged);
                          return HuxListRow(
                            icon: left < 0 ? Icons.block_rounded : Icons.medication_rounded,
                            color: color,
                            title: it.name,
                            subtitle: label,
                            trailing: IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () => _remove(it),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _confirm(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add by hand'),
                ),
              ),
              Text(
                "Don't use expired medicine. Ask your pharmacist how to dispose of it safely.",
                style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
              ),
            ],
          ),
          if (_busy) const HuxBusyOverlay(message: 'Reading the pack…'),
        ],
      ),
    );
  }
}

class _StockSheet extends StatefulWidget {
  final String? name;
  final DateTime? expiry;
  final bool fromScan;
  final DateTime now;
  const _StockSheet({this.name, this.expiry, required this.fromScan, required this.now});

  @override
  State<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends State<_StockSheet> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late DateTime? _expiry = widget.expiry;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? DateTime(widget.now.year + 1, widget.now.month, widget.now.day),
      firstDate: DateTime(widget.now.year - 5),
      lastDate: DateTime(widget.now.year + 10),
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final e = _expiry;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Check and save', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              if (widget.fromScan)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.expiry == null
                        ? "HUX couldn't find the expiry date. Pick it from the pack."
                        : 'Check the name and date against the pack.',
                    style: text.bodyMedium?.copyWith(color: HuxColors.mutedText),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Medicine'),
                onChanged: (_) => setState(() {}),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Expiry date'),
                subtitle: Text(e == null ? 'Not set' : vaultDate(e)),
                trailing: const Icon(Icons.edit_calendar_rounded),
                onTap: _pick,
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _name.text.trim().length < 2 || e == null ? null : () => Navigator.pop(context, (_name.text.trim(), e)),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
