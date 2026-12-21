import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/warm_up.dart';
import 'package:hux_app/core/media/exercise_clips.dart';
import 'package:hux_app/core/storage/health_store.dart';
import 'package:hux_app/screens/gym/workout_settings_screen.dart';
import 'package:material_ui/material_ui.dart';

class _Settings implements HealthStore {
  final m = <String, String>{};
  @override
  Future<String?> readSetting(String key) async => m[key];
  @override
  Future<void> writeSetting(String key, String value) async => m[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('picking a trainer and turning switches off is remembered', (tester) async {
    final store = _Settings();
    await tester.pumpWidget(MaterialApp(home: WorkoutSettingsScreen(store: store, catalog: ClipCatalog.empty)));
    await tester.pumpAndSettle();

    expect(find.text('Man'), findsOneWidget);
    await tester.tap(find.text('Woman'));
    await tester.pumpAndSettle();
    expect(store.m[TrainerPrefs.key], 'woman');

    await tester.tap(find.text('Gym warm-up'));
    await tester.pumpAndSettle();
    expect(store.m[WarmUpPrefs.warmKey], 'off');

    await tester.tap(find.text('Stretch after runs'));
    await tester.pumpAndSettle();
    expect(store.m[WarmUpPrefs.runKey], 'off');
    expect(store.m[WarmUpPrefs.coolKey], isNull);
  });
}
