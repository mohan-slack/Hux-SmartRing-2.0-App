/// "Ask your records": type a question, see the matching records with
/// where each line came from. Rules first; AI only after its checks.
/// Behind --dart-define=HUX_ASK_RECORDS=true for now.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/intel/records_ask.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

class AskRecordsScreen extends StatefulWidget {
  final RecordsAsk ask;

  /// Whose records ("Your records", "Amma's records").
  final String whose;

  const AskRecordsScreen({super.key, required this.ask, this.whose = 'Your records'});

  @override
  State<AskRecordsScreen> createState() => _AskRecordsScreenState();
}

class _AskRecordsScreenState extends State<AskRecordsScreen> {
  final _input = TextEditingController();
  final _turns = <(String, AskReply)>[];
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final q = (text ?? _input.text).trim();
    if (q.isEmpty || _busy) return;
    setState(() => _busy = true);
    final reply = await widget.ask.ask(q);
    if (!mounted) return;
    setState(() {
      _turns.insert(0, (q, reply));
      _busy = false;
      _input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ask ${widget.whose.toLowerCase()}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(hintText: 'e.g. HbA1c history', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Ask',
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(HuxSpacing.lg),
              children: [
                if (_turns.isEmpty) ...[
                  Text('Ask about your tests, medicines or documents. Answers come only from your own records, '
                      'on this phone.',
                      style: TextStyle(fontSize: 15, height: 1.4, color: huxMuted)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final e in RecordsAsk.examples) ActionChip(label: Text(e), onPressed: () => _send(e))],
                  ),
                ],
                for (final (q, r) in _turns) ...[
                  Text(q, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: huxInk)),
                  const SizedBox(height: 8),
                  _ReplyCard(r, onAsk: _send),
                  const SizedBox(height: 20),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReplyCard extends StatelessWidget {
  final AskReply reply;
  final ValueChanged<String> onAsk;

  const _ReplyCard(this.reply, {required this.onAsk});

  static const _floorFooter = "From your Health Records. HUX shows your records; it doesn't diagnose.";

  @override
  Widget build(BuildContext context) {
    final body = TextStyle(fontSize: 15, height: 1.4, color: huxInk);
    final small = TextStyle(fontSize: 12, height: 1.35, color: huxMuted);
    return switch (reply) {
      StopReply(:final stop) => HuxTile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(stop.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: huxInk)),
              const SizedBox(height: 6),
              Text(stop.body, style: body),
              if (stop.calls.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in stop.calls)
                      FilledButton.icon(
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: c.number)),
                        icon: const Icon(Icons.call_rounded, size: 18),
                        label: Text(c.label),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      FactsReply(:final title, :final lines, :final cites, :final aiWithheld) => HuxTile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: huxInk)),
              const SizedBox(height: 6),
              for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(l, style: body)),
              if (cites.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('From: ${cites.map((c) => '${c.title} (${dayLabel(c.date)})').join('; ')}', style: small),
              ],
              if (aiWithheld) ...[
                const SizedBox(height: 4),
                Text("HUX's explanation didn't pass its safety checks, so you're seeing the records only.", style: small),
              ],
              const SizedBox(height: 4),
              Text(_floorFooter, style: small),
            ],
          ),
        ),
      AiReply(:final text, :final cites) => HuxTile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: body),
              const SizedBox(height: 6),
              Text('From: ${cites.map((c) => '${c.title} (${dayLabel(c.date)})').join('; ')}', style: small),
              Text('Explained on this phone.', style: small),
            ],
          ),
        ),
      NoMatchReply(:final examples) => HuxTile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("HUX didn't find that in your records. Try:", style: body),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final e in examples) ActionChip(label: Text(e), onPressed: () => onAsk(e))],
              ),
            ],
          ),
        ),
    };
  }
}
