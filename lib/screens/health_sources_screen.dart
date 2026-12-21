/// Data sources: what reached HUX from Apple Health / Health Connect,
/// from which app, and what HUX does when something is missing.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/oura/oura_auth.dart';
import '../core/oura/oura_sync.dart';
import '../core/whoop/whoop_auth.dart';
import '../core/whoop/whoop_sync.dart';
import '../core/ultrahuman/ultrahuman_auth.dart';
import '../core/ultrahuman/ultrahuman_sync.dart';
import '../core/ring/health_sources.dart';
import '../core/storage/health_store.dart';
import '../theme/hux_tokens.dart';
import '../widgets/hux/hux_3d.dart';
import '../widgets/hux/hux_kit.dart';

class HealthSourcesScreen extends StatefulWidget {
  final HealthStore store;

  /// Pull new data now (the normal sync); null hides the button.
  final Future<void> Function()? onSync;

  const HealthSourcesScreen({super.key, required this.store, this.onSync});

  @override
  State<HealthSourcesScreen> createState() => _HealthSourcesScreenState();
}

class _HealthSourcesScreenState extends State<HealthSourcesScreen> {
  HealthSourceReport? _r;
  bool _syncing = false;
  bool? _oura;
  bool _ouraBusy = false;
  OuraState? _ouraState;
  bool? _whoop;
  bool _whoopBusy = false;
  WhoopState? _whoopState;
  ({WhoopState state, DateTime at, int nights})? _whoopLast;
  bool? _uh;
  bool _uhBusy = false;
  ({UltrahumanState state, DateTime at, int nights})? _uhLast;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await HealthSourcesStore(widget.store).load();
    final oura = await OuraConnection.auth?.connected;
    final status = await OuraStatus.load(widget.store);
    final whoop = await WhoopConnection.auth?.connected;
    final whoopStatus = await WhoopStatus.load(widget.store);
    final uh = await UltrahumanConnection.auth?.connected;
    final uhStatus = await UltrahumanStatus.load(widget.store);
    if (mounted) {
      setState(() {
        _r = r;
        _oura = oura;
        _ouraState = status?.state;
        _whoop = whoop;
        _whoopState = whoopStatus?.state;
        _whoopLast = whoopStatus;
        _uh = uh;
        _uhLast = uhStatus;
      });
    }
  }

  Future<void> _connectOura() async {
    final auth = OuraConnection.auth;
    if (auth == null || _ouraBusy) return;
    setState(() => _ouraBusy = true);
    try {
      await auth.connect();
      if (widget.onSync != null) await widget.onSync!();
    } on OuraConnectException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {}
    if (mounted) setState(() => _ouraBusy = false);
    await _load();
  }

  Future<void> _disconnectOura() async {
    await OuraConnection.auth?.disconnect();
    await OuraStatus.clear(widget.store);
    await _load();
  }

  Future<void> _connectWhoop() async {
    final auth = WhoopConnection.auth;
    if (auth == null || _whoopBusy) return;
    setState(() => _whoopBusy = true);
    try {
      await auth.connect();
      if (widget.onSync != null) await widget.onSync!();
    } on WhoopConnectException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {}
    if (mounted) setState(() => _whoopBusy = false);
    await _load();
  }

  Future<void> _disconnectWhoop() async {
    await WhoopConnection.auth?.disconnect();
    await WhoopStatus.clear(widget.store);
    await _load();
  }

  Future<void> _connectUltrahuman() async {
    final auth = UltrahumanConnection.auth;
    if (auth == null || _uhBusy) return;
    setState(() => _uhBusy = true);
    try {
      await auth.connect();
      if (widget.onSync != null) await widget.onSync!();
    } on UltrahumanConnectException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {}
    if (mounted) setState(() => _uhBusy = false);
    await _load();
  }

  Future<void> _disconnectUltrahuman() async {
    await UltrahumanConnection.auth?.disconnect();
    await UltrahumanStatus.clear(widget.store);
    await _load();
  }

  Future<void> _sync() async {
    if (_syncing || widget.onSync == null) return;
    setState(() => _syncing = true);
    try {
      await widget.onSync!();
    } catch (_) {}
    await _load();
    if (mounted) setState(() => _syncing = false);
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final app = Platform.isIOS ? 'Apple Health' : 'Health Connect';
    return Scaffold(
      appBar: AppBar(title: const Text('Data sources')),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
              children: [
                Text(
                  'What your apps send to $app, and so to HUX. A band or ring only shows here if its own app '
                  'WRITES that data to $app.',
                  style: TextStyle(fontSize: 14, height: 1.4, color: huxMuted),
                ),
                const SizedBox(height: 12),
                if (r.checkedAt == null)
                  const HuxTile(child: Text('Nothing checked yet — sync once and this fills in.'))
                else
                  for (final k in HealthKind.values) ...[
                    _Row(kind: k, s: r.of(k), ago: r.of(k).last == null ? null : _ago(r.of(k).last!)),
                    const SizedBox(height: 8),
                  ],
                if (widget.onSync != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _syncing ? null : _sync,
                    icon: _syncing
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded),
                    label: Text(_syncing ? 'Checking…' : 'Check again'),
                  ),
                ],
                if (OuraConnection.auth != null) ...[
                  const SizedBox(height: 16),
                  HuxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HuxTileLabel('Oura ring'),
                        const SizedBox(height: 6),
                        Text(
                          _oura == true
                              ? 'Connected. HUX reads your nightly HRV, heart rate and breathing straight from Oura.'
                              : 'Oura keeps HRV out of Apple Health. Connect your Oura account so HUX can use it. '
                                  'Needs an active Oura membership.',
                          style: TextStyle(fontSize: 14, height: 1.4, color: huxInk),
                        ),
                        if (_ouraState case final st?
                            when OuraStatus.message(st) != null && (_oura == true || st == OuraState.reconnect)) ...[
                          const SizedBox(height: 6),
                          Text(OuraStatus.message(st)!,
                              style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: huxInk)),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          'Your Oura sign-in stays on this phone; HUX\'s servers never see your Oura data.',
                          style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                        ),
                        const SizedBox(height: 8),
                        if (_oura == true)
                          TextButton(onPressed: _disconnectOura, child: const Text('Disconnect Oura'))
                        else
                          FilledButton(
                            onPressed: _ouraBusy ? null : _connectOura,
                            child: Text(_ouraBusy ? 'Connecting…' : 'Connect Oura'),
                          ),
                      ],
                    ),
                  ),
                ],
                if (WhoopConnection.auth != null) ...[
                  const SizedBox(height: 16),
                  HuxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HuxTileLabel('WHOOP'),
                        const SizedBox(height: 6),
                        Text(
                          _whoop == true
                              ? 'Connected. HUX reads your nightly HRV, breathing and skin temperature from WHOOP.'
                              : 'WHOOP keeps most of its night data to itself. Connect your WHOOP account so '
                                  'HUX can use your HRV.',
                          style: TextStyle(fontSize: 14, height: 1.4, color: huxInk),
                        ),
                        if (_whoopLast case final last? when _whoop == true && last.state == WhoopState.ok) ...[
                          const SizedBox(height: 6),
                          Text(WhoopStatus.lastRead(last.at, last.nights, DateTime.now()),
                              style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: huxInk)),
                        ],
                        if (_whoopState case final st?
                            when WhoopStatus.message(st) != null && (_whoop == true || st == WhoopState.reconnect)) ...[
                          const SizedBox(height: 6),
                          Text(WhoopStatus.message(st)!,
                              style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: huxInk)),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          'Your WHOOP sign-in stays on this phone; HUX\'s servers never see your WHOOP data.',
                          style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                        ),
                        const SizedBox(height: 8),
                        if (_whoop == true)
                          TextButton(onPressed: _disconnectWhoop, child: const Text('Disconnect WHOOP'))
                        else
                          FilledButton(
                            onPressed: _whoopBusy ? null : _connectWhoop,
                            child: Text(_whoopBusy ? 'Connecting…' : 'Connect WHOOP'),
                          ),
                      ],
                    ),
                  ),
                ],
                if (UltrahumanConnection.auth != null) ...[
                  const SizedBox(height: 16),
                  HuxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HuxTileLabel('Ultrahuman'),
                        const SizedBox(height: 6),
                        Text(
                          _uh == true
                              ? 'Connected. HUX reads your nightly HRV, sleep stages and breathing from Ultrahuman.'
                              : 'Connect your Ultrahuman account so HUX can use your Ring AIR HRV and sleep stages.',
                          style: TextStyle(fontSize: 14, height: 1.4, color: huxInk),
                        ),
                        if (_uhLast case final last? when _uh == true && last.state == UltrahumanState.ok) ...[
                          const SizedBox(height: 6),
                          Text(UltrahumanStatus.lastRead(last.at, last.nights, DateTime.now()),
                              style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: huxInk)),
                        ],
                        if (_uhLast case final last?
                            when UltrahumanStatus.message(last.state) != null &&
                                (_uh == true || last.state == UltrahumanState.reconnect)) ...[
                          const SizedBox(height: 6),
                          Text(UltrahumanStatus.message(last.state)!,
                              style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: huxInk)),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          'Your Ultrahuman sign-in stays on this phone; HUX\'s servers never see your Ultrahuman data.',
                          style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                        ),
                        const SizedBox(height: 8),
                        if (_uh == true)
                          TextButton(onPressed: _disconnectUltrahuman, child: const Text('Disconnect Ultrahuman'))
                        else
                          FilledButton(
                            onPressed: _uhBusy ? null : _connectUltrahuman,
                            child: Text(_uhBusy ? 'Connecting…' : 'Connect Ultrahuman'),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                HuxTile(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const HuxTileLabel('Missing something?'),
                      const SizedBox(height: 6),
                      Text(
                        Platform.isIOS
                            ? '1. In your band\'s app, turn on Apple Health sync.\n'
                                '2. Health app → your picture → Apps → that app → check what it may WRITE.\n'
                                '3. Health → Apps → HUX → allow it to READ everything.'
                            : '1. In your band\'s app, turn on Health Connect sync.\n'
                                '2. Settings → Health Connect → App permissions → that app → allow WRITE.\n'
                                '3. Same place → HUX → Allow all.',
                        style: TextStyle(fontSize: 14, height: 1.5, color: huxInk),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Some apps only send steps (no sleep or heart rate) — that\'s the app\'s choice, not a HUX setting. '
                        'HUX then uses your morning check-in for sleep.',
                        style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _Row extends StatelessWidget {
  final HealthKind kind;
  final KindSources s;
  final String? ago;

  const _Row({required this.kind, required this.s, this.ago});

  static Hux3D _object(HealthKind k) => switch (k) {
        HealthKind.sleep => Hux3D.moon,
        HealthKind.heartRate => Hux3D.heart,
        HealthKind.hrv => Hux3D.chart,
        HealthKind.spo2 => Hux3D.drop,
        HealthKind.breathing => Hux3D.bubble,
        HealthKind.steps => Hux3D.steps,
        HealthKind.activeEnergy => Hux3D.flame,
        HealthKind.distance => Hux3D.shoe,
      };

  @override
  Widget build(BuildContext context) {
    final ok = s.received;
    return HuxTile(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      semanticLabel: '${kind.label}: ${ok ? 'from ${s.sources.join(', ')}' : 'not received'}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: ok ? 1 : 0.45,
              child: Hux3DObject(_object(kind), color: ok ? HuxColors.ringFood : huxMuted, size: 36, animate: false),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(kind.label,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: huxInk)),
                      ),
                      Icon(ok ? Icons.check_circle_rounded : Icons.cancel_outlined,
                          size: 20, color: ok ? HuxColors.ringFood : huxMuted),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ok ? 'From ${s.sources.take(3).join(', ')}${ago == null ? '' : ' · last data $ago'}' : 'Not received — no app sends this',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ok ? huxInk : huxMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(kind.usedFor, style: TextStyle(fontSize: 13, height: 1.3, color: huxMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
