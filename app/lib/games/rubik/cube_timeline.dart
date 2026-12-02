import 'cube.dart';

final class CubeTimeline {
  CubeTimeline(CubeState initial, List<CubeMove> moves)
    : moves = List.unmodifiable(moves),
      states = List.unmodifiable(_states(initial, moves));

  final List<CubeMove> moves;
  final List<CubeState> states;

  static Iterable<CubeState> _states(
    CubeState state,
    List<CubeMove> moves,
  ) sync* {
    yield state;
    for (final move in moves) {
      state = state.apply(move);
      yield state;
    }
  }

  CubeMove turnBetween(int current, int target) {
    if (target == current + 1) return moves[current];
    if (target == current - 1) return moves[target].inverse;
    throw ArgumentError('Playback requires an adjacent step');
  }
}
