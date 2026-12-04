/// Nothing is saved until every unsure line has been checked.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/health_store.dart';
import 'package:hux_app/core/vault/doc_reader.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:hux_app/screens/vault/vault_review_screen.dart';

/// Settings only; the review screen never touches readings.
class _SettingsStore implements HealthStore {
  final settings = <String, String>{};

  @override
  Future<String?> readSetting(String key) async => settings[key];

  @override
  Future<void> writeSetting(String key, String value) async {
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Save stays off until the amber line is checked', (tester) async {
    // A tall screen, so the whole review list is built and on screen.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = VaultService(_SettingsStore(), AesGcmVaultCipher.withKey(List<int>.filled(32, 1)), MemoryVaultFiles());
    final draft = VaultDraft(
      type: VaultDocType.prescription,
      title: 'Prescription',
      date: DateTime(2026, 11, 17),
      text: 'Dolo 650 1-0-1 x 3 days',
      medicines: [
        Medicine(
          name: 'Dolo 650',
          dose: const {DoseSlot.morning: 1, DoseSlot.night: 1},
          days: 3,
          start: DateTime(2026, 11, 17),
          needsCheck: true,
          rawLine: 'Dolo 650 1-0-1 x 3 days',
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: VaultReviewScreen(draft: draft, pages: const [], vault: vault)));
    await tester.pump();

    FilledButton save() => tester.widget<FilledButton>(
        find.ancestor(of: find.text('Save to records'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(save().onPressed, isNull);
    expect(find.textContaining('Check the 1 line'), findsOneWidget);

    await tester.tap(find.text('Looks right'));
    await tester.pump();
    expect(save().onPressed, isNotNull);
    expect(find.text('You checked this line'), findsOneWidget);
  });
}
