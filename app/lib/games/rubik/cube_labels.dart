import 'package:material_ui/material_ui.dart';

import 'cube.dart';

String cubeMoveDescription(CubeMove move) =>
    'Xoay mặt ${move.face.label.toLowerCase()} ${switch (move.turns) {
      2 => '180°',
      3 => 'ngược chiều kim đồng hồ',
      _ => 'theo chiều kim đồng hồ',
    }} khi nhìn thẳng vào mặt đó.';

extension CubeFaceLabels on CubeFace {
  String get colorLabel => switch (this) {
    CubeFace.u => 'Trắng',
    CubeFace.r => 'Đỏ',
    CubeFace.f => 'Xanh lá',
    CubeFace.d => 'Vàng',
    CubeFace.l => 'Cam',
    CubeFace.b => 'Xanh dương',
  };

  Color get color => switch (this) {
    CubeFace.u => const Color(0xfff5f2e9),
    CubeFace.r => const Color(0xffb62d3a),
    CubeFace.f => const Color(0xff227153),
    CubeFace.d => const Color(0xffedcb40),
    CubeFace.l => const Color(0xffec8240),
    CubeFace.b => const Color(0xff295bac),
  };

  CubeFace get topNeighbor => switch (this) {
    CubeFace.u => CubeFace.b,
    CubeFace.d => CubeFace.f,
    _ => CubeFace.u,
  };

  CubeFace get rightNeighbor => switch (this) {
    CubeFace.u || CubeFace.f || CubeFace.d => CubeFace.r,
    CubeFace.r => CubeFace.b,
    CubeFace.l => CubeFace.f,
    CubeFace.b => CubeFace.l,
  };
}
