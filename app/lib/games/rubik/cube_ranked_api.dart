import 'cube.dart';

abstract interface class CubeRankedApi {
  Future<CubeRankedRound> startCube(String token);
  Future<CubeRankedRound> readCube(String token, String id);
  Future<CubeRankedRound> turnCube(
    String token,
    String id,
    int moveNo,
    CubeMove move,
  );
  Future<CubeRankedRound> hintCube(String token, String id, int moveNo);
}

typedef CubeRankedResult = ({
  int score,
  int durationSec,
  int moveCount,
  int hintsUsed,
});

final class CubeRankedRound {
  const CubeRankedRound({
    required this.sessionId,
    required this.board,
    required this.moveNo,
    required this.hintsUsed,
    required this.elapsed,
    this.hint,
    this.result,
  });

  factory CubeRankedRound.fromJson(Map<String, dynamic> json) {
    try {
      final result = json['result'] as Map<String, dynamic>?;
      final hint = json['hintMove'] as String?;
      return CubeRankedRound(
        sessionId: json['sessionId'] as String,
        board: CubeState.parse(json['facelets'] as String),
        moveNo: json['moveNo'] as int,
        hintsUsed: json['hintsUsed'] as int,
        elapsed: DateTime.parse(json['serverNow'] as String)
            .difference(DateTime.parse(json['startedAt'] as String)),
        hint: hint == null ? null : CubeMove.parse(hint),
        result: result == null
            ? null
            : (
                score: result['score'] as int,
                durationSec: result['durationSec'] as int,
                moveCount: result['moveCount'] as int,
                hintsUsed: result['hintsUsed'] as int,
              ),
      );
    } on TypeError {
      throw const FormatException('Invalid ranked cube response');
    }
  }

  final String sessionId;
  final CubeState board;
  final int moveNo;
  final int hintsUsed;
  final Duration elapsed;
  final CubeMove? hint;
  final CubeRankedResult? result;
}
