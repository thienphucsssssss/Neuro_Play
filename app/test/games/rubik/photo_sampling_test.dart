import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/photo_sampling.dart';
import 'package:image/image.dart' as image;

void main() {
  test(
    'samples the nine preview centers in a wide photo and averages a patch',
    () {
      final frame = image.Image(width: 640, height: 360);
      for (var row = 0; row < 3; row++) {
        for (var col = 0; col < 3; col++) {
          final x = (320 + (col - 1) * 360 * cubeGuideFraction / 3).round();
          final y = (180 + (row - 1) * 360 * cubeGuideFraction / 3).round();
          image.fillRect(
            frame,
            x1: x - 25,
            x2: x + 25,
            y1: y - 25,
            y2: y + 25,
            color: image.ColorRgb8(50 + col * 70, 35 + row * 65, 100),
          );
          frame.setPixelRgb(x, y, 0, 0, 0);
        }
      }
      final samples = sampleCubePhoto(image.encodeJpg(frame, quality: 95));
      expect(samples.length, 9);
      for (var i = 0; i < 9; i++) {
        expect(samples[i].red, closeTo(50 + i % 3 * 70, 5));
        expect(samples[i].green, closeTo(35 + i ~/ 3 * 65, 5));
        expect(samples[i].blue, closeTo(100, 5));
      }
    },
  );
}
