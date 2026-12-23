/// Reads the nutrition table on a packaged food label (Indian FSSAI style):
///
///   Nutritional information   Per 100 g   Per serve (30 g)   %RDA
///   Energy (kcal)             480         144                7%
///   Protein (g)               8.2         2.5
///
/// Per-100 g values win; a per-serve column is used only when no
/// per-100 column exists. Values are the maker's, shown for the user to
/// check; HUX never fills a missing nutrient.
library;

import 'nutrients.dart';

class LabelValues {
  final double? kcal;
  final double? proteinG;
  final double? carbsG;
  final double? sugarG;
  final double? fatG;
  final double? satFatG;
  final double? fiberG;
  final double? sodiumMg;

  const LabelValues({this.kcal, this.proteinG, this.carbsG, this.sugarG, this.fatG, this.satFatG, this.fiberG, this.sodiumMg});

  bool get isEmpty => kcal == null && proteinG == null && carbsG == null && fatG == null;

  LabelValues scale(double f) => LabelValues(
        kcal: kcal == null ? null : kcal! * f,
        proteinG: proteinG == null ? null : proteinG! * f,
        carbsG: carbsG == null ? null : carbsG! * f,
        sugarG: sugarG == null ? null : sugarG! * f,
        fatG: fatG == null ? null : fatG! * f,
        satFatG: satFatG == null ? null : satFatG! * f,
        fiberG: fiberG == null ? null : fiberG! * f,
        sodiumMg: sodiumMg == null ? null : sodiumMg! * f,
      );

  Nutrients toNutrients() => Nutrients(
        kcal: kcal ?? 0,
        proteinG: proteinG ?? 0,
        carbsG: carbsG ?? 0,
        fatG: fatG ?? 0,
        fiberG: fiberG ?? 0,
      );
}

class FoodLabel {
  /// Values for 100 g (or 100 ml).
  final LabelValues per100;

  /// Serving size printed on the pack, g or ml.
  final double? servingG;
  final bool liquid;

  /// Energy doesn't match protein + carbs + fat (likely a misread).
  final bool looksOff;

  const FoodLabel({required this.per100, this.servingG, this.liquid = false, this.looksOff = false});

  /// Totals for [grams] eaten.
  LabelValues forAmount(double grams) => per100.scale(grams / 100);
}

class FoodLabelReader {
  const FoodLabelReader._();

  static final _number = RegExp(r'(?<![\w.])(\d{1,4}(?:[.,]\d{1,2})?)(?!\s*%)(?![\d])');

  static double _n(String s) => double.parse(s.replaceAll(',', '.'));

  /// Numbers on a row after its name, skipping %RDA values.
  static List<double> _values(String rest) => [for (final m in _number.allMatches(rest)) _n(m.group(1)!)];

  static final _rows = <String, RegExp>{
    'energy': RegExp(r'^\s*(energy|calories|calorific\s*value|kcal)\b', caseSensitive: false),
    'protein': RegExp(r'^\s*protein', caseSensitive: false),
    'sugar': RegExp(r'^\s*(of\s*which\s*)?(total\s*)?sugars?\b|^\s*-\s*sugars?\b', caseSensitive: false),
    'addedSugar': RegExp(r'^\s*(-\s*)?added\s*sugars?', caseSensitive: false),
    'carbs': RegExp(r'^\s*(total\s*)?carbohydrates?\b|^\s*carbs\b', caseSensitive: false),
    'satFat': RegExp(r'^\s*(-\s*)?(of\s*which\s*)?saturated\s*(fat|fatty)', caseSensitive: false),
    'transFat': RegExp(r'^\s*(-\s*)?trans\s*fat', caseSensitive: false),
    'fat': RegExp(r'^\s*(total\s*)?fats?\b', caseSensitive: false),
    'fiber': RegExp(r'^\s*(dietary\s*)?fib(re|er)', caseSensitive: false),
    'sodium': RegExp(r'^\s*sodium', caseSensitive: false),
  };

  static FoodLabel? read(String text) {
    final lines = text.split('\n');
    final all = text.toLowerCase();
    final liquid = RegExp(r'per\s*100\s*ml|\b100\s*ml\b').hasMatch(all);
    final serving = RegExp(r'(serv(?:ing|e)\s*size|per\s*serv(?:ing|e)|per\s*portion|serving)\D{0,12}(\d{1,4}(?:\.\d)?)\s*(g|ml)\b')
        .firstMatch(all);
    final servingG = serving == null ? null : double.tryParse(serving.group(2)!);
    final hasPer100 = RegExp(r'(per|/)\s*100\s*(g|ml|gm)').hasMatch(all);
    // Column: per 100 g is first when present; else the per-serve column.
    final perServeOnly = !hasPer100 && servingG != null;

    final v = <String, double>{};
    for (final raw in lines) {
      final line = raw.trim();
      for (final e in _rows.entries) {
        if (v.containsKey(e.key)) continue;
        final m = e.value.firstMatch(line);
        if (m == null) continue;
        var rest = line.substring(m.end);
        // Unit in brackets after the name: "(g)", "(kcal)", "(mg)".
        final unit = RegExp(r'^\s*\(?\s*(kcal|kj|g|mg|gm)\s*\)?', caseSensitive: false).firstMatch(rest);
        var inKj = unit?.group(1)?.toLowerCase() == 'kj';
        final inMg = unit?.group(1)?.toLowerCase() == 'mg';
        if (unit != null) rest = rest.substring(unit.end);
        if (e.key == 'energy') {
          // "2010 kJ / 480 kcal": take the kcal figure.
          final kcal = RegExp(r'(\d{1,4}(?:[.,]\d)?)\s*kcal', caseSensitive: false).firstMatch(rest);
          if (kcal != null) {
            v['energy'] = _n(kcal.group(1)!);
            break;
          }
          if (RegExp(r'kj', caseSensitive: false).hasMatch(rest) && !RegExp(r'kcal', caseSensitive: false).hasMatch(line)) inKj = true;
        }
        final nums = _values(rest);
        if (nums.isEmpty) continue;
        var x = nums.first;
        if (e.key == 'energy' && inKj) x = x / 4.184;
        if (e.key == 'sodium' && !inMg && x < 10) x = x * 1000; // given in g
        v[e.key] = x;
        break;
      }
    }
    if (!['energy', 'protein', 'carbs', 'fat'].any(v.containsKey)) return null;

    var values = LabelValues(
      kcal: v['energy'],
      proteinG: v['protein'],
      carbsG: v['carbs'],
      sugarG: v['sugar'],
      fatG: v['fat'],
      satFatG: v['satFat'],
      fiberG: v['fiber'],
      sodiumMg: v['sodium'],
    );
    if (perServeOnly) values = values.scale(100 / servingG);

    final p = values.proteinG ?? 0, c = values.carbsG ?? 0, f = values.fatG ?? 0, k = values.kcal;
    final calc = 4 * p + 4 * c + 9 * f;
    final off = (k != null && calc > 0 && ((k - calc).abs() / k) > 0.25) || (p + c + f) > 100;

    return FoodLabel(per100: values, servingG: servingG, liquid: liquid, looksOff: off);
  }

  /// A product name guess: the first line with letters that isn't part of
  /// the nutrition table.
  static String? name(String text) {
    for (final raw in text.split('\n')) {
      final l = raw.trim();
      if (!RegExp(r'[A-Za-z]{3,}').hasMatch(l)) continue;
      if (RegExp(r'nutrition|energy|protein|carbo|fat|sugar|sodium|per\s*100|serv|ingredient|fssai|rda', caseSensitive: false).hasMatch(l)) continue;
      return l.length > 40 ? l.substring(0, 40) : l;
    }
    return null;
  }
}
