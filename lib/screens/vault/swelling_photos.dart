/// Swelling photos: a "ghost" of last week's photo over the camera to line
/// up the same view, and a week-1 vs now comparison. Photos stay on the
/// phone, encrypted in the Vault; EXIF (incl. location) is stripped.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../core/vault/doc_scanner.dart' show shrinkPage;
import '../../core/vault/recovery.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_tokens.dart';
import 'vault_widgets.dart';

/// Takes one photo with last time's photo faded on top. Pops the JPEG
/// bytes, or null.
class GhostCameraScreen extends StatefulWidget {
  final VaultService vault;
  final String title;
  final String? ghostId;

  const GhostCameraScreen({super.key, required this.vault, required this.title, this.ghostId});

  @override
  State<GhostCameraScreen> createState() => _GhostCameraScreenState();
}

class _GhostCameraScreenState extends State<GhostCameraScreen> {
  CameraController? _c;
  Uint8List? _ghost;
  double _fade = 0.4;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _start();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    _c?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (widget.ghostId case final id?) {
      final g = await widget.vault.page(id);
      if (mounted) setState(() => _ghost = g);
    }
    List<CameraDescription> cams;
    try {
      cams = await availableCameras();
    } catch (_) {
      cams = const [];
    }
    if (cams.isEmpty) {
      if (mounted) setState(() => _error = 'No camera found on this phone.');
      return;
    }
    final desc = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
    final c = CameraController(desc, ResolutionPreset.high, enableAudio: false);
    try {
      await c.initialize();
    } on CameraException catch (e) {
      await c.dispose();
      if (mounted) {
        setState(() => _error = e.code.startsWith('CameraAccessDenied')
            ? 'HUX needs camera access for this. You can allow it in Settings.'
            : "The camera couldn't start.");
      }
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() => _c = c);
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await c.takePicture();
      final raw = await file.readAsBytes();
      try {
        await File(file.path).delete();
      } catch (_) {}
      final jpeg = await compute(shrinkPage, raw);
      if (mounted) Navigator.of(context).pop(jpeg);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = "Couldn't take the photo. Try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ghost = _ghost;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.title), backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: c == null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: _error == null
                          ? const CircularProgressIndicator()
                          : Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                    )
                  : AspectRatio(
                      aspectRatio: 1 / c.value.aspectRatio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CameraPreview(c),
                          if (ghost != null)
                            IgnorePointer(child: Opacity(opacity: _fade, child: Image.memory(ghost, fit: BoxFit.cover))),
                        ],
                      ),
                    ),
            ),
          ),
          Container(
            color: Colors.black,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ghost == null
                        ? 'Same distance and angle each week: phone about an arm\'s length away, limb fully in view, plain background.'
                        : 'Line the limb up with last week\'s faded photo, then take it.',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  if (ghost != null)
                    Row(
                      children: [
                        const Text('Last week', style: TextStyle(color: Colors.white70)),
                        Expanded(
                          child: Slider(value: _fade, max: 0.8, onChanged: (v) => setState(() => _fade = v)),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 52,
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: c == null || _busy ? null : _shoot,
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: Text(_busy ? 'Saving…' : 'Take photo'),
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

/// Week 1 and the latest photo: blend slider, or side by side.
class PhotoCompareScreen extends StatefulWidget {
  final VaultService vault;
  final RecoverySeries series;

  const PhotoCompareScreen({super.key, required this.vault, required this.series});

  @override
  State<PhotoCompareScreen> createState() => _PhotoCompareScreenState();
}

class _PhotoCompareScreenState extends State<PhotoCompareScreen> {
  Uint8List? _first, _last;
  double _mix = 0.5;
  bool _sideBySide = false;

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _load();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    super.dispose();
  }

  Future<void> _load() async {
    final pair = widget.series.photoPair;
    if (pair == null) return;
    final a = await widget.vault.page(pair.$1.photoId!);
    final b = await widget.vault.page(pair.$2.photoId!);
    if (mounted) {
      setState(() {
        _first = a;
        _last = b;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pair = widget.series.photoPair;
    final a = _first, b = _last;
    Widget caption(RecoveryEntry e, String when) => Text(
          '$when · ${vaultDate(e.at)} · ${e.valueLabel}',
          style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.series.label),
        actions: [
          IconButton(
            tooltip: _sideBySide ? 'Blend' : 'Side by side',
            icon: Icon(_sideBySide ? Icons.layers_rounded : Icons.view_column_rounded),
            onPressed: () => setState(() => _sideBySide = !_sideBySide),
          ),
        ],
      ),
      body: pair == null
          ? const Center(child: Text('Take photos on two check-ins to compare.'))
          : a == null || b == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(HuxSpacing.lg),
                  children: [
                    if (_sideBySide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Column(children: [Image.memory(a), const SizedBox(height: 6), caption(pair.$1, 'Week 1')])),
                          const SizedBox(width: 8),
                          Expanded(child: Column(children: [Image.memory(b), const SizedBox(height: 6), caption(pair.$2, 'Latest')])),
                        ],
                      )
                    else ...[
                      Stack(
                        children: [
                          Image.memory(a),
                          Positioned.fill(child: Opacity(opacity: _mix, child: Image.memory(b, fit: BoxFit.cover))),
                        ],
                      ),
                      Row(
                        children: [
                          const Text('Week 1'),
                          Expanded(child: Slider(value: _mix, onChanged: (v) => setState(() => _mix = v))),
                          const Text('Latest'),
                        ],
                      ),
                      caption(pair.$1, 'Week 1'),
                      caption(pair.$2, 'Latest'),
                    ],
                    const SizedBox(height: HuxSpacing.md),
                    Text(
                      'Photos help you see the change; the tape numbers are the measure. '
                      'Light and angle can make a limb look bigger or smaller.',
                      style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
                    ),
                  ],
                ),
    );
  }
}
