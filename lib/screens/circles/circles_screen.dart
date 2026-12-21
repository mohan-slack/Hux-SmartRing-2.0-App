/// Circles: your small groups, and Start / Join with a 6-digit code.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/circles/circles.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';
import 'circle_screen.dart';

class CirclesScreen extends StatefulWidget {
  final CirclesService service;

  const CirclesScreen({super.key, required this.service});

  @override
  State<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends State<CirclesScreen> {
  List<Circle>? _circles;
  String? _error;

  CirclesBackend get _b => widget.service.backend;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await _b.myCircles();
      if (mounted) {
        setState(() {
          _circles = c;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't load your Circles. Check your internet and try again.");
    }
  }

  void _say(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _open(Circle c) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CircleScreen(circle: c, service: widget.service)));
    await _load();
  }

  Future<void> _start() async {
    final got = await showDialog<({String name, String me})>(context: context, builder: (_) => const _StartDialog());
    if (got == null || !mounted) return;
    try {
      final r = await _b.create(got.name, got.me);
      if (!mounted) return;
      await showCodeSheet(context, circleName: got.name, code: r.code);
      await _load();
    } catch (_) {
      _say("Couldn't start the Circle. Try again.");
    }
  }

  Future<void> _join() async {
    final code = await showDialog<String>(context: context, builder: (_) => const _CodeDialog());
    if (code == null || !mounted) return;
    try {
      final preview = await _b.peek(code);
      if (!mounted) return;
      if (preview == null) {
        _say('That code is wrong or has expired. Ask for a new one.');
        return;
      }
      final me = await showDialog<String>(context: context, builder: (_) => _JoinDialog(preview));
      if (me == null) return;
      final id = await _b.join(code, me);
      if (!mounted) return;
      if (id == null) {
        _say('That code has expired. Ask for a new one.');
        return;
      }
      await _load();
      final joined = _circles?.where((c) => c.id == id).firstOrNull;
      if (joined != null && mounted) await _open(joined);
    } catch (e) {
      _say('$e'.contains('too many') ? 'Too many tries. Wait an hour and try again.' : "Couldn't join. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final circles = _circles;
    return Scaffold(
      appBar: AppBar(title: const Text('Circles')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          Text('2 to 6 people who keep each other going: family, a partner, gym friends. '
              'They see the walks and workouts you finish and send claps back. '
              'Never your health records, medicines or health numbers.',
              style: TextStyle(fontSize: 15, height: 1.4, color: huxInk)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: FilledButton.icon(onPressed: _start, icon: const Icon(Icons.add_rounded), label: const Text('Start a Circle'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: _join, icon: const Icon(Icons.pin_rounded), label: const Text('Join with code'))),
            ],
          ),
          const SizedBox(height: 20),
          if (_error != null) Text(_error!, style: TextStyle(color: huxMuted)),
          if (circles == null && _error == null) const Center(child: CircularProgressIndicator()),
          if (circles != null && circles.isEmpty)
            Text('No Circles yet.', style: TextStyle(fontSize: 15, color: huxMuted)),
          for (final c in circles ?? const <Circle>[]) ...[
            HuxTile(
              onTap: () => _open(c),
              child: Row(
                children: [
                  const Icon(Icons.groups_rounded),
                  const SizedBox(width: 12),
                  Expanded(child: Text(c.name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: huxInk))),
                  Icon(Icons.chevron_right_rounded, color: huxMuted),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// The code, big, with a 10-minute countdown and Share.
Future<void> showCodeSheet(BuildContext context, {required String circleName, required String code}) =>
    showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (_) => _CodeSheet(circleName, code));

class _CodeSheet extends StatefulWidget {
  final String circleName;
  final String code;
  const _CodeSheet(this.circleName, this.code);

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  static const valid = Duration(minutes: 10);
  late final DateTime _until = DateTime.now().add(valid);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _until.difference(DateTime.now());
    final expired = left.isNegative;
    final spaced = '${widget.code.substring(0, 3)} ${widget.code.substring(3)}';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 0, HuxSpacing.lg, HuxSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Join code for ${widget.circleName}', style: TextStyle(fontSize: 16, color: huxMuted)),
            const SizedBox(height: 8),
            Semantics(
              label: 'Code ${widget.code.split('').join(' ')}',
              child: Text(spaced,
                  style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, letterSpacing: 4, color: expired ? huxMuted : huxInk)),
            ),
            const SizedBox(height: 4),
            Text(
              expired ? 'Expired — make a new code from the Circle.' : 'Valid for ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}. One person per code.',
              style: TextStyle(fontSize: 13, color: huxMuted),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: expired ? null : () => Clipboard.setData(ClipboardData(text: widget.code)),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: expired
                        ? null
                        : () => SharePlus.instance.share(ShareParams(
                              text: 'Join my HUX Circle "${widget.circleName}": open HUX → Plans → Circles → Join with code → '
                                  '${widget.code} (valid 10 minutes).',
                            )),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Name, your name, and the 18+ check.
class _StartDialog extends StatefulWidget {
  const _StartDialog();

  @override
  State<_StartDialog> createState() => _StartDialogState();
}

class _StartDialogState extends State<_StartDialog> {
  final _name = TextEditingController();
  final _me = TextEditingController();
  bool _adult = false;

  @override
  void dispose() {
    _name.dispose();
    _me.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = CirclesService.checkName(_name.text) == null && CirclesService.checkName(_me.text) == null && _adult;
    return AlertDialog(
      title: const Text('Start a Circle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'Circle name', hintText: 'e.g. Family walks'),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _me,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'Your name in this Circle', hintText: 'e.g. Mohan'),
            onChanged: (_) => setState(() {}),
          ),
          _AdultCheck(value: _adult, onChanged: (v) => setState(() => _adult = v)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: ok ? () => Navigator.pop(context, (name: _name.text.trim(), me: _me.text.trim())) : null,
          child: const Text('Start'),
        ),
      ],
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = CirclesService.validCode(_code.text);
    return AlertDialog(
      title: const Text('Join with a code'),
      content: TextField(
        controller: _code,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(labelText: '6-digit code'),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: ok ? () => Navigator.pop(context, _code.text.trim()) : null, child: const Text('Next')),
      ],
    );
  }
}

class _JoinDialog extends StatefulWidget {
  final CirclePreview preview;
  const _JoinDialog(this.preview);

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final _me = TextEditingController();
  bool _adult = false;

  @override
  void dispose() {
    _me.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    final ok = CirclesService.checkName(_me.text) == null && _adult;
    return AlertDialog(
      title: Text('Join ${p.name}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('In it: ${p.members.join(', ')}'),
          const SizedBox(height: 8),
          const Text('They will see the walks and workouts you finish. You can change this or leave any time.'),
          TextField(
            controller: _me,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'Your name in this Circle'),
            onChanged: (_) => setState(() {}),
          ),
          _AdultCheck(value: _adult, onChanged: (v) => setState(() => _adult = v)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: ok ? () => Navigator.pop(context, _me.text.trim()) : null, child: const Text('Join')),
      ],
    );
  }
}

class _AdultCheck extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _AdultCheck({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text("I'm 18 or older"),
        subtitle: const Text('Circles are for adults only.'),
      );
}
