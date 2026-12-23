/// Plans tab: a shelf of 8 big tiles (Walking, Yoga, Gym, Home workouts,
/// Running, Mind, Recovery, Journeys). Each opens named programmes with
/// one line of why. Food, habits and life modes, then nudges, sit below.
library;

import 'package:material_ui/material_ui.dart';
import '../../theme/hux_fonts.dart';

import '../../core/plans/plan_shelf.dart';
import '../../core/profile/feature_catalog.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_3d.dart';
import '../../widgets/hux/hux_kit.dart';
import '../plans/shelf_screen.dart';

class PlansHub extends StatelessWidget {
  final void Function(FeatureId id) onOpenFeature;
  final VoidCallback onOpenModes;
  final VoidCallback? onSeeAll;

  /// Guided multi-day programs (sleep, food, movement); null hides it.
  final VoidCallback? onOpenJourneys;

  /// Opens one guided plan by id; null falls back to the plan list.
  final Future<void> Function(String planId)? onOpenPlan;

  /// Recovery check-ins (needs Health Records); null hides them.
  final Future<void> Function()? onOpenRecovery;

  /// Face check needs an iPhone with Face ID.
  final bool faceCheck;

  /// Opens a gym split; null shows Gym as "Coming soon".
  final Future<void> Function(String splitId)? onOpenGym;

  /// Circles (needs the HUX server); null hides the row.
  final VoidCallback? onOpenCircles;

  /// Mind tools: 'breathing' or 'wisdom'.
  final Future<void> Function(String id)? onOpenMind;

  /// Camera reps: 'squat', 'pushUp', 'lunge', 'plank'.
  final Future<void> Function(String exercise)? onOpenReps;

  const PlansHub({
    super.key,
    required this.onOpenFeature,
    required this.onOpenModes,
    this.onSeeAll,
    this.onOpenJourneys,
    this.onOpenPlan,
    this.onOpenRecovery,
    this.faceCheck = false,
    this.onOpenGym,
    this.onOpenCircles,
    this.onOpenMind,
    this.onOpenReps,
  });

  PlanShelf get _shelf => PlanShelf(faceCheck: faceCheck, recovery: onOpenRecovery != null, gym: onOpenGym != null);

  static (Hux3D, Color) look(ShelfTile t) => switch (t) {
        ShelfTile.walking => (Hux3D.shoe, HuxColors.ringSteps),
        ShelfTile.yoga => (Hux3D.leaf, HuxColors.ringFood),
        ShelfTile.gym => (Hux3D.dumbbell, HuxColors.ringHeart),
        ShelfTile.homeWorkouts => (Hux3D.person, HuxColors.accentPurple),
        ShelfTile.running => (Hux3D.medal, HuxColors.ringCharge),
        ShelfTile.mind => (Hux3D.diya, HuxColors.ringHabit),
        ShelfTile.recovery => (Hux3D.heart, HuxColors.ringSleep),
        ShelfTile.journeys => (Hux3D.moon, HuxColors.ringSleep),
      };

  Future<void> _open(ShelfEntry e) async {
    switch (e.target) {
      case PlanTarget(:final planId):
        final open = onOpenPlan;
        if (open != null) {
          await open(planId);
        } else {
          onOpenFeature(FeatureId.beginnerWalkPlan);
        }
      case FeatureTarget(:final id):
        onOpenFeature(id);
      case GymTarget(:final splitId):
        await onOpenGym?.call(splitId);
      case JourneysTarget():
        onOpenJourneys?.call();
      case RecoveryTarget():
        await onOpenRecovery?.call();
      case MindTarget(:final id):
        await onOpenMind?.call(id);
      case RepsTarget(:final exercise):
        await onOpenReps?.call(exercise);
    }
  }

  void _openTile(BuildContext context, ShelfTile tile) {
    if (tile == ShelfTile.journeys && onOpenJourneys != null) {
      onOpenJourneys!();
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ShelfScreen(tile: tile, entries: _shelf.entries(tile), onOpen: _open),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final shelf = _shelf;
    final tiles = [
      for (final t in ShelfTile.values)
        if ((t != ShelfTile.journeys || onOpenJourneys != null) &&
            // Recovery has nothing to show without Health Records.
            (t != ShelfTile.recovery || shelf.entries(t).isNotEmpty))
          t,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxGlass.navClearance),
      children: [
        Text('Plans', style: huxSora(textStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: huxInk))),
        const SizedBox(height: 16),
        for (var i = 0; i < tiles.length; i += 2) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _ShelfTileCard(tiles[i], shelf.countLabel(tiles[i]), shelf.comingSoon(tiles[i]),
                  () => _openTile(context, tiles[i]))),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < tiles.length
                    ? _ShelfTileCard(tiles[i + 1], shelf.countLabel(tiles[i + 1]), shelf.comingSoon(tiles[i + 1]),
                        () => _openTile(context, tiles[i + 1]))
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        const HuxTileLabel('More'),
        const SizedBox(height: 10),
        HuxTile(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _NudgeRow('Food', 'Log a meal', () => onOpenFeature(FeatureId.proteinGap)),
              Divider(height: 1, indent: 16, endIndent: 16, color: HuxColors.hairline),
              _NudgeRow('Habits', 'Streaks', () => onOpenFeature(FeatureId.streaksMonthly)),
              Divider(height: 1, indent: 16, endIndent: 16, color: HuxColors.hairline),
              _NudgeRow('Life modes', 'Choose a mode', onOpenModes),
              if (onOpenCircles != null) ...[
                Divider(height: 1, indent: 16, endIndent: 16, color: HuxColors.hairline),
                _NudgeRow('Circles', 'Family & friends', onOpenCircles!),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        const HuxTileLabel('Nudges'),
        const SizedBox(height: 10),
        HuxTile(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _NudgeRow('After meals', 'Short walk', () => onOpenFeature(FeatureId.walkAfterMeal)),
              Divider(height: 1, indent: 16, endIndent: 16, color: HuxColors.hairline),
              _NudgeRow('Sit too long', 'Desk days', () => onOpenFeature(FeatureId.sitTooLong)),
              Divider(height: 1, indent: 16, endIndent: 16, color: HuxColors.hairline),
              _NudgeRow('Air & heat', 'Your city', () => onOpenFeature(FeatureId.airAndHeatAlerts)),
            ],
          ),
        ),
        if (onSeeAll != null) ...[
          const SizedBox(height: 12),
          Center(child: TextButton(onPressed: onSeeAll, child: const Text('All features'))),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _ShelfTileCard extends StatelessWidget {
  final ShelfTile tile;
  final String count;
  final bool soon;
  final VoidCallback onTap;

  const _ShelfTileCard(this.tile, this.count, this.soon, this.onTap);

  @override
  Widget build(BuildContext context) {
    final (object, color) = PlansHub.look(tile);
    return Semantics(
      button: true,
      label: '${tile.label}, $count',
      excludeSemantics: true,
      child: Material(
        color: Color.alphaBlend(color.withValues(alpha: soon ? 0.05 : 0.12), HuxColors.card),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Opacity(opacity: soon ? 0.45 : 1, child: Hux3DObject(object, color: color, size: 56)),
                const SizedBox(height: 10),
                Text(tile.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
                const SizedBox(height: 2),
                Text(count, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: huxMuted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NudgeRow extends StatelessWidget {
  final String title;
  final String detail;
  final VoidCallback onTap;

  const _NudgeRow(this.title, this.detail, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(
            children: [
              Expanded(child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk))),
              Text(detail, style: TextStyle(fontSize: 14, color: huxMuted)),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: huxMuted, size: 20),
            ],
          ),
        ),
      );
}
