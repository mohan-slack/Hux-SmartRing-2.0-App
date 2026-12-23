/// Swelling check-ins: tape-measure girth (both sides), and face swelling
/// in 3D with the iPhone's Face ID depth camera.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/vault/face3d.dart';
import '../../core/vault/recovery.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import 'swelling_photos.dart';
import 'vault_widgets.dart';

/// The native depth-camera capture (AppDelegate.swift, Face3DChannel).
class Face3D {
  const Face3D._();
  static const _channel = MethodChannel('hux/face3d');

  static Future<bool> supported() async {
    if (!Platform.isIOS) return false;
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Null when cancelled.
  static Future<FaceScan3D?> capture() async => _floats(await _channel.invokeMethod<Object?>('capture'))
      .then((v) => v == null ? null : FaceScan3D(v));

  /// Two back-to-back halves of one capture (Face check's repeat check).
  /// Null when cancelled.
  static Future<(FaceScan3D, FaceScan3D)?> captureHalves() async {
    final v = await _floats(await _channel.invokeMethod<Object?>('capture', {'split': true}));
    if (v == null || v.length < 6 || v.length.isOdd) return null;
    final mid = v.length ~/ 2;
    if (mid % 3 != 0) return null;
    return (FaceScan3D(v.sublist(0, mid)), FaceScan3D(v.sublist(mid)));
  }

  static Future<List<double>?> _floats(Object? raw) async {
    if (raw is Float32List) return [for (final v in raw) v.toDouble()];
    if (raw is Uint8List) {
      final f = raw.buffer.asFloat32List(raw.offsetInBytes, raw.lengthInBytes ~/ 4);
      return [for (final v in f) v.toDouble()];
    }
    return null;
  }
}

Future<RecoverySeries?> _series(VaultService v, RecoveryKind k, BodySide? side) async {
  try {
    for (final s in (await v.load()).recoverySeries) {
      if (s.kind == k && s.side == side) return s;
    }
  } catch (_) {}
  return null;
}

String _compare(RecoverySeries? before, RecoveryEntry now) {
  if (before == null) return 'This becomes your week 1.';
  return RecoverySeries(now.kind, now.side, [...before.entries, now]).changeLabel;
}

// ---- tape measure -----------------------------------------------------------

class TapeMeasureScreen extends StatefulWidget {
  final VaultService vault;
  final RecoveryKind kind;
  final DateTime Function()? now;

  const TapeMeasureScreen({super.key, required this.vault, required this.kind, this.now});

  @override
  State<TapeMeasureScreen> createState() => _TapeMeasureScreenState();
}

class _TapeMeasureScreenState extends State<TapeMeasureScreen> {
  final _left = TextEditingController();
  final _right = TextEditingController();
  RecoverySeries? _beforeLeft, _beforeRight;
  final _photos = <BodySide, Uint8List>{};
  bool _saving = false;

  Future<void> _photo(BodySide side) async {
    final before = side == BodySide.left ? _beforeLeft : _beforeRight;
    final jpeg = await Navigator.of(context).push<Uint8List>(MaterialPageRoute(
      builder: (_) => GhostCameraScreen(
        vault: widget.vault,
        title: '${side.label} ${widget.kind.label.toLowerCase()}',
        ghostId: before?.lastPhotoId,
      ),
    ));
    if (jpeg != null && mounted) setState(() => _photos[side] = jpeg);
  }

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    () async {
      final l = await _series(widget.vault, widget.kind, BodySide.left);
      final r = await _series(widget.vault, widget.kind, BodySide.right);
      if (mounted) {
        setState(() {
          _beforeLeft = l;
          _beforeRight = r;
        });
      }
    }();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    _left.dispose();
    _right.dispose();
    super.dispose();
  }

  double? _cm(TextEditingController c) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    return v != null && v >= 5 && v <= 120 ? v : null;
  }

  Future<void> _save() async {
    final at = (widget.now ?? DateTime.now)();
    final entries = [
      if (_cm(_left) case final l?) RecoveryEntry(kind: widget.kind, side: BodySide.left, value: l, at: at),
      if (_cm(_right) case final r?) RecoveryEntry(kind: widget.kind, side: BodySide.right, value: r, at: at),
    ];
    if (entries.isEmpty) return;
    setState(() => _saving = true);
    final withPhotos = [
      for (final e in entries)
        if (_photos[e.side] case final jpeg?) e.withPhoto(await widget.vault.savePhoto(jpeg)) else e,
    ];
    await widget.vault.addRecovery(withPhotos);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final k = widget.kind;
    final l = _cm(_left), r = _cm(_right);
    final at = (widget.now ?? DateTime.now)();
    Widget field(String label, TextEditingController c, RecoverySeries? before) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '$label (cm)',
              helperText: before == null ? 'First time: this becomes week 1' : 'Week 1: ${before.baseline.valueLabel}',
            ),
            onChanged: (_) => setState(() {}),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(k.label)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          HuxHeroCard(
            icon: Icons.straighten_rounded,
            color: vaultColor,
            eyebrow: 'Tape measure',
            title: 'Measure both sides',
            subtitle: k.how,
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tips for the same number each week', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final tip in const [
                  'Use a soft tailor\'s tape, snug but not pressing in.',
                  'Same time of day each week — swelling changes through the day.',
                  'Measure the other side too: it is your best "normal".',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $tip', style: text.bodyMedium),
                  ),
              ],
            ),
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            child: Column(
              children: [
                field('Left', _left, _beforeLeft),
                field('Right', _right, _beforeRight),
                if (l != null && r != null)
                  Text(
                    'Left is ${k.formatChange(l - r)} compared with right.',
                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                if (l != null)
                  Text('Left: ${_compare(_beforeLeft, RecoveryEntry(kind: k, side: BodySide.left, value: l, at: at))}',
                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                if (r != null)
                  Text('Right: ${_compare(_beforeRight, RecoveryEntry(kind: k, side: BodySide.right, value: r, at: at))}',
                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
              ],
            ),
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Photos (optional)', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'Next week, last photo shows faded over the camera so you can match the view. '
                  'Kept encrypted on this phone only.',
                  style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final side in [BodySide.left, BodySide.right]) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving ? null : () => _photo(side),
                          icon: Icon(_photos.containsKey(side) ? Icons.check_circle_rounded : Icons.add_a_photo_rounded),
                          label: Text(_photos.containsKey(side) ? '${side.label} ✓' : side.label),
                        ),
                      ),
                      if (side == BodySide.left) const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: HuxSpacing.lg),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _saving || (l == null && r == null) ? null : _save,
              child: const Text('Save check-in'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Changes under half a centimetre are within tape-measuring noise. '
            'Swelling that grows, is hot, red or very painful needs a doctor.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}

// ---- face 3D ----------------------------------------------------------------

class FaceSwellingScreen extends StatefulWidget {
  final VaultService vault;
  final DateTime Function()? now;

  const FaceSwellingScreen({super.key, required this.vault, this.now});

  @override
  State<FaceSwellingScreen> createState() => _FaceSwellingScreenState();
}

class _FaceSwellingScreenState extends State<FaceSwellingScreen> {
  List<RecoveryEntry>? _results;
  final Map<String, RecoverySeries?> _before = {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final scan = await Face3D.capture();
      if (!mounted) return;
      if (scan == null) {
        setState(() => _busy = false);
        return;
      }
      final at = (widget.now ?? DateTime.now)();
      final l = scan.cheek(left: true), r = scan.cheek(left: false), n = scan.noseOffset;
      final results = [
        if (l != null) RecoveryEntry(kind: RecoveryKind.cheekSwelling, side: BodySide.left, value: l, at: at),
        if (r != null) RecoveryEntry(kind: RecoveryKind.cheekSwelling, side: BodySide.right, value: r, at: at),
        if (n != null) RecoveryEntry(kind: RecoveryKind.noseOffset, value: n, at: at),
      ];
      for (final e in results) {
        _before['${e.kind.name}|${e.side?.name}'] = await _series(widget.vault, e.kind, e.side);
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _results = results;
        if (results.isEmpty) _error = "Couldn't measure this time. Try again in good light, face straight on.";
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
    final r = _results;
    if (r == null || r.isEmpty) return;
    await widget.vault.addRecovery(r);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final results = _results;
    return Scaffold(
      appBar: AppBar(title: const Text('Face swelling (3D)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          const HuxHeroCard(
            icon: Icons.face_retouching_natural_rounded,
            color: vaultColor,
            eyebrow: 'Face ID depth camera',
            title: 'Measure swelling in millimetres',
            subtitle: 'A 3-second scan with the front depth camera. The same scan each week shows swelling going down.',
          ),
          const SizedBox(height: HuxSpacing.md),
          if (results != null && results.isNotEmpty)
            HuxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final e in results) ...[
                    Text(e.label, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(e.valueLabel, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Text(_compare(_before['${e.kind.name}|${e.side?.name}'], e),
                        style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    'Cheek fullness is how far each cheek stands forward compared with your forehead; '
                    'it grows with swelling. Compare with week 1 and with the other cheek.',
                    style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
                  ),
                ],
              ),
            ),
          if (_error != null) Text(_error!, style: text.bodyMedium?.copyWith(color: HuxColors.rundown)),
          const SizedBox(height: HuxSpacing.lg),
          SizedBox(
            height: 52,
            child: results != null && results.isNotEmpty
                ? FilledButton(onPressed: _save, child: const Text('Save check-in'))
                : FilledButton.icon(
                    onPressed: _busy ? null : _scan,
                    icon: const Icon(Icons.center_focus_strong_rounded),
                    label: Text(_busy ? 'Scanning…' : 'Start 3-second scan'),
                  ),
          ),
          if (results != null && results.isNotEmpty)
            TextButton(onPressed: _busy ? null : _scan, child: const Text('Scan again')),
          const SizedBox(height: 12),
          Text(
            'An estimate from the phone\'s face model, best for comparing week to week on the same phone. '
            'Nothing is recorded or sent: only these numbers are kept, encrypted.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}
