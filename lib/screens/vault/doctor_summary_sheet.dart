/// "Doctor summary": pick what to include, make a PDF, share it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/storage/health_store.dart';
import '../../core/vault/daily_life.dart';
import '../../core/vault/doctor_summary.dart';
import '../../core/vault/doctor_summary_pdf.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_tokens.dart';
import 'pdf_text_rasterizer.dart';

/// [personId] null = the user's own summary, else a family member's.
/// [store] adds the last 4 weeks of sleep, heart and steps (the user's
/// own summary only: family members' watch data isn't on this phone).
Future<void> showDoctorSummarySheet(
  BuildContext context,
  VaultService vault, {
  DateTime Function()? now,
  String? personId,
  String? name,
  HealthStore? store,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _DoctorSummarySheet(
        vault: vault,
        now: now ?? DateTime.now,
        personId: personId,
        name: name,
        store: personId == null ? store : null,
      ),
    );

class _DoctorSummarySheet extends StatefulWidget {
  final VaultService vault;
  final DateTime Function() now;
  final String? personId;
  final String? name;
  final HealthStore? store;
  const _DoctorSummarySheet({required this.vault, required this.now, this.personId, this.name, this.store});

  @override
  State<_DoctorSummarySheet> createState() => _DoctorSummarySheetState();
}

class _DoctorSummarySheetState extends State<_DoctorSummarySheet> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late final List<SummarySection> _available = [
    for (final s in SummarySection.values)
      if (s != SummarySection.dailyLife || widget.store != null) s,
  ];
  late final Set<SummarySection> _sections = {..._available};
  bool _lastYear = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    setState(() => _busy = true);
    try {
      final now = widget.now();
      final summary = DoctorSummary.build(
        (await widget.vault.load()).of(widget.personId),
        now: now,
        name: _name.text,
        sections: _sections,
        months: _lastYear ? 12 : null,
        dailyLife: widget.store != null && _sections.contains(SummarySection.dailyLife)
            ? await DailyLife.load(widget.store!, now)
            : const [],
      );
      if (summary.isEmpty) {
        if (!mounted) return;
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nothing to include yet. Add records first.')));
        return;
      }
      final bytes = await DoctorSummaryPdf.render(summary, rasterize: rasterizePdfText);
      final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'HUX-health-summary-$day.pdf')],
        subject: 'Health summary',
        // Needed on iPad and on iPhone since iOS 26.
        sharePositionOrigin: _shareOrigin(),
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't make the PDF. Try again.")));
    }
  }

  Rect? _shareOrigin() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 1, height: 1);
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
              Text('Doctor summary', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'A PDF of your medicines, latest results and reports, plus your last 4 weeks of sleep, heart and '
                'steps from your watch, to show or send to your doctor. '
                'It is made on your phone; you choose where it goes.',
                style: text.bodyMedium?.copyWith(color: HuxColors.mutedText),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name on the summary (optional)'),
              ),
              const SizedBox(height: 16),
              Text('Include', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _available)
                    FilterChip(
                      label: Text(s.label),
                      selected: _sections.contains(s),
                      onSelected: (on) => setState(() {
                        if (on) {
                          _sections.add(s);
                        } else {
                          _sections.remove(s);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Last 12 months')),
                  ButtonSegment(value: false, label: Text('Everything')),
                ],
                selected: {_lastYear},
                onSelectionChanged: (s) => setState(() => _lastYear = s.first),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _busy || _sections.isEmpty ? null : _make,
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Make PDF and share'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
