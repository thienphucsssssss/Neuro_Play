import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/color_scan.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';

const palette = <Rgb>[
  (red: 235, green: 232, blue: 220),
  (red: 208, green: 35, blue: 41),
  (red: 32, green: 165, blue: 82),
  (red: 242, green: 222, blue: 46),
  (red: 246, green: 125, blue: 27),
  (red: 36, green: 67, blue: 203),
];

final _scrambled = CubeState.solved.applyAll(
  ['R', 'U', "F'", 'D2', 'B', 'L2'].map(CubeMove.parse),
);

List<List<Rgb>> _samples({double light = 1, int noise = 0}) {
  final random = Random(474);
  int channel(int value, int cast) =>
      (value * light + cast + random.nextInt(noise * 2 + 1) - noise)
          .round()
          .clamp(0, 255);
  return [
    for (final face in CubeFace.values)
      [
        for (final sticker in _scrambled.stickers.skip(face.index * 9).take(9))
          (
            red: channel(palette[sticker.index].red, light < 1 ? 6 : 0),
            green: channel(palette[sticker.index].green, 0),
            blue: channel(palette[sticker.index].blue, light < 1 ? -4 : 0),
          ),
      ],
  ];
}

void main() {
  // Synthetic scramble, 54 labels each
  // Reference        Perturbation                   Correct
  // Neutral RGB      none                           54/54
  // Neutral RGB      per-channel jitter ±13         54/54
  // Low warm light   55%, red +6, blue -4, ±7       54/54
  for (final (label, light, noise) in [
    ('neutral', 1.0, 0),
    ('noisy', 1.0, 13),
    ('low warm light', 0.55, 7),
  ]) {
    test('classifies 54 stickers in $label', () {
      final scan = classifyCubeColors(_samples(light: light, noise: noise));
      expect(scan.predictions.map((p) => p.face), _scrambled.stickers);
      expect(
        scan.predictions.every((p) => p.confidence >= 0 && p.confidence <= 1),
        isTrue,
      );
      expect(scan.valid, isTrue);
    });
  }

  test(
    'reports over/under counts when two stickers are assigned the wrong color',
    () {
      final photos = _samples();
      final targets = [
        for (var i = 0; i < 54; i++)
          if (i % 9 != 4 && _scrambled.stickers[i] == CubeFace.u) i,
      ].take(2);
      for (final i in targets) {
        photos[i ~/ 9][i % 9] = palette[CubeFace.r.index];
      }
      final scan = classifyCubeColors(photos);
      expect(scan.colors.differences, {CubeFace.u: -2, CubeFace.r: 2});
      expect(scan.valid, isFalse);
    },
  );

  test('detects indistinguishable centers and reports an ambiguous margin', () {
    final photos = _samples();
    photos[CubeFace.r.index][4] = photos[CubeFace.l.index][4];
    final scan = classifyCubeColors(photos);
    expect(scan.centerConflicts, contains((CubeFace.r, CubeFace.l)));
    expect(scan.predictions.any((p) => p.confidence < lowConfidence), isTrue);
    expect(scan.valid, isFalse);
  });

  test('warns about a repeated center with minor exposure variation', () {
    const darkerRed = (red: 195, green: 32, blue: 38);
    final red = palette[CubeFace.r.index];
    expect(cubeCentersTooClose(red, darkerRed), isTrue);
    expect(cubeCentersTooClose(red, palette[CubeFace.l.index]), isFalse);
    final photos = _samples();
    photos[CubeFace.f.index][4] = darkerRed;
    expect(
      classifyCubeColors(photos).centerConflicts,
      contains((CubeFace.r, CubeFace.f)),
    );
  });

  test(
    'detects a center exchange even when the color counts still balance',
    () {
      final stickers = _scrambled.stickers.cast<CubeFace?>().toList();
      stickers[CubeFace.r.centerIndex] = CubeFace.f;
      stickers[CubeFace.f.centerIndex] = CubeFace.r;
      final result = CubeColorCounts(stickers);
      expect(result.differences, isEmpty);
      expect(result.misplacedCenters, [CubeFace.r, CubeFace.f]);
      expect(result.valid, isFalse);
    },
  );
  test('orange and red keep their hue across exposure and glare', () {
    final photos = _samples();
    photos[0][0] = (red: 215, green: 80, blue: 20);
    photos[0][1] = (red: 245, green: 110, blue: 80);
    photos[0][2] = (red: 245, green: 92, blue: 45);
    final scan = classifyCubeColors(photos);
    expect(scan.predictions[0].face, CubeFace.l);
    expect(scan.predictions[1].face, CubeFace.r);
    expect(scan.predictions[2].confidence, lessThan(lowConfidence));
  });
  test('maps the A15 preview samples to six sticker categories', () {
    const screenshot = <Rgb>[
      (red: 212, green: 210, blue: 3),
      (red: 67, green: 133, blue: 211),
      (red: 101, green: 147, blue: 214),
      (red: 243, green: 102, blue: 48),
      (red: 217, green: 217, blue: 208),
      (red: 205, green: 212, blue: 8),
      (red: 148, green: 140, blue: 1),
      (red: 9, green: 159, blue: 38),
      (red: 54, green: 121, blue: 206),
    ];
    expect(screenshot.map(previewStickerColor), [
      CubeFace.d,
      CubeFace.b,
      CubeFace.b,
      CubeFace.l,
      CubeFace.u,
      CubeFace.d,
      CubeFace.d,
      CubeFace.f,
      CubeFace.b,
    ]);
    expect(previewStickerColor((red: 30, green: 31, blue: 32)), isNull);
    expect(previewStickerColor((red: 235, green: 64, blue: 10)), isNull);
    expect(previewStickerColor((red: 235, green: 45, blue: 23)), CubeFace.r);
  });
}
