import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as image;

typedef SudokuGlyph = ({String text, Rect bounds});
typedef SudokuScan = ({List<int> values, Set<int> uncertain});
typedef SudokuPhoto = ({Uint8List bytes, int width, int height});

const sudokuGuideFraction = 0.88;

SudokuScan mapSudokuGlyphs(Iterable<SudokuGlyph> glyphs, Set<int> inkCells) {
  final candidates = <int, List<int>>{};
  for (final glyph in glyphs) {
    final center = glyph.bounds.center * 9;
    if (center.dx < 0 || center.dx >= 9 || center.dy < 0 || center.dy >= 9) {
      continue;
    }
    final col = center.dx.floor();
    final row = center.dy.floor();
    final cell = row * 9 + col;
    final inset = Rect.fromLTWH(
      (col + .04) / 9,
      (row + .04) / 9,
      .92 / 9,
      .92 / 9,
    );
    final digit = RegExp(r'^[1-9]$').hasMatch(glyph.text)
        ? int.parse(glyph.text)
        : 0;
    candidates
        .putIfAbsent(cell, () => [])
        .add(
          inset.contains(glyph.bounds.topLeft) &&
                  inset.contains(glyph.bounds.bottomRight)
              ? digit
              : 0,
        );
  }
  final values = List.filled(81, 0);
  final uncertain = <int>{};
  for (final cell in {...inkCells, ...candidates.keys}) {
    final found = candidates[cell];
    if (found != null &&
        found.length == 1 &&
        found.single != 0 &&
        inkCells.contains(cell)) {
      values[cell] = found.single;
    } else {
      uncertain.add(cell);
    }
  }
  return (values: values, uncertain: uncertain);
}

Future<SudokuPhoto> prepareSudokuPhoto(
  Uint8List bytes, {
  bool rotate = false,
}) => compute(_upright, (bytes, rotate));

SudokuPhoto _upright((Uint8List, bool) args) {
  final decoded = image.decodeImage(args.$1);
  if (decoded == null) throw const FormatException('Ảnh không đọc được.');
  var upright = image.bakeOrientation(decoded);
  if (args.$2) upright = image.copyRotate(upright, angle: 90);
  if (min(upright.width, upright.height) < 180) {
    throw const FormatException('Ảnh quá nhỏ. Hãy chọn hoặc chụp ảnh rõ hơn.');
  }
  if (max(upright.width, upright.height) > 1600) {
    upright = upright.width >= upright.height
        ? image.copyResize(upright, width: 1600)
        : image.copyResize(upright, height: 1600);
  }
  return (
    bytes: image.encodeJpg(upright, quality: 93),
    width: upright.width,
    height: upright.height,
  );
}

Rect sudokuGuide(Size size, {double fraction = sudokuGuideFraction}) {
  final side = min(size.width, size.height) * fraction;
  return Rect.fromCenter(
    center: size.center(Offset.zero),
    width: side,
    height: side,
  );
}

Future<SudokuScan> recognizeSudoku(SudokuPhoto photo, Rect crop) async {
  final (png, ink) = await compute(_prepareGrid, (photo.bytes, crop));
  if (ink.isEmpty) {
    throw const FormatException(
      'Chưa thấy chữ số trong vùng lưới. Hãy chỉnh vùng cắt.',
    );
  }
  final temp = await Directory.systemTemp.createTemp('neuro-sudoku-');
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final file = await File('${temp.path}${Platform.pathSeparator}grid.png')
        .writeAsBytes(png);
    final recognized = await recognizer.processImage(
      InputImage.fromFilePath(file.path),
    );
    const dimension = 1080.0;
    SudokuGlyph glyph(String text, Rect bounds) => (
      text: text,
      bounds: Rect.fromLTRB(
        bounds.left / dimension,
        bounds.top / dimension,
        bounds.right / dimension,
        bounds.bottom / dimension,
      ),
    );
    final mapped = mapSudokuGlyphs([
      for (final block in recognized.blocks)
        for (final line in block.lines)
          for (final element in line.elements)
            if (element.symbols.isNotEmpty)
              for (final symbol in element.symbols)
                glyph(symbol.text, symbol.boundingBox)
            else
              glyph(element.text, element.boundingBox),
    ], ink);
    return mapped;
  } finally {
    try {
      await recognizer.close();
    } finally {
      await temp.delete(recursive: true);
    }
  }
}

(Uint8List, Set<int>) _prepareGrid((Uint8List, Rect) args) {
  final photo = image.decodeJpg(args.$1)!;
  final crop = args.$2;
  final left = (crop.left * photo.width).round();
  final top = (crop.top * photo.height).round();
  final width = (crop.right * photo.width).round() - left;
  final height = (crop.bottom * photo.height).round() - top;
  if (min(width, height) < 162 ||
      width / height < .72 ||
      width / height > 1.38) {
    throw const FormatException('Vùng cắt cần bao sát lưới 9×9 gần vuông.');
  }
  const cell = 120;
  const extent = cell * 9;
  final grid = image.copyResize(
    image.copyCrop(photo, x: left, y: top, width: width, height: height),
    width: extent,
    height: extent,
    interpolation: image.Interpolation.linear,
  );
  final result = image.Image(width: extent, height: extent, numChannels: 1);
  image.fill(result, color: image.ColorRgb8(255, 255, 255));
  final ink = <int>{};
  for (var index = 0; index < 81; index++) {
    final x0 = index % 9 * cell;
    final y0 = index ~/ 9 * cell;
    var dark = 0;
    // Discard the cell edges so grid rulings do not join adjacent characters.
    for (var y = 14; y < cell - 14; y++) {
      for (var x = 14; x < cell - 14; x++) {
        final pixel = grid.getPixel(x0 + x, y0 + y);
        final gray = pixel.luminance.toInt();
        result.setPixelRgb(x0 + x, y0 + y, gray, gray, gray);
        if (x >= 24 && x < 96 && y >= 21 && y < 99 && gray < 150) dark++;
      }
    }
    if (dark >= 38) ink.add(index);
  }
  return (image.encodePng(result), ink);
}
