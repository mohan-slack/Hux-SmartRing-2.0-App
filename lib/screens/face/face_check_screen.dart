/// Face check: a weekly 3-second Face ID depth scan that shows how the
/// face's shape changed, in millimetres (core/face/face_check.dart).
/// Scans are kept encrypted in Health Records on this phone.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/face/face_check.dart';
import '../../core/storage/health_store.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import '../vault/swelling_screens.dart' show Face3D;
import '../vault/vault_widgets.dart';
import 'face_zone_map.dart';

class FaceCheckScreen extends StatefulWidget {
  final VaultService vault;
  final HealthStore store;
  final DateTime Function()? now;

  /// Tests turn off the Face ID / PIN prompt and the device check.
  final bool useDeviceLock;
  final Future<bool> Function()? supported;

  const FaceCheckScreen({
    super.key,
    required this.vault,
    required this.store,
    this.now,
    this.useDeviceLock = true,
    this.supported,
  });

  @override
  State<FaceCheckScreen> createState() => _FaceCheckScreenState();
}

enum _Stage { loading, unsupported, locked, consent, ready }

class _FaceCheckScreenState extends State<FaceCheckScreen> {
  _Stage _stage = _Stage.loading;
  FaceCheckSeries _series = const FaceCheckSeries([]);
  FaceCheck? _result;
  bool _busy = false;
  String? _error;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _start();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    super.dispose();
  }

  Future<void> _start() async {
    final ok = await (widget.supported ?? Face3D.supported)();
    if (!ok) return _go(_Stage.unsupported);
    final consent = await widget.vault.consent();
    if (consent == null) return _go(_Stage.consent);
    if (consent.lock && widget.useDeviceLock && await VaultLock.available() && !await VaultLock.unlock()) {
      return _go(_Stage.locked);
    }
    await _reload();
    _go(_Stage.ready);
  }

  void _go(_Stage s) {
    if (mounted) setState(() => _stage = s);
  }

  Future<void> _reload() async {
    try {
      final data = await widget.vault.load();
      if (mounted) setState(() => _series = FaceCheckSeries(data.faceChecks));
    } on VaultLockedOut {
      _go(_Stage.locked);
    }
  }

  Future<void> _agree() async {
    await widget.vault.saveConsent(VaultConsent(at: _now()));
    await _reload();
    _go(_Stage.ready);
  }

  Future<bool> _sleptShort() async {
    try {
      final s = await widget.store.latestSleepSession();
      if (s == null) return false;
      final fresh = _now().difference(s.wakeTime.toLocal()) < const Duration(hours: 18);
      return fresh && s.totalSleep < const Duration(hours: 6);
    } catch (_) {
      return false;
    }
  }

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final halves = await Face3D.captureHalves();
      if (!mounted) return;
      if (halves == null) {
        setState(() => _busy = false);
        return;
      }
      final check = FaceCheck.fromHalves(halves.$1, halves.$2, at: _now(), shortSleep: await _sleptShort());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = check;
        if (check == null) _error = "Couldn't measure this time. Try again in even light, face straight on.";
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = "The depth camera couldn't start.";
      });
    }
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null || r.quality == FaceQuality.retake) return;
    await widget.vault.addFaceCheck(r);
    await _reload();
    if (mounted) setState(() => _result = null);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved. HUX will remind you in 7 days, same time.')),
      );
    }
  }

  Future<void> _delete(FaceCheck c) async {
    await widget.vault.deleteFaceCheck(c.at);
    await _reload();
  }

  static String _day(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }

  static String _signed(double mm) => '${mm > 0 ? '+' : mm < 0 ? '−' : ''}${mm.abs().toStringAsFixed(1)} mm';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Face check')),
      body: switch (_stage) {
        _Stage.loading => const Center(child: CircularProgressIndicator()),
        _Stage.unsupported => _message(
            'Face check needs an iPhone with Face ID',
            'It uses the front depth camera to measure in millimetres. Phones without it '
                "can't measure precisely enough, so HUX doesn't guess from a photo.",
          ),
        _Stage.locked => _message("Couldn't unlock", 'Face check scans are kept in Health Records. Unlock to continue.'),
        _Stage.consent => _consent(),
        _Stage.ready => _ready(),
      },
    );
  }

  Widget _message(String title, String body) => ListView(
        padding: const EdgeInsets.all(HuxSpacing.lg),
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(color: HuxColors.mutedText, height: 1.4)),
        ],
      );

  Widget _consent() => ListView(
        padding: const EdgeInsets.all(HuxSpacing.lg),
        children: [
          const HuxHeroCard(
            icon: Icons.face_rounded,
            color: vaultColor,
            eyebrow: 'Face ID depth camera',
            title: 'See your face change in millimetres',
            subtitle: 'A 3-second scan each week shows your cheeks and jaw getting slimmer, '
                'often before the mirror does.',
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            child: Text(
              'How it works: the depth camera fits a face model, HUX keeps a few numbers in millimetres '
              '(cheek and jaw width, and how full each area of the face is) and throws the face shape away. '
              'Nothing is sent. '
              'The numbers are kept encrypted in Health Records on this phone, so this also turns on '
              'Health Records. This is a wellness measure, not a medical test, and not a beauty score.',
              style: TextStyle(color: HuxColors.mutedText, height: 1.4),
            ),
          ),
          const SizedBox(height: HuxSpacing.lg),
          FilledButton(onPressed: _agree, child: const Text('Turn on and continue')),
        ],
      );

  Widget _ready() {
    final text = Theme.of(context).textTheme;
    final r = _result;
    final last = _series.latest;
    final prev = last;
    return ListView(
      padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
      children: [
        HuxHeroCard(
          icon: Icons.face_rounded,
          color: vaultColor,
          eyebrow: last == null ? 'Week 1' : 'Last scan ${_day(last.at)}',
          title: 'Face check',
          subtitle: 'Same time, same light, relaxed face. Morning before breakfast works best.',
        ),
        const SizedBox(height: HuxSpacing.md),
        if (r != null)
          HuxCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_series.headline(r), style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                if (_series.sinceStart(r) case final since?) ...[
                  const SizedBox(height: 4),
                  Text(since, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 12),
                if (prev != null)
                  for (final c in FaceCheckSeries.changes(prev, r))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(child: Text(c.label)),
                          Text(_signed(c.deltaMm), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                if (_series.first case final week1?)
                  if (FaceCheckSeries.zoneChanges(week1, r) case final zones when zones.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Center(child: FaceZoneMap(changes: zones)),
                    const SizedBox(height: 8),
                  ],
                const SizedBox(height: 6),
                Text(FaceCheckSeries.qualityLine(r), style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                if (FaceCheckSeries.puffinessNote(r) case final note?) ...[
                  const SizedBox(height: 6),
                  Text(note, style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                ],
              ],
            ),
          ),
        if (_error != null) Text(_error!, style: text.bodyMedium?.copyWith(color: HuxColors.rundown)),
        const SizedBox(height: HuxSpacing.lg),
        SizedBox(
          height: 52,
          child: r != null && r.quality != FaceQuality.retake
              ? FilledButton(onPressed: _save, child: const Text('Save scan'))
              : FilledButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.center_focus_strong_rounded),
                  label: Text(_busy ? 'Scanning…' : (r == null ? 'Start 3-second scan' : 'Scan again')),
                ),
        ),
        if (r != null && r.quality != FaceQuality.retake)
          TextButton(onPressed: _busy ? null : _scan, child: const Text('Scan again')),
        if (r == null && _series.checks.length >= 2)
          if (FaceCheckSeries.zoneChanges(_series.first!, _series.latest!) case final zones when zones.isNotEmpty) ...[
            const SizedBox(height: HuxSpacing.lg),
            Center(child: FaceZoneMap(changes: zones)),
          ],
        if (_series.checks.isNotEmpty) ...[
          const SizedBox(height: HuxSpacing.lg),
          Text('Your scans', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final c in _series.checks.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_day(c.at)),
              subtitle: Text(
                'Cheeks ${c.metrics.cheekWidthMm.toStringAsFixed(1)} mm · Jaw ${c.metrics.jawWidthMm.toStringAsFixed(1)} mm',
              ),
              trailing: IconButton(
                tooltip: 'Delete this scan',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _delete(c),
              ),
            ),
        ],
        const SizedBox(height: 12),
        Text(
          "Measured by the phone's face model: best for comparing week to week on the same phone. "
          'A change under 1 mm is within measuring noise. Only a few numbers are kept, encrypted; '
          'nothing is recorded or sent.',
          style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
        ),
      ],
    );
  }
}
