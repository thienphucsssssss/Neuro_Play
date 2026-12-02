import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as image;

import 'color_scan.dart';

/// The square overlay and sampling positions use the same center-crop ratio.
const cubeGuideFraction = 0.78;

List<Rgb> sampleCubePhoto(Uint8List bytes) {
  final decoded = image.decodeJpg(bytes);
  if (decoded == null) throw const FormatException('Invalid camera image');
  final photo = image.bakeOrientation(decoded);
  final side = min(photo.width, photo.height);
  if (side < 45) throw const FormatException('Camera image is too small');
  final patchRadius = max(2, (side * 0.014).round());

  int center(int cell, int dimension) {
    final cellOffset = (cell - 1) * side * cubeGuideFraction / 3;
    return (dimension / 2 + cellOffset).round();
  }

  return [
    for (var row = 0; row < 3; row++)
      for (var column = 0; column < 3; column++)
        _average(
          photo,
          center(column, photo.width),
          center(row, photo.height),
          patchRadius,
        ),
  ];
}

Rgb _average(image.Image photo, int cx, int cy, int radius) {
  var red = 0;
  var green = 0;
  var blue = 0;
  for (var y = cy - radius; y <= cy + radius; y++) {
    for (var x = cx - radius; x <= cx + radius; x++) {
      final pixel = photo.getPixel(x, y);
      red += pixel.r.toInt();
      green += pixel.g.toInt();
      blue += pixel.b.toInt();
    }
  }
  final width = 2 * radius + 1;
  final area = width * width;
  return (
    red: (red / area).round(),
    green: (green / area).round(),
    blue: (blue / area).round(),
  );
}
