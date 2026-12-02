/// One saved record: its pages, medicines, results, the doctor's words,
/// and questions to take to the next visit.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/vault/lab_parser.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import 'vault_widgets.dart';

class VaultRecordScreen extends StatefulWidget {
  final VaultDoc doc;
  final VaultService vault;

  const VaultRecordScreen({super.key, required this.doc, required this.vault});

  @override
  State<VaultRecordScreen> createState() => _VaultRecordScreenState();
}

class _VaultRecordScreenState extends State<VaultRecordScreen> {
  late VaultDoc _doc = widget.doc;
  final _pages = <String, Future<Uint8List?>>{};

  Future<Uint8List?> _page(String id) => _pages[id] ??= widget.vault.page(id);

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this record?'),
        content: const Text('Its pages, results and medicine reminders are removed from this phone. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.vault.delete(_doc.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _remind(Medicine m, bool on) async {
    await widget.vault.setRemind(_doc.id, m, on);
    setState(() => _doc = _doc.copyWith(medicines: [for (final x in _doc.medicines) x.key == m.key ? x.copyWith(remind: on) : x]));
  }

  void _openPage(String id, int i) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text('Page ${i + 1}')),
          body: FutureBuilder<Uint8List?>(
            future: _page(id),
            builder: (_, s) => s.data == null
                ? const Center(child: CircularProgressIndicator())
                : InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(s.data!))),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final d = _doc;
    final sub = [vaultDate(d.date), if (d.partLabel.isNotEmpty) d.partLabel].join(' · ');
    return Scaffold(
      appBar: AppBar(
        title: Text(d.type.label),
        actions: [IconButton(tooltip: 'Delete record', onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          HuxHeroCard(icon: vaultIcon(d.type), color: vaultTypeColor(d.type), eyebrow: d.type.label, title: d.title, subtitle: sub),
          if (d.imageIds.isNotEmpty) ...[
            const SizedBox(height: HuxSpacing.md),
            SizedBox(
              height: 140,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: d.imageIds.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Semantics(
                  button: true,
                  label: 'Open page ${i + 1}',
                  child: GestureDetector(
                    onTap: () => _openPage(d.imageIds[i], i),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: FutureBuilder<Uint8List?>(
                        future: _page(d.imageIds[i]),
                        builder: (_, s) => s.data == null
                            ? Container(width: 105, height: 140, color: HuxColors.hairline)
                            : Image.memory(s.data!, width: 105, height: 140, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (d.findings.isNotEmpty) ...[
            const VaultSectionTitle("Doctor's words"),
            HuxCard(
              child: Text(d.findings, style: text.bodyLarge?.copyWith(height: 1.45, fontStyle: FontStyle.italic)),
            ),
          ],
          if (d.medicines.isNotEmpty) ...[
            const VaultSectionTitle('Medicines'),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
              child: Column(
                children: [
                  for (final m in d.medicines)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text([m.name, if (m.strength != null) m.strength].join(' '),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(m.scheduleLabel),
                      value: m.remind,
                      onChanged: m.asNeeded || m.dose.isEmpty ? null : (v) => _remind(m, v),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text('Switch on to get a reminder at each dose time. Never change a dose without your doctor.',
                  style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
            ),
          ],
          if (d.labs.isNotEmpty) ...[
            const VaultSectionTitle('Test results'),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 8),
              child: Column(
                children: [
                  for (final l in d.labs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.test, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                if (LabCatalog.byName(l.test)?.about != null)
                                  Text(LabCatalog.byName(l.test)!.about,
                                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                                if (l.rangeLabel != null)
                                  Text('Range on report: ${l.rangeLabel}',
                                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(l.valueLabel, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              LabFlagPill(l.flag),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (d.followUp != null) ...[
            const VaultSectionTitle('Follow-up'),
            HuxCard(child: Text(vaultDate(d.followUp!), style: text.titleMedium)),
          ],
          const VaultSectionTitle('Questions for your doctor'),
          HuxCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final q in doctorQuestions(d.type))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.help_outline_rounded, size: 18, color: vaultColor),
                        const SizedBox(width: 8),
                        Expanded(child: Text(q, style: text.bodyLarge)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: HuxSpacing.lg),
          Text(
            'HUX keeps and explains your records. It does not diagnose. Ask your doctor what they mean for you.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}
