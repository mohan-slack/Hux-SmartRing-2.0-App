/// Log a packaged food from the nutrition table on its label.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/food/food_label.dart';
import '../../core/food/nutrients.dart';
import '../../theme/hux_tokens.dart';

/// Shows what was read, asks how much was eaten, returns the meal.
Future<Meal?> showFoodLabelSheet(BuildContext context, FoodLabel label, {String? name, DateTime Function()? now}) =>
    showModalBottomSheet<Meal>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _FoodLabelSheet(label: label, name: name, now: now ?? DateTime.now),
    );

class _FoodLabelSheet extends StatefulWidget {
  final FoodLabel label;
  final String? name;
  final DateTime Function() now;
  const _FoodLabelSheet({required this.label, required this.name, required this.now});

  @override
  State<_FoodLabelSheet> createState() => _FoodLabelSheetState();
}

class _FoodLabelSheetState extends State<_FoodLabelSheet> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late double _grams = widget.label.servingG ?? 30;
  late MealType _type = MealTypeLabel.forHour(widget.now().hour);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _n(double? v, String unit) => v == null ? '–' : '${v < 10 ? v.toStringAsFixed(1) : v.round()} $unit';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = widget.label;
    final u = l.liquid ? 'ml' : 'g';
    final eat = l.forAmount(_grams);
    final serve = l.servingG;
    final options = <double>{
      if (serve != null) ...[serve / 2, serve, serve * 2] else 30,
      50, 100, 150, 200,
    }.toList()
      ..sort();
    Widget row(String k, String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(child: Text(k, style: text.bodyMedium)),
              SizedBox(width: 90, child: Text(a, textAlign: TextAlign.right, style: text.bodyMedium?.copyWith(color: HuxColors.mutedText))),
              SizedBox(width: 90, child: Text(b, textAlign: TextAlign.right, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
            ],
          ),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('From the label', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                l.looksOff
                    ? 'Some numbers may be misread — check them against the pack.'
                    : "The maker's numbers, read on your phone. Check them against the pack.",
                style: text.bodyMedium?.copyWith(color: l.looksOff ? HuxColors.stretched : HuxColors.mutedText),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'What is it?'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Text('How much did you have?', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in options)
                    ChoiceChip(
                      label: Text(serve != null && g == serve ? '1 serving (${g.round()} $u)' : '${g.round()} $u'),
                      selected: _grams == g,
                      onSelected: (_) => setState(() => _grams = g),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              row('', 'Per 100 $u', 'You had'),
              const Divider(height: 8),
              row('Calories', _n(l.per100.kcal, 'kcal'), _n(eat.kcal, 'kcal')),
              row('Protein', _n(l.per100.proteinG, 'g'), _n(eat.proteinG, 'g')),
              row('Carbs', _n(l.per100.carbsG, 'g'), _n(eat.carbsG, 'g')),
              if (l.per100.sugarG != null) row('  of which sugar', _n(l.per100.sugarG, 'g'), _n(eat.sugarG, 'g')),
              row('Fat', _n(l.per100.fatG, 'g'), _n(eat.fatG, 'g')),
              if (l.per100.fiberG != null) row('Fibre', _n(l.per100.fiberG, 'g'), _n(eat.fiberG, 'g')),
              if (l.per100.sodiumMg != null) row('Sodium', _n(l.per100.sodiumMg, 'mg'), _n(eat.sodiumMg, 'mg')),
              const SizedBox(height: 12),
              SegmentedButton<MealType>(
                showSelectedIcon: false,
                segments: [for (final t in MealType.values) ButtonSegment(value: t, label: Text(t.label))],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _name.text.trim().length < 2
                    ? null
                    : () => Navigator.pop(
                          context,
                          Meal(
                            type: _type,
                            loggedAt: widget.now(),
                            items: [
                              FoodEntry(
                                name: _name.text.trim(),
                                foodId: null,
                                quantity: _grams,
                                unit: FoodUnit.grams,
                                nutrients: eat.toNutrients(),
                                source: NutrientSource.packLabel,
                              ),
                            ],
                          ),
                        ),
                child: const Text('Log it'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
