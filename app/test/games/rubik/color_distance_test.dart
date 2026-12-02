import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/color_distance.dart';

void main() {
  test('matches the published reference data for neutral, saturated and wrapped hues', () {
    const cases = <(LabColor, LabColor, double)>[
      ((l: 50, a: 2.6772, b: -79.7751), (l: 50, a: 0, b: -82.7485), 2.0425),
      ((l: 50, a: 0, b: 0), (l: 50, a: -1, b: 2), 2.3669),
      ((l: 50, a: 2.49, b: -0.001), (l: 50, a: -2.49, b: 0.0009), 7.1792),
      ((l: 50, a: 2.49, b: -0.001), (l: 50, a: -2.49, b: 0.0011), 7.2195),
      ((l: 50, a: 2.5, b: 0), (l: 61, a: -5, b: 29), 22.8977),
    ];
    for (final (first, second, distance) in cases) {
      expect(ciede2000(first, second), closeTo(distance, 0.0001));
      expect(ciede2000(second, first), closeTo(distance, 0.0001));
      expect(ciede2000(first, first), 0);
    }
  });
}
