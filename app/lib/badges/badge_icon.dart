import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'badge_theme.dart';

part 'badge_glyphs.dart';

class BadgeIcon extends StatelessWidget {
  const BadgeIcon({
    required this.icon,
    required this.tier,
    this.size = 84,
    this.skeleton = false,
    super.key,
  });

  final String icon;
  final int tier;
  final double size;
  final bool skeleton;

  @override
  Widget build(BuildContext context) {
    _registerLucideLicenses();
    return CustomPaint(
      size: Size.square(size),
      painter: _BadgePainter(tier: tier, icon: icon, skeleton: skeleton),
    );
  }
}

bool _registeredLucideLicenses = false;

void _registerLucideLicenses() {
  if (_registeredLucideLicenses) return;
  _registeredLucideLicenses = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Lucide',
    ], await rootBundle.loadString('assets/badges/LICENSE-LUCIDE.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Feather',
    ], await rootBundle.loadString('assets/badges/LICENSE-FEATHER.txt'));
  });
}

Path _hexagon(List<Offset> vertices) => Path()..addPolygon(vertices, true);

final _outerHexagon = _hexagon(const [
  Offset(50, 4),
  Offset(90, 27),
  Offset(90, 73),
  Offset(50, 96),
  Offset(10, 73),
  Offset(10, 27),
]);
final _innerHexagon = _hexagon(const [
  Offset(50, 14),
  Offset(81, 32),
  Offset(81, 68),
  Offset(50, 86),
  Offset(19, 68),
  Offset(19, 32),
]);

final _dashedHexagon = _dashOutline(_outerHexagon);

Path _dashOutline(Path outline) {
  final dashed = Path();
  for (final contour in outline.computeMetrics()) {
    for (double distance = 0; distance < contour.length; distance += 9) {
      dashed.addPath(contour.extractPath(distance, distance + 5), Offset.zero);
    }
  }
  return dashed;
}

class _BadgePainter extends CustomPainter {
  const _BadgePainter({
    required this.tier,
    required this.icon,
    required this.skeleton,
  });

  final int tier;
  final String icon;
  final bool skeleton;

  @override
  void paint(Canvas canvas, Size size) {
    final palette = NeuroBadgeTheme.tier(tier);
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawPath(
      _outerHexagon,
      Paint()..color = skeleton ? NeuroBadgeTheme.track : palette.fill,
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        tier == 0 ? _dashedHexagon : _outerHexagon,
        stroke
          ..color = skeleton ? NeuroBadgeTheme.rule : palette.border
          ..strokeWidth = tier == 2 ? 5 : 4,
      )
      ..drawPath(
        _innerHexagon,
        stroke
          ..color = tier == 2
              ? NeuroBadgeTheme.silverHighlight
              : NeuroBadgeTheme.card.withValues(alpha: 0.55)
          ..strokeWidth = tier == 2 ? 3 : 2,
      )
      ..translate(29, 29)
      ..scale(1.75);

    if (skeleton) {
      canvas.restore();
      return;
    }

    canvas.drawPath(
      _lucideBadgePaths[icon] ?? _lucideBadgePaths['medal']!,
      stroke
        ..color = palette.glyph
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BadgePainter oldDelegate) =>
      tier != oldDelegate.tier ||
      icon != oldDelegate.icon ||
      skeleton != oldDelegate.skeleton;
}
