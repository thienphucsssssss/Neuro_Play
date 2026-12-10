/// Kociemba face order. Each face is read left to right, top to bottom.
enum CubeFace {
  u('U', 'Trên'),
  r('R', 'Phải'),
  f('F', 'Trước'),
  d('D', 'Dưới'),
  l('L', 'Trái'),
  b('B', 'Sau');

  const CubeFace(this.letter, this.label);
  final String letter;
  final String label;

  int get centerIndex => index * 9 + 4;
  CubeFace get opposite => values[(index + 3) % values.length];

  static CubeFace? fromLetter(String letter) => _facesByLetter[letter];
  static final _facesByLetter = {for (final face in values) face.letter: face};
}

typedef CubeVector = ({int x, int y, int z});
typedef CubeSticker = ({CubeVector point, CubeVector normal});

final class CubeMove {
  const CubeMove(this.face, {this.turns = 1})
    : assert(turns >= 1 && turns <= 3),
      slice = null;

  const CubeMove._slice(this.face, this.slice, this.turns);

  factory CubeMove.parse(String token) {
    final match = _notation.firstMatch(token);
    if (match == null || match[0] != token) {
      throw FormatException('Invalid cube move', token);
    }
    final letter = match[1]!;
    final turns = switch (match[2]) {
      '2' => 2,
      "'" => 3,
      _ => 1,
    };
    final axis = _sliceAxes[letter];
    return axis == null
        ? CubeMove(CubeFace.fromLetter(letter)!, turns: turns)
        : CubeMove._slice(axis, letter, turns);
  }

  static final _notation = RegExp(r'''^([URFDLBMES])([2']?)$''');
  static const _sliceAxes = {'M': CubeFace.l, 'E': CubeFace.d, 'S': CubeFace.f};
  final CubeFace face;
  final int turns;
  final String? slice;

  CubeMove get inverse => slice == null
      ? CubeMove(face, turns: 4 - turns)
      : CubeMove._slice(face, slice, 4 - turns);

  @override
  String toString() =>
      '${slice ?? face.letter}${switch (turns) {
        2 => '2',
        3 => "'",
        _ => '',
      }}';
}

final class CubeState {
  CubeState._(Iterable<CubeFace> stickers)
    : stickers = List.unmodifiable(stickers);

  factory CubeState.parse(String facelets) {
    if (facelets.length != 54) {
      throw const FormatException('Expected 54 facelets');
    }
    final stickers = <CubeFace>[];
    final counts = List<int>.filled(6, 0);
    for (final letter in facelets.split('')) {
      final face = CubeFace.fromLetter(letter);
      if (face == null) throw FormatException('Invalid facelet', letter);
      stickers.add(face);
      counts[face.index]++;
    }
    if (CubeFace.values.any(
      (face) => counts[face.index] != 9 || stickers[face.centerIndex] != face,
    )) {
      throw const FormatException('Invalid facelet counts or centers');
    }
    return CubeState._(stickers);
  }

  static const solvedFacelets =
      'UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB';
  static final solved = CubeState.parse(solvedFacelets);
  final List<CubeFace> stickers;

  String get facelets => stickers.map((face) => face.letter).join();
  bool get isSolved => facelets == solvedFacelets;

  CubeState apply(CubeMove move) {
    if (move.slice != null) {
      // Remove the rigid rotation of the centers to keep Kociemba face order.
      return apply(CubeMove(move.face, turns: 4 - move.turns))
          .apply(CubeMove(move.face.opposite, turns: move.turns));
    }
    final destinations = _turns[move.face]!;
    var current = stickers;
    for (var turn = 0; turn < move.turns; turn++) {
      final next = List<CubeFace>.of(current);
      for (var i = 0; i < 54; i++) {
        next[destinations[i]] = current[i];
      }
      current = next;
    }
    return CubeState._(current);
  }

  CubeState applyAll(Iterable<CubeMove> moves) =>
      moves.fold(this, (state, move) => state.apply(move));

  /// Width points right, height up, and depth faces the viewer of F.
  /// Row 1 of U borders B. Row 1 of D borders F. The other top rows border U.
  static final geometry = List<CubeSticker>.unmodifiable([
    for (final face in CubeFace.values)
      for (var row = 0; row < 3; row++)
        for (var column = 0; column < 3; column++)
          (
            point: switch (face) {
              CubeFace.u => (x: column - 1, y: 1, z: row - 1),
              CubeFace.r => (x: 1, y: 1 - row, z: 1 - column),
              CubeFace.f => (x: column - 1, y: 1 - row, z: 1),
              CubeFace.d => (x: column - 1, y: -1, z: 1 - row),
              CubeFace.l => (x: -1, y: 1 - row, z: column - 1),
              CubeFace.b => (x: 1 - column, y: 1 - row, z: -1),
            },
            normal: _normal(face),
          ),
  ]);

  static final _turns = {
    for (final face in CubeFace.values)
      face: [
        for (final sticker in geometry)
          geometry.indexOf(_rotateSticker(sticker, _normal(face))),
      ],
  };

  static CubeVector _normal(CubeFace face) => switch (face) {
    CubeFace.u => (x: 0, y: 1, z: 0),
    CubeFace.r => (x: 1, y: 0, z: 0),
    CubeFace.f => (x: 0, y: 0, z: 1),
    CubeFace.d => (x: 0, y: -1, z: 0),
    CubeFace.l => (x: -1, y: 0, z: 0),
    CubeFace.b => (x: 0, y: 0, z: -1),
  };

  static CubeSticker _rotateSticker(CubeSticker sticker, CubeVector axis) {
    final point = sticker.point;
    if (axis.x * point.x + axis.y * point.y + axis.z * point.z != 1) {
      return sticker;
    }
    return (point: _rotate(point, axis), normal: _rotate(sticker.normal, axis));
  }

  // A clockwise turn around the outward normal is a negative right-hand quarter turn.
  static CubeVector _rotate(CubeVector v, CubeVector a) {
    final dot = v.x * a.x + v.y * a.y + v.z * a.z;
    return (
      x: dot * a.x - a.y * v.z + a.z * v.y,
      y: dot * a.y - a.z * v.x + a.x * v.z,
      z: dot * a.z - a.x * v.y + a.y * v.x,
    );
  }
}
