/// Packaged food: nutrition table read from the label.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/food/food_label.dart';

void main() {
  const fssai = '''
Choco Oats Crunch
NUTRITIONAL INFORMATION (Approx.)
Per 100 g   Per serve (30 g)   %RDA*
Energy (kcal)   410   123   6%
Protein (g)   9.5   2.9
Carbohydrate (g)   68.2   20.5
Total Sugars (g)   22.0   6.6
Added Sugars (g)   18.0   5.4   11%
Total Fat (g)   10.8   3.2   5%
Saturated Fat (g)   3.1   0.9
Dietary Fibre (g)   7.4   2.2
Sodium (mg)   240   72   4%
''';

  test('per 100 g column, serving size, all rows', () {
    final l = FoodLabelReader.read(fssai)!;
    expect(l.per100.kcal, 410);
    expect(l.per100.proteinG, 9.5);
    expect(l.per100.carbsG, 68.2);
    expect(l.per100.sugarG, 22.0);
    expect(l.per100.fatG, 10.8);
    expect(l.per100.satFatG, 3.1);
    expect(l.per100.fiberG, 7.4);
    expect(l.per100.sodiumMg, 240);
    expect(l.servingG, 30);
    expect(l.looksOff, isFalse);
    expect(FoodLabelReader.name(fssai), 'Choco Oats Crunch');
  });

  test('amount eaten', () {
    final eat = FoodLabelReader.read(fssai)!.forAmount(30);
    expect(eat.kcal, closeTo(123, 0.01));
    expect(eat.proteinG, closeTo(2.85, 0.01));
    expect(eat.toNutrients().proteinG, closeTo(2.85, 0.01));
  });

  test('kJ and kcal on one line; per-serve-only labels are scaled to 100 g', () {
    expect(FoodLabelReader.read('Energy 1716 kJ / 410 kcal\nProtein 9.5 g')!.per100.kcal, 410);
    final serveOnly = FoodLabelReader.read('Serving size 25 g\nEnergy (kcal) 120\nProtein (g) 2\nFat (g) 6\nCarbohydrate (g) 15')!;
    expect(serveOnly.per100.kcal, closeTo(480, 0.01));
    expect(serveOnly.per100.proteinG, closeTo(8, 0.01));
  });

  test('a misread is flagged; no table means null', () {
    expect(FoodLabelReader.read('Per 100 g\nEnergy (kcal) 41\nProtein (g) 9.5\nCarbohydrate (g) 68\nTotal Fat (g) 10.8')!.looksOff, isTrue);
    expect(FoodLabelReader.read('Ingredients: oats, sugar, cocoa'), isNull);
  });
}
