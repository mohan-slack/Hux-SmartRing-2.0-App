/// "Why 72?" — everything the old Home said in paragraphs, as a sheet:
/// each signal against your usual, what helps today, body numbers, and
/// the full explanation folded away at the bottom.
library;

import '../../core/ring/health_sources.dart' show HealthKind;
import '../../core/ring/value_source.dart';
import 'package:material_ui/material_ui.dart';
import '../../theme/hux_fonts.dart';

import '../../core/home/home_insights.dart';
import '../../core/meaning/daily_readout.dart';
import '../../core/ring/ring_models.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

Future<void> showWhySheet(
  BuildContext context, {
  required DailyReadout readout,
  required HomeInsights insights,
  SleepSession? lastNight,
  double? heartRateBpm,
  SourceLabels sources = SourceLabels.empty,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HuxColors.card,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (c, scroll) => WhySheetBody(
        readout: readout,
        insights: insights,
        lastNight: lastNight,
        heartRateBpm: heartRateBpm,
        sources: sources,
        controller: scroll,
      ),
    ),
  );
}

class WhySheetBody extends StatelessWidget {
  final DailyReadout readout;
  final HomeInsights insights;
  final SleepSession? lastNight;
  final double? heartRateBpm;
  final ScrollController? controller;

  /// Where sleep and heart data came from ("From Oura", "Demo data").
  final SourceLabels sources;

  const WhySheetBody({
    super.key,
    required this.readout,
    required this.insights,
    this.lastNight,
    this.heartRateBpm,
    this.controller,
    this.sources = SourceLabels.empty,
  });

  static const _stressHigh = 50;

  @override
  Widget build(BuildContext context) {
    final charge = readout.charge?.value;
    final plan = readout.plan;
    final stress = readout.stressIndex;
    final body = <(String, String)>[
      ('Heart rate', heartRateBpm == null ? '—' : '${heartRateBpm!.round()} bpm'),
      if (lastNight?.avgHrvMs != null) ('Night HRV', '${lastNight!.avgHrvMs} ms'),
      if (stress != null) ('Stress', '$stress · est. ${stress > _stressHigh ? 'high' : 'calm'}'),
      // Wrist calorie counts are rough (27–93% error vs lab tests), so a range.
      ('Active cal', readout.activeEnergyKcal == null ? '—' : calorieRange(readout.activeEnergyKcal!)),
      if (lastNight?.minSpo2Percent != null) ('Min SpO2', '${lastNight!.minSpo2Percent}%'),
      if (lastNight?.avgRespiratoryRateBrpm != null) ('Breathing', '${lastNight!.avgRespiratoryRateBrpm!.round()}/min'),
    ];

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Row(
          children: [
            HuxChargeOrb(value: charge, size: 64, caption: '', onDark: false),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(charge == null ? 'Still learning' : 'Why $charge?',
                      style: huxSora(textStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: huxInk))),
                  Text('vs your own last 14 days', style: TextStyle(fontSize: 15, color: huxMuted)),
                  if (readout.charge?.confidence case final c?)
                    Text(c.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: huxMuted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // The biggest reason first, in words (the research: say what moved it).
        if (readout.charge?.reason case final reason?) ...[
          Text(reason, style: TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600, color: huxInk)),
          const SizedBox(height: 6),
        ],
        if (readout.charge case final ch? when ch.morningCharge != null && ch.value != null && ch.morningCharge != ch.value)
          Text('Morning Charge ${ch.morningCharge}; the day has used ${ch.morningCharge! - ch.value!} since.',
              style: TextStyle(fontSize: 14, color: huxMuted)),
        for (final s in [
          ('Sleep', sources.of(HealthKind.sleep)),
          ('Heart', sources.of(HealthKind.heartRate)),
          ('HRV', sources.of(HealthKind.hrv)),
        ])
          if (s.$2 != null)
            Text('${s.$1}: ${s.$2!.label.replaceFirst('From ', 'from ')}', style: TextStyle(fontSize: 13, color: huxMuted)),
        const SizedBox(height: 16),
        if (insights.why.isNotEmpty) ...[
          for (final f in insights.why) _FactorRow(f),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('below usual', style: TextStyle(fontSize: 13, color: huxMuted)),
                Text('your usual', style: TextStyle(fontSize: 13, color: huxMuted)),
                Text('above', style: TextStyle(fontSize: 13, color: huxMuted)),
              ],
            ),
          ),
        ],
        if (plan?.effort != null || plan?.bedtime != null) ...[
          const HuxTileLabel('What helps today'),
          const SizedBox(height: 10),
          Row(
            children: [
              if (plan?.effort != null)
                Expanded(child: _MiniTile(value: plan!.effort!.label, caption: 'effort ${plan.effort!.range} / 10')),
              if (plan?.effort != null && plan?.bedtime != null) const SizedBox(width: 10),
              if (plan?.bedtime != null)
                Expanded(child: _MiniTile(value: huxClock(plan!.bedtime!.bedtime.toLocal()), caption: 'bed tonight')),
            ],
          ),
          const SizedBox(height: 20),
        ],
        if (readout.actions.isNotEmpty) ...[
          const HuxTileLabel('Try today'),
          const SizedBox(height: 6),
          for (final a in readout.actions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.radio_button_unchecked_rounded, size: 18, color: huxMuted),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(a, style: TextStyle(fontSize: 16, color: huxInk, height: 1.35))),
                ],
              ),
            ),
          const SizedBox(height: 14),
        ],
        if (body.isNotEmpty) ...[
          const HuxTileLabel('Body today'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, value) in body)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: HuxColors.cardElevated, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(fontSize: 13, color: huxMuted)),
                      Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        if (readout.charge?.confidence case final c? when c.reasons.isNotEmpty) ...[
          Text('Why ${c.label.toLowerCase()}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
          const SizedBox(height: 4),
          for (final r in c.reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text('• $r', style: TextStyle(fontSize: 14, height: 1.35, color: huxMuted)),
            ),
          const SizedBox(height: 16),
        ],
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text('Read the full explanation',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
            children: [
              Text(readout.meaning, style: const TextStyle(fontSize: 15, height: 1.45, color: Color(0xFF3A3646))),
              const SizedBox(height: 8),
              Text("HUX explains how you're doing against your own usual. It doesn't diagnose.",
                  style: TextStyle(fontSize: 13, color: huxMuted)),
            ],
          ),
        ),
      ],
    );
  }
}

class _FactorRow extends StatelessWidget {
  final WhyFactor f;

  const _FactorRow(this.f);

  @override
  Widget build(BuildContext context) {
    final (bar, ink) = switch (f.tone) {
      WhyTone.good => (const Color(0xFF1FA463), const Color(0xFF17804B)),
      WhyTone.watch => (const Color(0xFFD98400), const Color(0xFFA35F00)),
      WhyTone.neutral => (const Color(0xFF9C97AB), huxMuted),
    };
    return Semantics(
      label: '${f.label}: ${f.value}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(width: 96, child: Text(f.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final half = box.maxWidth / 2;
                final len = (f.offset.abs() * half).clamp(4.0, half);
                return SizedBox(
                  height: 16,
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 3,
                        child: Container(height: 10, decoration: BoxDecoration(color: huxTrack, borderRadius: BorderRadius.circular(5))),
                      ),
                      Positioned(
                        left: f.offset < 0 ? half - len : half,
                        top: 3,
                        child: Container(width: len, height: 10, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(5))),
                      ),
                      Positioned(left: half - 1, top: 0, child: Container(width: 2, height: 16, color: const Color(0xFF6E6A7C))),
                    ],
                  ),
                );
              }),
            ),
            SizedBox(
              width: 72,
              child: Text(f.value,
                  textAlign: TextAlign.right, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTile extends StatelessWidget {
  final String value;
  final String caption;

  const _MiniTile({required this.value, required this.caption});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: HuxColors.cardElevated, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: huxInk)),
            Text(caption, style: TextStyle(fontSize: 14, color: huxMuted)),
          ],
        ),
      );
}

/// "about 250–400 kcal": a ±25% band rounded to 10, because wrist
/// estimates of calories burned are rough.
String calorieRange(int kcal) {
  if (kcal <= 0) return '0 kcal';
  int r10(double x) => (x / 10).round() * 10;
  final lo = r10(kcal * 0.75), hi = r10(kcal * 1.25);
  return lo == hi ? 'about $lo kcal' : 'about $lo–$hi kcal';
}
