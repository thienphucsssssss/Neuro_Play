import 'caro_ai.dart';
import 'caro_board.dart';

enum CaroReviewReason {
  missedWin('Bỏ lỡ nước thắng ngay'),
  missedBlock('Bỏ lỡ nước chặn');

  const CaroReviewReason(this.label);
  final String label;
}

typedef CaroFinding = ({
  int ply,
  CaroReviewReason reason,
  int playedCell,
  int suggestedCell,
});

List<int> _winningCells(CaroBoard board, CaroMark mark) => [
  for (var index = 0; index < CaroBoard.cellCount; index++)
    if (board.isEmpty(index) &&
        CaroBoard.runsThrough(
          board.cells,
          index,
          mark,
        ).any((run) => run.before + run.after + 1 >= 5))
      index,
];

List<CaroFinding> analyzeCaro(List<CaroMove> moves) {
  final missedWins =
      <({CaroBoard board, int ply, int played, List<int> wins})>[];
  final missedBlocks = <CaroFinding>[];
  var board = CaroBoard.empty();
  for (final (offset, move) in moves.indexed) {
    final after = board.place(move.index, move.mark);
    if (after == null ||
        after.winningLine(move.index).isNotEmpty ||
        after.full) {
      break;
    }
    if (move.mark == CaroMark.x) {
      final wins = _winningCells(board, CaroMark.x);
      if (wins.isNotEmpty) {
        missedWins.add((
          board: board,
          ply: offset + 1,
          played: move.index,
          wins: wins,
        ));
        if (missedWins.length == 3) break;
      } else if (missedBlocks.length < 3) {
        // Placing X can only remove an O winning cell. One block can cover one winning cell.
        final threats = _winningCells(board, CaroMark.o);
        if (threats.length == 1 && threats.single != move.index) {
          missedBlocks.add((
            ply: offset + 1,
            reason: CaroReviewReason.missedBlock,
            playedCell: move.index,
            suggestedCell: threats.single,
          ));
        }
      }
    }
    board = after;
  }
  return [
    for (final finding in missedWins)
      (
        ply: finding.ply,
        reason: CaroReviewReason.missedWin,
        playedCell: finding.played,
        suggestedCell: finding.wins.length == 1
            ? finding.wins.single
            : chooseCaroMove((
                    board: CaroBoard.fromCells(
                      finding.board.cells.map((mark) => mark?.opponent),
                    ),
                    difficulty: CaroDifficulty.hard,
                  ), rootCandidates: finding.wins) ??
                  finding.wins.first,
      ),
    ...missedBlocks.take(3 - missedWins.length),
  ];
}
