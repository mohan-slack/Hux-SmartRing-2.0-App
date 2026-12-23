/// HUX coach chat: consent first (showing exactly what is shared), then
/// a simple chat with quick questions, on-phone safety cards with
/// tap-to-call help numbers, and controls to clear or stop sharing.
library;

import 'package:material_ui/material_ui.dart';
import '../../theme/hux_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/coach/coach_notes.dart';
import '../../core/coach/coach_service.dart';
import '../../core/coach/safety.dart';
import '../../theme/hux_glass.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_3d.dart';
import '../../widgets/hux/hux_kit.dart';

/// A question to open the coach with (e.g. from the Home "coach noticed"
/// card): which specialist, and the text placed in the box — the user
/// still taps send, so nothing goes out without them.
class CoachDraft {
  final CoachTopic topic;
  final String text;
  const CoachDraft(this.topic, this.text);
}

/// Look of each specialist: 3D object + colour.
({Hux3D object, Color color}) coachTopicLook(CoachTopic t) => switch (t) {
      CoachTopic.general => (object: Hux3D.bubble, color: HuxColors.ringCharge),
      CoachTopic.sleep => (object: Hux3D.pillow, color: HuxColors.ringSleep),
      CoachTopic.food => (object: Hux3D.bowl, color: HuxColors.ringFood),
      CoachTopic.move => (object: Hux3D.shoe, color: HuxColors.ringSteps),
    };

class CoachScreen extends StatefulWidget {
  final CoachService coach;

  /// True when shown as the Coach tab: transparent background and the
  /// input lifted above the floating nav bar.
  final bool embedded;

  /// Pinged when the Coach tab becomes visible: re-checks consent and
  /// history (e.g. after "Stop sharing" in Privacy & account).
  final Listenable? refreshSignal;

  /// "Not now" on the consent view inside the tab (e.g. go to Home).
  final VoidCallback? onNotNow;

  /// Set from elsewhere to open a specialist with a question ready to
  /// send. The screen reads it, then sets it back to null.
  final ValueNotifier<CoachDraft?>? draft;

  const CoachScreen({
    super.key,
    required this.coach,
    this.embedded = false,
    this.refreshSignal,
    this.onNotNow,
    this.draft,
  });

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

enum _Menu { notes, shared, clear, stop }

class _CoachScreenState extends State<CoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _loading = true;
  bool _consent = false;
  bool _sending = false;
  List<ChatMessage> _messages = const [];
  List<String>? _shared;
  CoachTopic _topic = CoachTopic.general;

  /// Last message per specialist, for the little "new" dots on the strip.
  Map<CoachTopic, ChatMessage?> _last = const {};

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_onRefresh);
    widget.draft?.addListener(_onDraft);
    _init().then((_) => _onDraft());
  }

  void _onDraft() {
    final d = widget.draft?.value;
    // While loading, initState's _init().then(_onDraft) picks it up.
    if (d == null || _sending || _loading || !mounted) return;
    widget.draft!.value = null;
    _input.text = d.text;
    _input.selection = TextSelection.collapsed(offset: d.text.length);
    if (d.topic != _topic) {
      _switchTopic(d.topic);
    } else {
      setState(() {});
    }
  }

  Future<void> _switchTopic(CoachTopic t) async {
    if (_sending) return;
    setState(() => _topic = t);
    List<ChatMessage> history;
    try {
      history = _consent ? await widget.coach.history(topic: t) : const <ChatMessage>[];
    } catch (_) {
      history = const [];
    }
    if (!mounted || _topic != t) return;
    setState(() => _messages = history);
    _toBottom();
  }

  void _onRefresh() {
    if (!_sending) _init();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefresh);
    widget.draft?.removeListener(_onDraft);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final bool consent;
    final List<ChatMessage> history;
    List<String>? shared;
    var last = const <CoachTopic, ChatMessage?>{};
    final topic = _topic;
    try {
      consent = await widget.coach.hasConsent();
      history = consent ? await widget.coach.history(topic: topic) : const <ChatMessage>[];
      if (consent) {
        try {
          last = await widget.coach.lastMessages();
        } catch (_) {}
      }
      try {
        // Also when consented: the chat shows these as small context chips.
        shared = (await widget.coach.previewContext()).preview();
      } catch (_) {
        shared = null;
      }
    } catch (_) {
      // Never an endless spinner: show the consent/empty state instead.
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _consent = consent;
      if (_topic == topic) _messages = history;
      _shared = shared;
      _last = last;
      _loading = false;
    });
    _toBottom();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _agree() async {
    await widget.coach.giveConsent();
    if (!mounted) return;
    setState(() => _consent = true);
  }

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _sending) return;
    final topic = _topic;
    _input.clear();
    // Show the message (and any safety card) immediately.
    setState(() {
      _sending = true;
      _messages = [
        ..._messages,
        ChatMessage(role: ChatRole.user, text: t, at: DateTime.now(), safety: SafetyCheck.check(t)?.kind),
      ];
    });
    _toBottom();
    try {
      final updated = await widget.coach.send(t, topic: topic);
      if (!mounted) return;
      setState(() {
        _last = {..._last, topic: updated.lastOrNull};
        if (_topic == topic) _messages = updated;
      });
    } on CoachException catch (e) {
      if (!mounted) return;
      if (e.kind == CoachErrorKind.tooLong) {
        setState(() => _messages = _messages.sublist(0, _messages.length - 1));
        _input.text = t;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  Future<void> _report(int index) async {
    final reason = await showModalBottomSheet<ReportReason>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Report this reply'),
              subtitle: Text('HUX gets this reply and your question to review. Your health numbers are not sent.'),
            ),
            for (final r in ReportReason.values)
              ListTile(title: Text(r.label), onTap: () => Navigator.pop(c, r)),
          ],
        ),
      ),
    );
    if (reason == null) return;
    try {
      final updated = await widget.coach.report(index, reason, topic: _topic);
      if (!mounted) return;
      setState(() => _messages = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thanks — we\'ll review it.')));
    } on CoachException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _retry() async {
    if (_sending) return;
    setState(() => _sending = true);
    _toBottom();
    try {
      final updated = await widget.coach.retryLast(topic: _topic);
      if (mounted) setState(() => _messages = updated);
    } on CoachException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  Future<void> _onMenu(_Menu m) async {
    switch (m) {
      case _Menu.notes:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: HuxColors.card,
          builder: (_) => _NotesSheet(notes: widget.coach.notes),
        );
        // The chips at the top show what's shared: refresh them.
        try {
          final shared = (await widget.coach.previewContext()).preview();
          if (mounted) setState(() => _shared = shared);
        } catch (_) {}
      case _Menu.shared:
        final lines = (await widget.coach.previewContext()).preview();
        if (!mounted) return;
        await showModalBottomSheet<void>(
          context: context,
          builder: (_) => Padding(
            padding: const EdgeInsets.all(HuxSpacing.lg),
            child: _SharedList(lines: lines),
          ),
        );
      case _Menu.clear:
        await widget.coach.clearHistory(topic: _topic);
        if (mounted) {
          setState(() {
            _messages = const [];
            _last = {..._last, _topic: null};
          });
        }
      case _Menu.stop:
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Stop sharing?'),
            content: const Text('The coach will stop, and your chat on this phone will be deleted.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Stop & delete')),
            ],
          ),
        );
        if (ok != true) return;
        await widget.coach.withdrawConsent();
        final shared = (await widget.coach.previewContext()).preview();
        if (!mounted) return;
        setState(() {
          _consent = false;
          _messages = const [];
          _last = const {};
          _shared = shared;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Row(
          children: [
            const _CoachAvatar(size: 32),
            const SizedBox(width: HuxSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_consent && _topic != CoachTopic.general ? '${_topic.label} coach' : 'HUX coach'),
                Text(_sending ? 'typing…' : (_consent ? _topic.blurb : 'Your wellness companion'),
                    style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ],
        ),
        actions: [
          if (_consent)
            PopupMenuButton<_Menu>(
              onSelected: _onMenu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Menu.notes, child: Text('Coach notes')),
                PopupMenuItem(value: _Menu.shared, child: Text('What HUX shares')),
                PopupMenuItem(value: _Menu.clear, child: Text('Clear this chat')),
                PopupMenuItem(value: _Menu.stop, child: Text('Stop sharing & delete chat')),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !widget.coach.hasBackend
              ? const _Message(text: 'The coach needs the HUX online service, which isn\'t set up in this build yet.')
              : !_consent
                  ? _ConsentView(
                      shared: _shared ?? const [],
                      onAgree: _agree,
                      onNotNow: widget.onNotNow,
                      bottomInset: widget.embedded ? HuxGlass.navClearance - 16 : 16,
                    )
                  : _chat(context),
    );
  }

  /// "HUX Charge: 72 (Steady)" → "Charge 72": what the coach knows, as chips.
  List<String> get _contextChips {
    final out = <String>[];
    for (final line in _shared ?? const <String>[]) {
      String? after(String p) => line.startsWith(p) ? line.substring(p.length).trim() : null;
      final charge = after('HUX Charge:');
      final night = after('Last night:');
      final steps = after('Steps today:');
      final protein = after('Protein today:');
      if (charge != null) out.add('Charge ${charge.split(' ').first}');
      if (night != null) out.add('Sleep ${night.replaceAll(' sleep', '')}');
      if (steps != null) out.add('Steps ${steps.split(' ').first}');
      if (protein != null) out.add('Protein ${protein.split(' of').first}');
    }
    return out.take(3).toList();
  }

  static List<({IconData icon, Color color, String text})> _suggestionsFor(CoachTopic t) => switch (t) {
        CoachTopic.general => const [
            (icon: Icons.wb_sunny_rounded, color: HuxColors.ringSteps, text: 'What should I do today?'),
            (icon: Icons.bedtime_rounded, color: HuxColors.ringSleep, text: 'How can I sleep better tonight?'),
            (icon: Icons.restaurant_rounded, color: HuxColors.ringFood, text: 'Easy protein ideas for my diet'),
            (icon: Icons.bolt_rounded, color: HuxColors.ringCharge, text: 'Why is my charge low today?'),
          ],
        CoachTopic.sleep => const [
            (icon: Icons.bedtime_rounded, color: HuxColors.ringSleep, text: 'Why do I wake up tired?'),
            (icon: Icons.self_improvement_rounded, color: HuxColors.ringSleep, text: 'Build me a 10-minute wind-down'),
            (icon: Icons.airline_seat_flat_rounded, color: HuxColors.ringSleep, text: 'Is a nap okay today?'),
            (icon: Icons.coffee_rounded, color: HuxColors.ringSleep, text: 'When should I have my last chai?'),
          ],
        CoachTopic.food => const [
            (icon: Icons.egg_alt_rounded, color: HuxColors.ringFood, text: 'Easy protein ideas for my diet'),
            (icon: Icons.dinner_dining_rounded, color: HuxColors.ringFood, text: 'What should I eat for dinner tonight?'),
            (icon: Icons.rice_bowl_rounded, color: HuxColors.ringFood, text: 'Is my lunch portion okay?'),
            (icon: Icons.currency_rupee_rounded, color: HuxColors.ringFood, text: 'Healthy snacks under ₹30'),
          ],
        CoachTopic.move => const [
            (icon: Icons.directions_walk_rounded, color: HuxColors.ringSteps, text: 'Make me a 2-week walking plan'),
            (icon: Icons.battery_3_bar_rounded, color: HuxColors.ringSteps, text: 'A short workout for a low-energy day'),
            (icon: Icons.accessibility_new_rounded, color: HuxColors.ringSteps, text: 'My knees hurt — what can I do instead?'),
            (icon: Icons.flag_rounded, color: HuxColors.ringSteps, text: 'How many steps should I aim for?'),
          ],
      };

  /// The coach team: one pill per specialist.
  Widget _topicStrip() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg),
        children: [
          for (final t in CoachTopic.values) ...[
            _TopicPill(
              topic: t,
              selected: t == _topic,
              hasChat: _last[t] != null,
              onTap: _sending || t == _topic ? null : () => _switchTopic(t),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _chat(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final look = coachTopicLook(_topic);
    return Column(
      children: [
        _topicStrip(),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.lg),
            children: [
              if (_contextChips.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final c in _contextChips) HuxStatChip(c)],
                ),
                const SizedBox(height: HuxSpacing.md),
              ],
              if (_messages.isEmpty) ...[
                const SizedBox(height: HuxSpacing.sm),
                Row(
                  children: [
                    Hux3DObject(look.object, color: look.color, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_topic == CoachTopic.general ? 'Ask about today' : 'Your ${_topic.label.toLowerCase()} coach',
                              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: huxInk)),
                          const SizedBox(height: 2),
                          Text(
                            _topic == CoachTopic.general
                                ? 'Anything about your day. For deeper help, pick a specialist above.'
                                : 'Knows your ${_topic == CoachTopic.sleep ? 'nights and bedtime' : _topic == CoachTopic.food ? 'meals and protein' : 'steps and effort'}. This chat stays separate.',
                            style: TextStyle(fontSize: 14, height: 1.35, color: huxMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: HuxSpacing.md),
                for (final s in _suggestionsFor(_topic)) ...[
                  HuxTile(
                    onTap: () => _send(s.text),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(s.icon, color: s.color, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(s.text,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
                        ),
                        Icon(Icons.arrow_forward_rounded, color: huxMuted, size: 18),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              for (final (i, m) in _messages.indexed) ...[
                _Bubble(message: m, onReport: m.role == ChatRole.coach && !m.reported ? () => _report(i) : null),
                if (m.safety != null)
                  _SafetyCardView(
                    card: m.safety == SafetyKind.selfHarm ? SafetyCheck.selfHarmCard : SafetyCheck.emergencyCard,
                  ),
              ],
              if (_sending)
                const _TypingBubble()
              else if (CoachService.awaitingReply(_messages))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded, size: 18, color: HuxColors.rundown),
                    label: const Text('Not delivered · Retry', style: TextStyle(color: HuxColors.rundown)),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          // In the tab the shell uses extendBody, so the bottom padding
          // SafeArea sees already includes the floating nav bar. While
          // the keyboard is up the nav bar is hidden behind it, so drop
          // that padding and sit right on the keyboard.
          bottom: View.of(context).viewInsets.bottom == 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.xs, HuxSpacing.lg, HuxSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: HuxColors.card,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: HuxColors.glassStroke),
                    boxShadow: [BoxShadow(color: HuxColors.shadow, blurRadius: 16, offset: const Offset(0, 4))],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: CoachService.maxMessageChars,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _send,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Message your coach…',
                            counterText: '',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      _SendButton(
                        enabled: !_sending && _input.text.trim().isNotEmpty,
                        onTap: () => _send(_input.text),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HuxSpacing.xs),
                Text(
                  'AI coach — it can make mistakes. Wellness tips, not medical advice.',
                  textAlign: TextAlign.center,
                  style: text.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One specialist in the coach strip.
class _TopicPill extends StatelessWidget {
  final CoachTopic topic;
  final bool selected;
  final bool hasChat;
  final VoidCallback? onTap;

  const _TopicPill({required this.topic, required this.selected, required this.hasChat, this.onTap});

  @override
  Widget build(BuildContext context) {
    final look = coachTopicLook(topic);
    return Semantics(
      button: true,
      selected: selected,
      label: '${topic.label} coach',
      child: Material(
        color: selected ? huxSolid : HuxColors.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? huxSolid : HuxColors.glassStroke)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Hux3DObject(look.object, color: look.color, size: 30, animate: false),
                const SizedBox(width: 6),
                Text(topic.label,
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: selected ? Colors.white : huxInk)),
                if (hasChat && !selected) ...[
                  const SizedBox(width: 6),
                  Container(
                      width: 6, height: 6, decoration: BoxDecoration(color: look.color, shape: BoxShape.circle)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The coach's round gradient avatar with the HUX "H".
class _CoachAvatar extends StatelessWidget {
  final double size;
  const _CoachAvatar({this.size = 32});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [HuxColors.ringSleep, HuxColors.ringCharge],
          ),
        ),
        child: Text('H',
            style: TextStyle(
              color: HuxColors.onVivid,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.45,
            )),
      );
}

class _SendButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _SendButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Send',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: HuxMotion.quick,
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? null : HuxColors.hairline,
            gradient: enabled
                ? const LinearGradient(colors: [HuxColors.ringCharge, HuxColors.accentPurple])
                : null,
          ),
          child: Icon(Icons.arrow_upward_rounded, color: enabled ? HuxColors.onVivid : HuxColors.mutedText),
        ),
      ),
    );
  }
}

/// Three dots that pulse while the coach is writing.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HuxSpacing.xs),
      child: Row(
        children: [
          const _CoachAvatar(),
          const SizedBox(width: HuxSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.md, vertical: 14),
            decoration: BoxDecoration(
              color: HuxColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: HuxColors.glassStroke),
            ),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: HuxColors.accentPurple.withValues(
                          alpha: 0.25 + 0.75 * (((_c.value * 3 - i) % 3) < 1 ? 1 - ((_c.value * 3 - i) % 3) : 0),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsentView extends StatelessWidget {
  final List<String> shared;
  final VoidCallback onAgree;
  final VoidCallback? onNotNow;

  /// Space under the buttons: clears the floating nav bar in the tab.
  final double bottomInset;

  const _ConsentView({required this.shared, required this.onAgree, this.onNotNow, this.bottomInset = 16});

  /// "HUX Charge: 36 (Running low)" → "Charge 36".
  static String _chip(String line) {
    final i = line.indexOf(':');
    if (i < 0) return line;
    var k = line.substring(0, i).replaceFirst('HUX ', '').trim();
    var v = line.substring(i + 1).trim();
    final p = v.indexOf(' (');
    if (p > 0) v = v.substring(0, p);
    if (v.length > 18) v = '${v.substring(0, 16)}…';
    if (k.length > 14) k = k.split(' ').first;
    return '$k $v';
  }

  void _details(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: HuxColors.card,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (c, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text('How the coach works', style: huxSora(textStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: huxInk))),
            const SizedBox(height: 12),
            const Text(
              'To give advice that fits you, the coach needs a short summary of your HUX numbers. Your message and '
              'this summary go to HUX\'s server and then to Groq Inc. (an AI provider in the USA) to write the reply. '
              'Neither HUX nor Groq stores it (Groq\'s zero data retention is on) — your chat stays on this phone. '
              'Don\'t share anything you wouldn\'t want an AI service to process.',
              style: TextStyle(fontSize: 15, height: 1.45, color: Color(0xFF3A3646)),
            ),
            const SizedBox(height: 16),
            _SharedList(lines: shared),
            const SizedBox(height: 12),
            Text(
              'Never shared: your name, email, phone number, location, photos, or minute-by-minute readings. '
              'You can stop sharing any time from the menu — that also deletes the chat on this phone.',
              style: TextStyle(fontSize: 14, height: 1.4, color: huxMuted),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget fact(String value, String label) => Expanded(
          child: HuxTile(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, maxLines: 1, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: huxInk)),
                const SizedBox(height: 2),
                Text(label, maxLines: 1, style: TextStyle(fontSize: 13, color: huxMuted)),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.lg),
            children: [
              Text('Ask about your day',
                  style: huxSora(textStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15, color: huxInk))),
              const SizedBox(height: 8),
              Text(
                'Your message and a short summary of your numbers go to Groq (USA) to write the reply. '
                'Not stored by HUX or Groq.',
                style: TextStyle(fontSize: 15, height: 1.4, color: huxMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  fact('Not stored', 'zero retention'),
                  const SizedBox(width: 8),
                  fact('On phone', 'your chat'),
                  const SizedBox(width: 8),
                  fact('Stop', 'any time'),
                ],
              ),
              const SizedBox(height: 20),
              const HuxTileLabel('The coach sees'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in shared)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: HuxColors.card, borderRadius: BorderRadius.circular(999)),
                      child: Text(_chip(l), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: huxInk)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Never: name, email, phone, location, photos.',
                  style: TextStyle(fontSize: 14, color: huxMuted)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _details(context),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: const Text('Read the details'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(HuxSpacing.lg, 8, HuxSpacing.lg, bottomInset),
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: onNotNow ?? () => Navigator.of(context).maybePop(),
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: huxInk),
                  child: const Text('Not now', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: onAgree,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
                  child: const Text('Agree & start', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SharedList extends StatelessWidget {
  final List<String> lines;
  const _SharedList({required this.lines});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('What HUX shares with the coach', style: text.titleSmall),
        const SizedBox(height: HuxSpacing.sm),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: HuxSpacing.xs),
            child: Text('• $l', style: text.bodyMedium),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;

  /// Coach replies only; null hides the report button.
  final VoidCallback? onReport;
  const _Bubble({required this.message, this.onReport});

  @override
  Widget build(BuildContext context) {
    final mine = message.role == ChatRole.user;
    final width = MediaQuery.sizeOf(context).width;
    if (mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: HuxSpacing.sm, bottom: HuxSpacing.xs, left: HuxSpacing.xxl),
          padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.md, vertical: HuxSpacing.sm + 2),
          constraints: BoxConstraints(maxWidth: width * 0.78),
          decoration: const BoxDecoration(
            color: HuxColors.accentPink,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(message.text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: HuxColors.onVivid, height: 1.35)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HuxSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CoachAvatar(),
          const SizedBox(width: HuxSpacing.sm),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.md, HuxSpacing.md, HuxSpacing.md, HuxSpacing.xs),
              decoration: BoxDecoration(
                color: HuxColors.card,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FormattedReply(message.text),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (message.reported)
                        Padding(
                          padding: const EdgeInsets.only(bottom: HuxSpacing.sm),
                          child: Text('Reported', style: Theme.of(context).textTheme.labelSmall),
                        )
                      else if (onReport != null)
                        IconButton(
                          tooltip: 'Report this reply',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: Icon(Icons.outlined_flag, color: HuxColors.mutedText),
                          onPressed: onReport,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Light formatting for coach replies: paragraphs, "- " / "• " / "1. "
/// lists, and **bold**. Anything else is shown as plain text.
class _FormattedReply extends StatelessWidget {
  final String text;
  const _FormattedReply(this.text);

  static final _bullet = RegExp(r'^\s*([-•*]|\d+[.)])\s+');

  List<TextSpan> _spans(String line, TextStyle? base) {
    final out = <TextSpan>[];
    final parts = line.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      out.add(TextSpan(
        text: parts[i],
        style: i.isOdd ? base?.copyWith(fontWeight: FontWeight.w700) : base,
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4);
    final children = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: HuxSpacing.sm));
        continue;
      }
      final m = _bullet.firstMatch(line);
      if (m != null) {
        final marker = m.group(1)!;
        final isNumber = RegExp(r'\d').hasMatch(marker);
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                child: Text(isNumber ? marker : '•',
                    style: base?.copyWith(color: HuxColors.accentPurple, fontWeight: FontWeight.w700)),
              ),
              Expanded(child: Text.rich(TextSpan(children: _spans(line.substring(m.end), base)))),
            ],
          ),
        ));
      } else {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(TextSpan(children: _spans(line, base))),
        ));
      }
    }
    return SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  }
}

class _SafetyCardView extends StatelessWidget {
  final SafetyCard card;
  const _SafetyCardView({required this.card});

  Future<void> _call(BuildContext context, String number) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please dial $number')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HuxSpacing.sm),
      child: GlassPanel(
        strokeColor: HuxColors.rundown,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(card.title, style: text.titleSmall),
            const SizedBox(height: HuxSpacing.xs),
            Text(card.body, style: text.bodyMedium),
            const SizedBox(height: HuxSpacing.sm),
            Wrap(
              spacing: HuxSpacing.sm,
              runSpacing: HuxSpacing.sm,
              children: [
                for (final c in card.calls)
                  FilledButton.tonalIcon(
                    onPressed: () => _call(context, c.number),
                    icon: const Icon(Icons.call),
                    label: Text(c.label),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  const _Message({required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(HuxSpacing.xl),
          child: Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
        ),
      );
}

/// Coach notes: up to 5 lines the coach always keeps in mind. Only the
/// user writes here; the coach never adds anything on its own.
class _NotesSheet extends StatefulWidget {
  final CoachNotes notes;

  const _NotesSheet({required this.notes});

  @override
  State<_NotesSheet> createState() => _NotesSheetState();
}

class _NotesSheetState extends State<_NotesSheet> {
  final _input = TextEditingController();
  List<String> _list = const [];

  static const _examples = ['Knee pain — no jumping', 'Vegetarian on Tuesdays', 'Night shift Mon–Wed', 'I walk with my dog at 7'];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final l = await widget.notes.all();
    if (mounted) setState(() => _list = l);
  }

  Future<void> _add(String text) async {
    final ok = await widget.notes.add(text);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_list.length >= CoachNotes.maxNotes
              ? 'Up to ${CoachNotes.maxNotes} notes — remove one first.'
              : 'Already there, or empty.')));
      return;
    }
    _input.clear();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final full = _list.length >= CoachNotes.maxNotes;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Coach notes', style: huxSora(textStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: huxInk))),
          const SizedBox(height: 4),
          Text(
            'Things the coach should always keep in mind. Sent with each message, like the rest of what HUX shares. '
            'Only you add or remove them.',
            style: TextStyle(fontSize: 14, height: 1.35, color: huxMuted),
          ),
          const SizedBox(height: 14),
          for (final (i, n) in _list.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              decoration: BoxDecoration(color: HuxColors.bg, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Expanded(child: Text(n, style: TextStyle(fontSize: 15, color: huxInk))),
                  IconButton(
                    tooltip: 'Remove',
                    icon: Icon(Icons.close_rounded, size: 20, color: huxMuted),
                    onPressed: () async {
                      await widget.notes.remove(i);
                      await _reload();
                    },
                  ),
                ],
              ),
            ),
          if (!full) ...[
            TextField(
              controller: _input,
              maxLength: CoachNotes.maxChars,
              textInputAction: TextInputAction.done,
              onSubmitted: _add,
              decoration: InputDecoration(
                hintText: 'e.g. ${_examples.first}',
                suffixIcon: IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => _add(_input.text)),
              ),
            ),
            if (_list.isEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final e in _examples) ActionChip(label: Text(e), onPressed: () => _add(e))],
              ),
          ],
          const SizedBox(height: 8),
          Text("Please don't add medicines or diagnoses — the coach gives wellness tips, not medical advice.",
              style: TextStyle(fontSize: 12, color: huxMuted)),
        ],
      ),
    );
  }
}
