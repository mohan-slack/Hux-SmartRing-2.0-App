/// Save and restore a password-locked copy of the Health Vault, so a lost
/// or new phone doesn't lose every record (core/vault/vault_backup.dart).
library;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/vault/vault_backup.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_tokens.dart';

class VaultBackupScreen extends StatefulWidget {
  final VaultService vault;
  final DateTime Function()? now;

  /// Tests pass a fast count; the app uses [VaultBackup.defaultIterations].
  final int iterations;

  const VaultBackupScreen({
    super.key,
    required this.vault,
    this.now,
    this.iterations = VaultBackup.defaultIterations,
  });

  @override
  State<VaultBackupScreen> createState() => _VaultBackupScreenState();
}

class _VaultBackupScreenState extends State<VaultBackupScreen> {
  DateTime? _last;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  Future<void> _loadLast() async {
    final last = await widget.vault.lastBackup();
    if (mounted) setState(() => _last = last);
  }

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Rect? _shareOrigin() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 1, height: 1);
  }

  Future<void> _save() async {
    final password = await _askPassword(confirm: true);
    if (password == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await widget.vault.makeBackup(password, iterations: widget.iterations);
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/octet-stream', name: VaultBackup.fileName((widget.now ?? DateTime.now)()))],
        subject: 'HUX records backup',
        sharePositionOrigin: _shareOrigin(),
      ));
      await _loadLast();
      _say('Backup made. Keep the file and the password somewhere safe.');
    } on VaultBackupException catch (e) {
      _say(e.message);
    } catch (_) {
      _say("Couldn't make the backup. Try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!VaultBackup.looksLikeBackup(bytes)) {
      _say("That file isn't a HUX records backup.");
      return;
    }
    final password = await _askPassword(confirm: false);
    if (password == null) return;
    setState(() => _busy = true);
    try {
      final backup = await widget.vault.readBackup(bytes, password);
      if (!mounted) return;
      setState(() => _busy = false);
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Restore this backup?'),
          content: Text(
            'Backup from ${_day(backup.made)} with ${backup.recordCount} '
            '${backup.recordCount == 1 ? 'record' : 'records'}. '
            'It replaces the records on this phone.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Restore')),
          ],
        ),
      );
      if (ok != true) return;
      setState(() => _busy = true);
      final n = await widget.vault.restoreBackup(backup);
      _say('Restored $n ${n == 1 ? 'record' : 'records'}.');
      if (mounted) Navigator.of(context).pop(true);
    } on VaultBackupException catch (e) {
      _say(e.message);
    } catch (_) {
      _say("Couldn't restore that backup.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPassword({required bool confirm}) => showDialog<String>(
        context: context,
        builder: (_) => _PasswordDialog(confirm: confirm),
      );

  static String _day(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = _last;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup')),
      body: ListView(
        padding: const EdgeInsets.all(HuxSpacing.lg),
        children: [
          Text('Your records live only on this phone.', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            "If the phone is lost or replaced, they're gone unless you keep a backup. "
            'A backup is one file locked with a password you choose. Save it to Files, '
            'iCloud Drive, Google Drive or a chat with yourself. HUX never sees the password, '
            "so it can't be reset: write it down.",
            style: TextStyle(color: HuxColors.mutedText, height: 1.4),
          ),
          const SizedBox(height: HuxSpacing.lg),
          Text(
            last == null ? 'No backup yet' : 'Last backup: ${_day(last)}',
            style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: HuxSpacing.md),
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.lock_rounded),
            label: const Text('Save a backup'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Restore from a backup'),
          ),
          if (_busy) ...[
            const SizedBox(height: HuxSpacing.lg),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  final bool confirm;

  const _PasswordDialog({required this.confirm});

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _submit() {
    final a = _a.text;
    if (widget.confirm && a.length < VaultBackup.minPasswordLength) {
      setState(() => _error = 'At least ${VaultBackup.minPasswordLength} characters.');
      return;
    }
    if (widget.confirm && a != _b.text) {
      setState(() => _error = "The passwords don't match.");
      return;
    }
    if (a.isEmpty) return;
    Navigator.pop(context, a);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.confirm ? 'Choose a backup password' : 'Backup password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('backup-password'),
            controller: _a,
            obscureText: true,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Password'),
            onSubmitted: (_) => widget.confirm ? null : _submit(),
          ),
          if (widget.confirm)
            TextField(
              key: const Key('backup-password-again'),
              controller: _b,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Same password again'),
              onSubmitted: (_) => _submit(),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: HuxColors.rundown)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.confirm ? 'Make backup' : 'Open')),
      ],
    );
  }
}
