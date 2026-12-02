import 'dart:math';

typedef LabColor = ({double l, double a, double b});

/// CIEDE2000 with unit weights, following Sharma, Wu and Dalal (2005).
/// https://hajim.rochester.edu/ece/sites/gsharma/ciede2000/
double ciede2000(LabColor first, LabColor second) {
  final meanChroma =
      (_chroma(first.a, first.b) + _chroma(second.a, second.b)) / 2;
  final aScale = 1 + (1 - _chromaCompensation(meanChroma)) / 2;
  final a1 = first.a * aScale;
  final a2 = second.a * aScale;
  final c1 = _chroma(a1, first.b);
  final c2 = _chroma(a2, second.b);
  final h1 = _hue(a1, first.b);
  final h2 = _hue(a2, second.b);
  final hueSum = h1 + h2;
  final hasNeutralColor = c1 == 0 || c2 == 0;
  final rawHueDelta = h2 - h1;
  final hueDelta = switch (rawHueDelta) {
    _ when hasNeutralColor => 0.0,
    > 180 => rawHueDelta - 360,
    < -180 => rawHueDelta + 360,
    _ => rawHueDelta,
  };
  final averageHue = switch (rawHueDelta.abs()) {
    _ when hasNeutralColor => hueSum,
    <= 180 => hueSum / 2,
    _ when hueSum < 360 => (hueSum + 360) / 2,
    _ => (hueSum - 360) / 2,
  };

  final meanLightness = (first.l + second.l) / 2 - 50;
  final meanAdjustedChroma = (c1 + c2) / 2;
  final hueWeight =
      1 -
      0.17 * _cosDegrees(averageHue - 30) +
      0.24 * _cosDegrees(2 * averageHue) +
      0.32 * _cosDegrees(3 * averageHue + 6) -
      0.20 * _cosDegrees(4 * averageHue - 63);

  final lightness =
      (second.l - first.l) /
      (1 +
          0.015 *
              meanLightness *
              meanLightness /
              sqrt(20 + meanLightness * meanLightness));
  final chroma = (c2 - c1) / (1 + 0.045 * meanAdjustedChroma);
  final hue =
      2 *
      sqrt(c1 * c2) *
      sin(_radians(hueDelta / 2)) /
      (1 + 0.015 * meanAdjustedChroma * hueWeight);

  // The interaction term adjusts chroma and hue together near saturated blue.
  final blueOffset = (averageHue - 275) / 25;
  final rotation =
      -2 *
      _chromaCompensation(meanAdjustedChroma) *
      sin(_radians(60 * exp(-blueOffset * blueOffset)));
  return sqrt(
    lightness * lightness +
        chroma * chroma +
        hue * hue +
        rotation * chroma * hue,
  );
}

double _chroma(double a, double b) => sqrt(a * a + b * b);

double _chromaCompensation(double chroma) {
  final ratio = pow(chroma / 25, 7);
  return sqrt(ratio / (ratio + 1));
}

double _hue(double a, double b) {
  final degrees = atan2(b, a) * 180 / pi;
  return degrees < 0 ? degrees + 360 : degrees;
}

double _radians(double degrees) => degrees * pi / 180;
double _cosDegrees(double degrees) => cos(_radians(degrees));
