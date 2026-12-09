import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as image;

import 'color_scan.dart';

/// The square overlay and sampling positions use the same center-crop ratio.
const cubeGuideFraction = 0.78;

typedef CubePhotoSample = ({Rgb color, bool uncertain});

List<CubePhotoSample> sampleCubePhoto(Uint8List bytes) {
  final decoded = image.decodeJpg(bytes);
  if (decoded == null) throw const FormatException('Invalid camera image');
  final photo = image.bakeOrientation(decoded);
  final side = min(photo.width, photo.height);
  if (side < 45) throw const FormatException('Camera image is too small');
  final radius = max(2, (side * 0.045).round());

  int center(int cell, int dimension) {
    final offset = (cell - 1) * side * cubeGuideFraction / 3;
    return (dimension / 2 + offset).round();
  }

  return [
    for (var row = 0; row < 3; row++)
      for (var column = 0; column < 3; column++)
        _sample(
          photo,
          center(column, photo.width),
          center(row, photo.height),
          radius,
        ),
  ];
}

CubePhotoSample _sample(image.Image photo, int cx, int cy, int radius) {
  final pixels = [
    for (var row = -2; row <= 2; row++)
      for (var column = -2; column <= 2; column++)
        photo.getPixel(
          cx + (column * radius / 2).round(),
          cy + (row * radius / 2).round(),
        ),
  ];
  int median(num Function(image.Pixel) channel) {
    final sorted = pixels.map((pixel) => channel(pixel).toInt()).toList()
      ..sort();
    return sorted[sorted.length ~/ 2];
  }

  final color = (
    red: median((p) => p.r),
    green: median((p) => p.g),
    blue: median((p) => p.b),
  );
  final varied = pixels
      .where(
        (pixel) =>
            (pixel.r - color.red).abs() +
                (pixel.g - color.green).abs() +
                (pixel.b - color.blue).abs() >
            105,
      )
      .length;
  return (
    color: color,
    uncertain:
        varied > pixels.length ~/ 4 ||
        max(color.red, max(color.green, color.blue)) < 35,
  );
}
