/// One icon + colour per guided plan, shared by the list, detail and
/// session player so a plan looks the same everywhere.
library;

import 'package:material_ui/material_ui.dart';

import '../../theme/hux_tokens.dart';

IconData planIcon(String id) => switch (id) {
      'first_steps' => Icons.directions_walk_rounded,
      'brisk_100' => Icons.speed_rounded,
      'interval_walk' => Icons.swap_horiz_rounded,
      'zero_to_5k' => Icons.directions_run_rounded,
      'five_to_10k' => Icons.directions_run_rounded,
      'stair_snacks' => Icons.stairs_rounded,
      'steady_strong_60' => Icons.accessibility_new_rounded,
      'morning_sun_walk' => Icons.wb_sunny_rounded,
      'morning_yoga_15' => Icons.self_improvement_rounded,
      'surya_namaskar' => Icons.wb_twilight_rounded,
      'desk_yoga_10' => Icons.chair_alt_rounded,
      'wind_down_10' => Icons.bedtime_rounded,
      _ => Icons.flag_rounded,
    };

Color planColor(String id) => switch (id) {
      'first_steps' => HuxColors.ringFood,
      'brisk_100' => HuxColors.ringSteps,
      'interval_walk' => HuxColors.ringSleep,
      'zero_to_5k' => HuxColors.ringCharge,
      'five_to_10k' => HuxColors.ringCharge,
      'stair_snacks' => HuxColors.ringHeart,
      'steady_strong_60' => HuxColors.accentPurple,
      'morning_sun_walk' => HuxColors.ringSteps,
      'morning_yoga_15' => HuxColors.ringFood,
      'surya_namaskar' => HuxColors.ringCharge,
      'desk_yoga_10' => HuxColors.accentPurple,
      'wind_down_10' => HuxColors.ringSleep,
      _ => HuxColors.accentPink,
    };
