import 'package:material_ui/material_ui.dart';

typedef BadgeTierColors = ({
  Color fill,
  Color border,
  Color glyph,
  Color progress,
});

abstract final class NeuroBadgeTheme {
  static const background = Color(0xFFF1F4FF);
  static const ink = Color(0xFF14204F);
  static const secondaryInk = Color(0xFF2A3766);
  static const muted = Color(0xFF4A5578);
  static const primary = Color(0xFF1F3FBF);
  static const track = Color(0xFFD4DBF2);
  static const pipEmpty = Color(0xFFC3CAE0);
  static const card = Colors.white;
  static const rule = Color(0xFFD9DFF2);
  static const selected = Color(0xFFDCE4FF);
  static const halo = Color(0xFFE4EAFF);
  static const complete = Color(0xFF12703F);
  static const completeFill = Color(0xFFE4F2EB);
  static const remaining = Color(0xFF7A4E00);
  static const nextFill = Color(0xFFFFF6D6);
  static const nextBorder = Color(0xFFE5B93C);
  static const celebration = Color(0xFF3B52B8);
  static const celebrationLight = Color(0xFF5269D1);
  static const celebrationGold = Color(0xFFFFD966);
  static const celebrationText = Color(0xFFF1F4FF);

  static const touchSize = 48.0;
  static const actionHeight = 52.0;
  static const cardRadius = 16.0;
  static const gutter = 20.0;
  static const maxContentWidth = 640.0;

  static const locked = (
    fill: Color(0xFFE3E7EF),
    border: Color(0xFF9AA3B5),
    glyph: Color(0xFF7B8499),
    progress: primary,
  );
  static const bronze = (
    fill: Color(0xFFD9904F),
    border: Color(0xFF8F5424),
    glyph: Color(0xFF4A2406),
    progress: Color(0xFFD9904F),
  );
  static const silver = (
    fill: Color(0xFFBAC4D1),
    border: Color(0xFF667386),
    glyph: Color(0xFF27313F),
    progress: Color(0xFF8A97A8),
  );
  static const silverHighlight = Color(0xFFF4F8FF);
  static const goldFill = Color(0xFFF4BE2C);
  static const goldBorder = Color(0xFFA87400);
  static const gold = (
    fill: goldFill,
    border: goldBorder,
    glyph: Color(0xFF4F3200),
    progress: Color(0xFFE5A91A),
  );

  static BadgeTierColors tier(int tier) => switch (tier) {
    1 => bronze,
    2 => silver,
    3 => gold,
    _ => locked,
  };
}
