import 'dart:math';

import 'color_distance.dart';
import 'cube.dart';

typedef Rgb = ({int red, int green, int blue});
typedef StickerPrediction = ({CubeFace face, double confidence});
typedef CenterConflict = (CubeFace, CubeFace);

const lowConfidence = 0.25;

bool cubeCentersTooClose(Rgb first, Rgb second) =>
    _centersTooClose(_toLab(first), _toLab(second));

// Leave room for small differences in lighting between two captures of a face.
bool _centersTooClose(LabColor first, LabColor second) =>
    ciede2000(first, second) < 10;

final class CubeColorCounts {
  CubeColorCounts(List<CubeFace?> stickers)
    : missing = stickers.where((face) => face == null).length,
      counts = Map.unmodifiable({
        for (final face in CubeFace.values)
          face: stickers.where((sticker) => sticker == face).length,
      }),
      misplacedCenters = List.unmodifiable(
        CubeFace.values.where((face) => stickers[face.centerIndex] != face),
      );

  final int missing;
  final Map<CubeFace, int> counts;
  final List<CubeFace> misplacedCenters;

  Map<CubeFace, int> get differences => {
    for (final entry in counts.entries)
      if (entry.value != 9) entry.key: entry.value - 9,
  };

  bool get valid =>
      missing == 0 && misplacedCenters.isEmpty && differences.isEmpty;
}

final class ColorScan {
  ColorScan._(
    List<StickerPrediction> predictions,
    List<CenterConflict> conflicts,
  ) : predictions = List.unmodifiable(predictions),
      centerConflicts = List.unmodifiable(conflicts),
      colors = CubeColorCounts(
        predictions.map((prediction) => prediction.face).toList(),
      );

  final List<StickerPrediction> predictions;
  final List<CenterConflict> centerConflicts;
  final CubeColorCounts colors;

  bool get valid => colors.valid && centerConflicts.isEmpty;
}

ColorScan classifyCubeColors(List<List<Rgb>> faces) {
  if (faces.length != 6 || faces.any((face) => face.length != 9)) {
    throw const FormatException('Expected six faces of nine samples');
  }
  final references = [for (final face in faces) _toLab(face[4])];
  final conflicts = <CenterConflict>[];
  for (var i = 0; i < 6; i++) {
    for (var j = i + 1; j < 6; j++) {
      if (_centersTooClose(references[i], references[j])) {
        conflicts.add((CubeFace.values[i], CubeFace.values[j]));
      }
    }
  }

  final predictions = <StickerPrediction>[];
  for (final face in CubeFace.values) {
    for (var index = 0; index < 9; index++) {
      if (index == 4) {
        predictions.add((face: face, confidence: 1));
        continue;
      }
      final lab = _toLab(faces[face.index][index]);
      final candidates = [
        for (final reference in CubeFace.values)
          (
            face: reference,
            distance: ciede2000(lab, references[reference.index]),
          ),
      ]..sort((a, b) => a.distance.compareTo(b.distance));
      final best = candidates[0];
      final second = candidates[1].distance;
      predictions.add((
        face: best.face,
        confidence: second == 0 ? 0 : (second - best.distance) / second,
      ));
    }
  }
  return ColorScan._(predictions, conflicts);
}

// Convert sRGB to CIELAB with a D65 reference white before comparing colors.
LabColor _toLab(Rgb rgb) {
  double linear(int value) {
    final srgb = value / 255;
    return srgb <= 0.04045
        ? srgb / 12.92
        : pow((srgb + 0.055) / 1.055, 2.4).toDouble();
  }

  double curve(double value) => value > 216 / 24389
      ? pow(value, 1 / 3).toDouble()
      : (24389 / 27 * value + 16) / 116;

  final r = linear(rgb.red);
  final g = linear(rgb.green);
  final b = linear(rgb.blue);
  final x = curve((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047);
  final y = curve(0.2126729 * r + 0.7151522 * g + 0.0721750 * b);
  final z = curve((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883);
  return (l: 116 * y - 16, a: 500 * (x - y), b: 200 * (y - z));
}
