/// Plans shelf: 8 tiles, named programmes, one line of why each.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/plan_shelf.dart';
import 'package:hux_app/core/profile/feature_catalog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hux_app/screens/hubs/plans_hub.dart';

void main() {
  group('PlanShelf', () {
    const shelf = PlanShelf(faceCheck: true);

    test('eight tiles in the planned order', () {
      expect(ShelfTile.values.map((t) => t.label), [
        'Walking', 'Yoga', 'Gym', 'Home workouts', 'Running', 'Mind', 'Recovery', 'Journeys',
      ]);
    });

    test('Walking has the walk library, interval walk first', () {
      final walks = shelf.entries(ShelfTile.walking);
      expect(walks.first.name, 'Japanese Interval Walk');
      expect(walks.map((e) => e.id), containsAll(['after_meal_walk', 'daily_steps', 'brisk_100', 'morning_sun_walk']));
      expect(shelf.countLabel(ShelfTile.walking), '${walks.length} walks');
    });

    test('every plan target exists, and every entry has a why and a meta line', () {
      for (final tile in ShelfTile.values) {
        for (final e in shelf.entries(tile)) {
          expect(e.why, isNotEmpty, reason: e.id);
          expect(e.meta, isNotEmpty, reason: e.id);
          if (e.target case PlanTarget(:final planId)) expect(planById(planId), isNotNull, reason: planId);
        }
      }
    });

    test('why lines never promise ("will", "guaranteed", "cure")', () {
      for (final tile in ShelfTile.values) {
        for (final e in shelf.entries(tile)) {
          expect(e.why.toLowerCase(), isNot(matches(RegExp(r'\b(will|guarantee\w*|cures?)\b'))), reason: e.id);
        }
      }
    });

    test('Yoga has its 3 plans and camera Surya Namaskar; Gym has the 4 splits when wired', () {
      expect(shelf.comingSoon(ShelfTile.yoga), isFalse);
      expect(shelf.countLabel(ShelfTile.yoga), '4 programmes');
      expect(shelf.countLabel(ShelfTile.gym), '4 programmes');
      expect(const PlanShelf(gym: false).countLabel(ShelfTile.gym), 'Coming soon');
    });

    test('Face check only where Face ID exists; Recovery only with Health Records', () {
      expect(shelf.entries(ShelfTile.recovery).map((e) => e.id), ['recovery_checkins', 'face_check']);
      expect(const PlanShelf().entries(ShelfTile.recovery).map((e) => e.id), ['recovery_checkins']);
      expect(const PlanShelf(recovery: false).entries(ShelfTile.recovery), isEmpty);
    });

    test('feature targets point at real screens', () {
      final targets = [
        for (final e in shelf.entries(ShelfTile.walking))
          if (e.target case FeatureTarget(:final id)) id,
      ];
      expect(targets, [FeatureId.walkAfterMeal, FeatureId.nextStepTargets]);
    });
  });

  group('PlansHub', () {
    testWidgets('tiles open their shelf; a plan opens by id', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PlansHub(
            onOpenFeature: (_) {},
            onOpenModes: () {},
            onOpenJourneys: () {},
            onOpenPlan: (id) async => opened.add(id),
          ),
        ),
      ));
      expect(find.text('Walking'), findsOneWidget);
      // Yoga has plans now; only one tile is still "Coming soon".
      expect(find.text('Coming soon'), findsOneWidget);

      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
      expect(find.text('Zero to 5K'), findsOneWidget);
      await tester.tap(find.text('Zero to 5K'));
      await tester.pump();
      expect(opened, ['zero_to_5k']);
    });
  });
}
