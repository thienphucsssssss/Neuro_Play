// 24×24 glyph paths from Lucide 0.468.0, converted from the upstream SVGs.
// https://github.com/lucide-icons/lucide/tree/0.468.0/icons
// See assets/badges/LICENSE-LUCIDE.txt and LICENSE-FEATHER.txt.
part of 'badge_icon.dart';

final _lucideBadgePaths = <String, Path>{
  'hourglass': Path()
    ..moveTo(5, 22)
    ..lineTo(19, 22)
    ..moveTo(5, 2)
    ..lineTo(19, 2)
    ..moveTo(17, 22)
    ..lineTo(17, 17.828)
    ..arcToPoint(
      const Offset(16.414, 16.414),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(12, 12)
    ..lineTo(7.586, 16.414)
    ..arcToPoint(
      const Offset(7, 17.828),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(7, 22)
    ..moveTo(7, 2)
    ..lineTo(7, 6.172)
    ..arcToPoint(
      const Offset(7.586, 7.586),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(12, 12)
    ..lineTo(16.414, 7.586)
    ..arcToPoint(
      const Offset(17, 6.172),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(17, 2),
  'flame': Path()
    ..moveTo(8.5, 14.5)
    ..arcToPoint(
      const Offset(11, 12),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..cubicTo(11, 10.62, 10.5, 10, 10, 9)
    ..cubicTo(8.928, 6.857, 9.776, 4.946, 12, 3)
    ..cubicTo(12.5, 5.5, 14, 7.9, 16, 9.5)
    ..cubicTo(18, 11.1, 19, 13, 19, 15)
    ..arcToPoint(
      const Offset(5, 15),
      radius: const Radius.elliptical(7, 7),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..cubicTo(5, 13.847, 5.433, 12.706, 6, 12)
    ..arcToPoint(
      const Offset(8.5, 14.5),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close(),
  'calendar-check': Path()
    ..moveTo(8, 2)
    ..lineTo(8, 6)
    ..moveTo(16, 2)
    ..lineTo(16, 6)
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 4, 18, 18),
        const Radius.elliptical(2, 2),
      ),
    )
    ..moveTo(3, 10)
    ..lineTo(21, 10)
    ..moveTo(9, 16)
    ..lineTo(11, 18)
    ..lineTo(15, 14),
  'flag': Path()
    ..moveTo(4, 15)
    ..cubicTo(4, 15, 5, 14, 8, 14)
    ..cubicTo(11, 14, 13, 16, 16, 16)
    ..cubicTo(19, 16, 20, 15, 20, 15)
    ..lineTo(20, 3)
    ..cubicTo(20, 3, 19, 4, 16, 4)
    ..cubicTo(13, 4, 11, 2, 8, 2)
    ..cubicTo(5, 2, 4, 3, 4, 3)
    ..close()
    ..moveTo(4, 22)
    ..lineTo(4, 15),
  'list-checks': Path()
    ..moveTo(3, 17)
    ..lineTo(5, 19)
    ..lineTo(9, 15)
    ..moveTo(3, 7)
    ..lineTo(5, 9)
    ..lineTo(9, 5)
    ..moveTo(13, 6)
    ..lineTo(21, 6)
    ..moveTo(13, 12)
    ..lineTo(21, 12)
    ..moveTo(13, 18)
    ..lineTo(21, 18),
  'sunrise': Path()
    ..moveTo(12, 2)
    ..lineTo(12, 10)
    ..moveTo(4.93, 10.93)
    ..lineTo(6.34, 12.34)
    ..moveTo(2, 18)
    ..lineTo(4, 18)
    ..moveTo(20, 18)
    ..lineTo(22, 18)
    ..moveTo(19.07, 10.93)
    ..lineTo(17.66, 12.34)
    ..moveTo(22, 22)
    ..lineTo(2, 22)
    ..moveTo(8, 6)
    ..lineTo(12, 2)
    ..lineTo(16, 6)
    ..moveTo(16, 18)
    ..arcToPoint(
      const Offset(8, 18),
      radius: const Radius.elliptical(4, 4),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    ),
  'zap': Path()
    ..moveTo(4, 14)
    ..arcToPoint(
      const Offset(3.22, 12.37),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(13.12, 2.17)
    ..arcToPoint(
      const Offset(13.98, 2.63),
      radius: const Radius.elliptical(0.5, 0.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(12.06, 8.65)
    ..arcToPoint(
      const Offset(13, 10),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(20, 10)
    ..arcToPoint(
      const Offset(20.78, 11.63),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(10.88, 21.83)
    ..arcToPoint(
      const Offset(10.02, 21.37),
      radius: const Radius.elliptical(0.5, 0.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(11.94, 15.35)
    ..arcToPoint(
      const Offset(11, 14),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close(),
  'shield-check': Path()
    ..moveTo(20, 13)
    ..cubicTo(20, 18, 16.5, 20.5, 12.34, 21.95)
    ..arcToPoint(
      const Offset(11.67, 21.94),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..cubicTo(7.5, 20.5, 4, 18, 4, 13)
    ..lineTo(4, 6)
    ..arcToPoint(
      const Offset(5, 5),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..cubicTo(7, 5, 9.5, 3.8, 11.24, 2.28)
    ..arcToPoint(
      const Offset(12.76, 2.28),
      radius: const Radius.elliptical(1.17, 1.17),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..cubicTo(14.51, 3.81, 17, 5, 19, 5)
    ..arcToPoint(
      const Offset(20, 6),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..close()
    ..moveTo(9, 12)
    ..lineTo(11, 14)
    ..lineTo(15, 10),
  'eye': Path()
    ..moveTo(2.062, 12.348)
    ..arcToPoint(
      const Offset(2.062, 11.652),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(21.938, 11.652),
      radius: const Radius.elliptical(10.75, 10.75),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(21.938, 12.348),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(2.062, 12.348),
      radius: const Radius.elliptical(10.75, 10.75),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3)),
  'coins': Path()
    ..addOval(Rect.fromCircle(center: const Offset(8, 8), radius: 6))
    ..moveTo(18.09, 10.37)
    ..arcToPoint(
      const Offset(10.34, 18),
      radius: const Radius.elliptical(6, 6),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..moveTo(7, 6)
    ..lineTo(8, 6)
    ..lineTo(8, 10)
    ..moveTo(16.71, 13.88)
    ..lineTo(17.41, 14.59)
    ..lineTo(14.59, 17.41),
  'mountain-snow': Path()
    ..moveTo(8, 3)
    ..lineTo(12, 11)
    ..lineTo(17, 6)
    ..lineTo(22, 21)
    ..lineTo(2, 21)
    ..lineTo(8, 3)
    ..close()
    ..moveTo(4.14, 15.08)
    ..cubicTo(6.76, 13.51, 9.38, 13.65, 12, 15.5)
    ..cubicTo(14.74, 17.44, 17.49, 17.5, 20.23, 15.69),
  'layout-grid': Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 3, 7, 7),
        const Radius.elliptical(1, 1),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(14, 3, 7, 7),
        const Radius.elliptical(1, 1),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(14, 14, 7, 7),
        const Radius.elliptical(1, 1),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 14, 7, 7),
        const Radius.elliptical(1, 1),
      ),
    ),
  'grid-3x3': Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 3, 18, 18),
        const Radius.elliptical(2, 2),
      ),
    )
    ..moveTo(3, 9)
    ..lineTo(21, 9)
    ..moveTo(3, 15)
    ..lineTo(21, 15)
    ..moveTo(9, 3)
    ..lineTo(9, 21)
    ..moveTo(15, 3)
    ..lineTo(15, 21),
  'sprout': Path()
    ..moveTo(7, 20)
    ..lineTo(17, 20)
    ..moveTo(10, 20)
    ..cubicTo(15.5, 17.5, 10.8, 13.6, 13, 10)
    ..moveTo(9.5, 9.4)
    ..cubicTo(10.6, 10.2, 11.3, 11.6, 11.8, 13.1)
    ..cubicTo(9.8, 13.5, 8.3, 13.5, 7, 12.8)
    ..cubicTo(5.8, 12.2, 4.7, 10.9, 4, 8.6)
    ..cubicTo(6.8, 8.1, 8.4, 8.6, 9.5, 9.4)
    ..close()
    ..moveTo(14.1, 6)
    ..arcToPoint(
      const Offset(13, 10),
      radius: const Radius.elliptical(7, 7),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..cubicTo(14.9, 9.9, 16.3, 9.4, 17.3, 8.6)
    ..cubicTo(18.3, 7.6, 18.9, 6.3, 19, 4)
    ..cubicTo(16.3, 4.1, 15, 5, 14.1, 6)
    ..close(),
  'compass': Path()
    ..moveTo(16.24, 7.76)
    ..lineTo(14.436, 13.171)
    ..arcToPoint(
      const Offset(13.171, 14.436),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(7.76, 16.24)
    ..lineTo(9.564, 10.829)
    ..arcToPoint(
      const Offset(10.829, 9.564),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 10)),
  'castle': Path()
    ..moveTo(22, 20)
    ..lineTo(22, 11)
    ..lineTo(2, 11)
    ..lineTo(2, 20)
    ..arcToPoint(
      const Offset(4, 22),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(20, 22)
    ..arcToPoint(
      const Offset(22, 20),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close()
    ..moveTo(18, 11)
    ..lineTo(18, 4)
    ..lineTo(6, 4)
    ..lineTo(6, 11)
    ..moveTo(15, 22)
    ..lineTo(15, 18)
    ..arcToPoint(
      const Offset(12, 15),
      radius: const Radius.elliptical(3, 3),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(9, 18),
      radius: const Radius.elliptical(3, 3),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(9, 22)
    ..moveTo(22, 11)
    ..lineTo(22, 9)
    ..moveTo(2, 11)
    ..lineTo(2, 9)
    ..moveTo(6, 4)
    ..lineTo(6, 2)
    ..moveTo(18, 4)
    ..lineTo(18, 2)
    ..moveTo(10, 4)
    ..lineTo(10, 2)
    ..moveTo(14, 4)
    ..lineTo(14, 2),
  'timer': Path()
    ..moveTo(10, 2)
    ..lineTo(14, 2)
    ..moveTo(12, 14)
    ..lineTo(15, 11)
    ..addOval(Rect.fromCircle(center: const Offset(12, 14), radius: 8)),
  'check-check': Path()
    ..moveTo(18, 6)
    ..lineTo(7, 17)
    ..lineTo(2, 12)
    ..moveTo(22, 10)
    ..lineTo(14.5, 17.5)
    ..lineTo(13, 16),
  'box': Path()
    ..moveTo(21, 8)
    ..arcToPoint(
      const Offset(20, 6.27),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(13, 2.27)
    ..arcToPoint(
      const Offset(11, 2.27),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(4, 6.27)
    ..arcToPoint(
      const Offset(3, 8),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(3, 16)
    ..arcToPoint(
      const Offset(4, 17.73),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(11, 21.73)
    ..arcToPoint(
      const Offset(13, 21.73),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(20, 17.73)
    ..arcToPoint(
      const Offset(21, 16),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close()
    ..moveTo(3.3, 7)
    ..lineTo(12, 12)
    ..lineTo(20.7, 7)
    ..moveTo(12, 22)
    ..lineTo(12, 12),
  'gauge': Path()
    ..moveTo(12, 14)
    ..lineTo(16, 10)
    ..moveTo(3.34, 19)
    ..arcToPoint(
      const Offset(20.66, 19),
      radius: const Radius.elliptical(10, 10),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    ),
  'medal': Path()
    ..moveTo(7.21, 15)
    ..lineTo(2.66, 7.14)
    ..arcToPoint(
      const Offset(2.79, 4.94),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(4.4, 2.8)
    ..arcToPoint(
      const Offset(6, 2),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(18, 2)
    ..arcToPoint(
      const Offset(19.6, 2.8),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(21.2, 4.94)
    ..arcToPoint(
      const Offset(21.34, 7.14),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(16.79, 15)
    ..moveTo(11, 12)
    ..lineTo(5.12, 2.2)
    ..moveTo(13, 12)
    ..lineTo(18.88, 2.2)
    ..moveTo(8, 7)
    ..lineTo(16, 7)
    ..addOval(Rect.fromCircle(center: const Offset(12, 17), radius: 5))
    ..moveTo(12, 18)
    ..lineTo(12, 16)
    ..lineTo(11.5, 16),
  'route': Path()
    ..addOval(Rect.fromCircle(center: const Offset(6, 19), radius: 3))
    ..moveTo(9, 19)
    ..lineTo(17.5, 19)
    ..arcToPoint(
      const Offset(17.5, 12),
      radius: const Radius.elliptical(3.5, 3.5),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(6.5, 12)
    ..arcToPoint(
      const Offset(6.5, 5),
      radius: const Radius.elliptical(3.5, 3.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(15, 5)
    ..addOval(Rect.fromCircle(center: const Offset(18, 5), radius: 3)),
  'calendar-heart': Path()
    ..moveTo(3, 10)
    ..lineTo(21, 10)
    ..lineTo(21, 6)
    ..arcToPoint(
      const Offset(19, 4),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(5, 4)
    ..arcToPoint(
      const Offset(3, 6),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(3, 20)
    ..arcToPoint(
      const Offset(5, 22),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(12, 22)
    ..moveTo(8, 2)
    ..lineTo(8, 6)
    ..moveTo(16, 2)
    ..lineTo(16, 6)
    ..moveTo(21.29, 14.7)
    ..arcToPoint(
      const Offset(18.64, 14.18),
      radius: const Radius.elliptical(2.43, 2.43),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..cubicTo(18.34, 14.3, 18.07, 14.48, 17.84, 14.71)
    ..lineTo(17.5, 15.05)
    ..lineTo(17.15, 14.71)
    ..arcToPoint(
      const Offset(14.5, 14.18),
      radius: const Radius.elliptical(2.43, 2.43),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..cubicTo(14.2, 14.3, 13.94, 14.48, 13.71, 14.71)
    ..cubicTo(12.76, 15.65, 12.71, 17.24, 13.91, 18.45)
    ..lineTo(17.5, 22)
    ..lineTo(21.1, 18.45)
    ..cubicTo(22.3, 17.24, 22.24, 15.65, 21.29, 14.71)
    ..close(),
  'puzzle': Path()
    ..moveTo(15.39, 4.39)
    ..arcToPoint(
      const Offset(17.07, 3.916),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(20.084, 6.931),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(19.61, 8.611),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21.293, 10.293)
    ..arcToPoint(
      const Offset(21.293, 13.707),
      radius: const Radius.elliptical(2.414, 2.414),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(19.61, 15.39)
    ..arcToPoint(
      const Offset(17.93, 14.916),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(14.916, 17.931),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(15.39, 19.611),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(13.707, 21.293)
    ..arcToPoint(
      const Offset(10.293, 21.293),
      radius: const Radius.elliptical(2.414, 2.414),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(8.61, 19.61)
    ..arcToPoint(
      const Offset(6.93, 20.084),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(3.916, 17.069),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(4.39, 15.389),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(2.707, 13.707)
    ..arcToPoint(
      const Offset(2.707, 10.293),
      radius: const Radius.elliptical(2.414, 2.414),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(4.39, 8.61)
    ..arcToPoint(
      const Offset(6.07, 9.084),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(9.084, 6.069),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(8.61, 4.389),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(10.293, 2.707)
    ..arcToPoint(
      const Offset(13.707, 2.707),
      radius: const Radius.elliptical(2.414, 2.414),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..close(),
  'grid-2x2': Path()
    ..moveTo(12, 3)
    ..lineTo(12, 21)
    ..moveTo(3, 12)
    ..lineTo(21, 12)
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 3, 18, 18),
        const Radius.elliptical(2, 2),
      ),
    ),
  'rocket': Path()
    ..moveTo(4.5, 16.5)
    ..cubicTo(3, 17.76, 2.5, 21.5, 2.5, 21.5)
    ..cubicTo(2.5, 21.5, 6.24, 21, 7.5, 19.5)
    ..cubicTo(8.21, 18.66, 8.2, 17.37, 7.41, 16.59)
    ..arcToPoint(
      const Offset(4.5, 16.5),
      radius: const Radius.elliptical(2.18, 2.18),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close()
    ..moveTo(12, 15)
    ..lineTo(9, 12)
    ..arcToPoint(
      const Offset(11, 8.05),
      radius: const Radius.elliptical(22, 22),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(22, 2),
      radius: const Radius.elliptical(12.88, 12.88),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..cubicTo(22, 4.72, 21.22, 9.5, 16, 13)
    ..arcToPoint(
      const Offset(12, 15),
      radius: const Radius.elliptical(22.35, 22.35),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..close()
    ..moveTo(9, 12)
    ..lineTo(4, 12)
    ..cubicTo(4, 12, 4.55, 8.97, 6, 8)
    ..cubicTo(7.62, 6.92, 11, 8, 11, 8)
    ..moveTo(12, 15)
    ..lineTo(12, 20)
    ..cubicTo(12, 20, 15.03, 19.45, 16, 18)
    ..cubicTo(17.08, 16.38, 16, 13, 16, 13),
  'gem': Path()
    ..moveTo(6, 3)
    ..lineTo(18, 3)
    ..lineTo(22, 9)
    ..lineTo(12, 22)
    ..lineTo(2, 9)
    ..close()
    ..moveTo(11, 3)
    ..lineTo(8, 9)
    ..lineTo(12, 22)
    ..lineTo(16, 9)
    ..lineTo(13, 3)
    ..moveTo(2, 9)
    ..lineTo(22, 9),
  'calendar-days': Path()
    ..moveTo(8, 2)
    ..lineTo(8, 6)
    ..moveTo(16, 2)
    ..lineTo(16, 6)
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 4, 18, 18),
        const Radius.elliptical(2, 2),
      ),
    )
    ..moveTo(3, 10)
    ..lineTo(21, 10)
    ..moveTo(8, 14)
    ..lineTo(8.01, 14)
    ..moveTo(12, 14)
    ..lineTo(12.01, 14)
    ..moveTo(16, 14)
    ..lineTo(16.01, 14)
    ..moveTo(8, 18)
    ..lineTo(8.01, 18)
    ..moveTo(12, 18)
    ..lineTo(12.01, 18)
    ..moveTo(16, 18)
    ..lineTo(16.01, 18),
  'hash': Path()
    ..moveTo(4, 9)
    ..lineTo(20, 9)
    ..moveTo(4, 15)
    ..lineTo(20, 15)
    ..moveTo(10, 3)
    ..lineTo(8, 21)
    ..moveTo(16, 3)
    ..lineTo(14, 21),
  'trending-up': Path()
    ..moveTo(22, 7)
    ..lineTo(13.5, 15.5)
    ..lineTo(8.5, 10.5)
    ..lineTo(2, 17)
    ..moveTo(16, 7)
    ..lineTo(22, 7)
    ..lineTo(22, 13),
  'flame-kindling': Path()
    ..moveTo(12, 2)
    ..cubicTo(13, 5, 14.5, 5.5, 15.5, 6.5)
    ..arcToPoint(
      const Offset(17, 10),
      radius: const Radius.elliptical(5, 5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..arcToPoint(
      const Offset(7, 10),
      radius: const Radius.elliptical(5, 5),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..cubicTo(7, 9.7, 7, 9.4, 7.1, 9.1)
    ..arcToPoint(
      const Offset(10.4, 7.1),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..cubicTo(8, 4.5, 11, 2, 12, 2)
    ..close()
    ..moveTo(5, 22)
    ..lineTo(19, 18)
    ..moveTo(5, 18)
    ..lineTo(19, 22),
  'bot': Path()
    ..moveTo(12, 8)
    ..lineTo(12, 4)
    ..lineTo(8, 4)
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4, 8, 16, 12),
        const Radius.elliptical(2, 2),
      ),
    )
    ..moveTo(2, 14)
    ..lineTo(4, 14)
    ..moveTo(20, 14)
    ..lineTo(22, 14)
    ..moveTo(15, 13)
    ..lineTo(15, 15)
    ..moveTo(9, 13)
    ..lineTo(9, 15),
  'swords': Path()
    ..moveTo(14.5, 17.5)
    ..lineTo(3, 6)
    ..lineTo(3, 3)
    ..lineTo(6, 3)
    ..lineTo(17.5, 14.5)
    ..moveTo(13, 19)
    ..lineTo(19, 13)
    ..moveTo(16, 16)
    ..lineTo(20, 20)
    ..moveTo(19, 21)
    ..lineTo(21, 19)
    ..moveTo(14.5, 6.5)
    ..lineTo(18, 3)
    ..lineTo(21, 3)
    ..lineTo(21, 6)
    ..lineTo(17.5, 9.5)
    ..moveTo(5, 14)
    ..lineTo(9, 18)
    ..moveTo(7, 17)
    ..lineTo(4, 20)
    ..moveTo(3, 19)
    ..lineTo(5, 21),
  'landmark': Path()
    ..moveTo(3, 22)
    ..lineTo(21, 22)
    ..moveTo(6, 18)
    ..lineTo(6, 11)
    ..moveTo(10, 18)
    ..lineTo(10, 11)
    ..moveTo(14, 18)
    ..lineTo(14, 11)
    ..moveTo(18, 18)
    ..lineTo(18, 11)
    ..moveTo(12, 2)
    ..lineTo(20, 7)
    ..lineTo(4, 7)
    ..close(),
  'trophy': Path()
    ..moveTo(6, 9)
    ..lineTo(4.5, 9)
    ..arcToPoint(
      const Offset(4.5, 4),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(6, 4)
    ..moveTo(18, 9)
    ..lineTo(19.5, 9)
    ..arcToPoint(
      const Offset(19.5, 4),
      radius: const Radius.elliptical(2.5, 2.5),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(18, 4)
    ..moveTo(4, 22)
    ..lineTo(20, 22)
    ..moveTo(10, 14.66)
    ..lineTo(10, 17)
    ..cubicTo(10, 17.55, 9.53, 17.98, 9.03, 18.21)
    ..cubicTo(7.85, 18.75, 7, 20.24, 7, 22)
    ..moveTo(14, 14.66)
    ..lineTo(14, 17)
    ..cubicTo(14, 17.55, 14.47, 17.98, 14.97, 18.21)
    ..cubicTo(16.15, 18.75, 17, 20.24, 17, 22)
    ..moveTo(18, 2)
    ..lineTo(6, 2)
    ..lineTo(6, 9)
    ..arcToPoint(
      const Offset(18, 9),
      radius: const Radius.elliptical(6, 6),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(18, 2)
    ..close(),
  'crown': Path()
    ..moveTo(11.562, 3.266)
    ..arcToPoint(
      const Offset(12.438, 3.266),
      radius: const Radius.elliptical(0.5, 0.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(15.39, 8.87)
    ..arcToPoint(
      const Offset(16.906, 9.164),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21.183, 5.5)
    ..arcToPoint(
      const Offset(21.981, 6.019),
      radius: const Radius.elliptical(0.5, 0.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(19.147, 16.265)
    ..arcToPoint(
      const Offset(18.191, 16.999),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(5.81, 16.999)
    ..arcToPoint(
      const Offset(4.853, 16.265),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(2.02, 6.02)
    ..arcToPoint(
      const Offset(2.818, 5.501),
      radius: const Radius.elliptical(0.5, 0.5),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(7.094, 9.165)
    ..arcToPoint(
      const Offset(8.61, 8.871),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close()
    ..moveTo(5, 21)
    ..lineTo(19, 21),
  'chevrons-up': Path()
    ..moveTo(17, 11)
    ..lineTo(12, 6)
    ..lineTo(7, 11)
    ..moveTo(17, 18)
    ..lineTo(12, 13)
    ..lineTo(7, 18),
  'layers': Path()
    ..moveTo(12.83, 2.18)
    ..arcToPoint(
      const Offset(11.17, 2.18),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(2.6, 6.08)
    ..arcToPoint(
      const Offset(2.6, 7.91),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(11.18, 11.82)
    ..arcToPoint(
      const Offset(12.84, 11.82),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21.42, 7.92)
    ..arcToPoint(
      const Offset(21.42, 6.09),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..close()
    ..moveTo(2, 12)
    ..arcToPoint(
      const Offset(2.58, 12.91),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(11.18, 16.82)
    ..arcToPoint(
      const Offset(12.83, 16.82),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21.41, 12.92)
    ..arcToPoint(
      const Offset(22, 12),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..moveTo(2, 17)
    ..arcToPoint(
      const Offset(2.58, 17.91),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(11.18, 21.82)
    ..arcToPoint(
      const Offset(12.83, 21.82),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21.41, 17.92)
    ..arcToPoint(
      const Offset(22, 17),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    ),
  'calendar-range': Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 4, 18, 18),
        const Radius.elliptical(2, 2),
      ),
    )
    ..moveTo(16, 2)
    ..lineTo(16, 6)
    ..moveTo(3, 10)
    ..lineTo(21, 10)
    ..moveTo(8, 2)
    ..lineTo(8, 6)
    ..moveTo(17, 14)
    ..lineTo(11, 14)
    ..moveTo(13, 18)
    ..lineTo(7, 18)
    ..moveTo(7, 14)
    ..lineTo(7.01, 14)
    ..moveTo(17, 18)
    ..lineTo(17.01, 18),
  'handshake': Path()
    ..moveTo(11, 17)
    ..lineTo(13, 19)
    ..arcToPoint(
      const Offset(16, 16),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..moveTo(14, 14)
    ..lineTo(16.5, 16.5)
    ..arcToPoint(
      const Offset(19.5, 13.5),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..lineTo(15.62, 9.62)
    ..arcToPoint(
      const Offset(11.38, 9.62),
      radius: const Radius.elliptical(3, 3),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(10.5, 10.5)
    ..arcToPoint(
      const Offset(7.5, 7.5),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: true,
      clockwise: true,
    )
    ..lineTo(10.31, 4.69)
    ..arcToPoint(
      const Offset(17.37, 3.82),
      radius: const Radius.elliptical(5.79, 5.79),
      rotation: 0,
      largeArc: false,
      clockwise: true,
    )
    ..lineTo(17.84, 4.1)
    ..arcToPoint(
      const Offset(19.26, 4.35),
      radius: const Radius.elliptical(2, 2),
      rotation: 0,
      largeArc: false,
      clockwise: false,
    )
    ..lineTo(21, 4)
    ..moveTo(21, 3)
    ..lineTo(22, 14)
    ..lineTo(20, 14)
    ..moveTo(3, 3)
    ..lineTo(2, 14)
    ..lineTo(8.5, 20.5)
    ..arcToPoint(
      const Offset(11.5, 17.5),
      radius: const Radius.elliptical(1, 1),
      rotation: 0,
      largeArc: true,
      clockwise: false,
    )
    ..moveTo(3, 4)
    ..lineTo(11, 4),
};
