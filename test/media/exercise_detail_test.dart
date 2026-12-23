import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/progression.dart';
import 'package:hux_app/screens/gym/exercise_detail_screen.dart';

void main() {
  test('last time label', () {
    expect(lastTimeLabel(const []), '');
    expect(lastTimeLabel(const [SetLog(20, 10), SetLog(20, 10), SetLog(20, 10)]), '3 × 10 · 20 kg');
    expect(lastTimeLabel(const [SetLog(22.5, 8), SetLog(22.5, 7)]), '8, 7 · 22.5 kg');
    expect(lastTimeLabel(const [SetLog(null, 12), SetLog(null, 12)]), '2 × 12');
  });

  test('rest label', () {
    expect(restLabel(75), '75 s');
    expect(restLabel(120), '2 min');
    expect(restLabel(150), '2.5 min');
  });
}
