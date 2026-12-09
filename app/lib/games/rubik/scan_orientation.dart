import 'cube.dart';
import 'cube_labels.dart';

enum CubeScanTurn {
  left('Xoay cả khối sang trái'),
  right('Xoay cả khối sang phải'),
  up('Nghiêng cả khối lên'),
  down('Nghiêng cả khối xuống');

  const CubeScanTurn(this.label);
  final String label;
}

typedef ScanPose = ({CubeFace front, CubeFace top, CubeFace right});

CubeFace _opposite(CubeFace face) =>
    CubeFace.values[(face.index + 3) % CubeFace.values.length];

extension CubeScanPose on ScanPose {
  static ScanPose forFace(CubeFace face) =>
      (front: face, top: face.topNeighbor, right: face.rightNeighbor);

  ScanPose turn(CubeScanTurn move) => switch (move) {
    CubeScanTurn.left => (front: right, top: top, right: _opposite(front)),
    CubeScanTurn.right => (front: _opposite(right), top: top, right: front),
    CubeScanTurn.up => (front: _opposite(top), top: front, right: right),
    CubeScanTurn.down => (front: top, top: _opposite(front), right: right),
  };
}

class CubeScanStep {
  const CubeScanStep(this.pose, this.next);

  final ScanPose pose;
  final CubeScanTurn? next;

  int canonicalCell(int cell) {
    final canonical = CubeScanPose.forFace(pose.front);
    final row = cell ~/ 3;
    final col = cell % 3;
    // The solver expects each photo in its canonical orientation.
    if (pose.top == canonical.top) return cell;
    if (pose.top == canonical.right) return col * 3 + 2 - row;
    if (pose.top == _opposite(canonical.top)) return 8 - cell;
    return (2 - col) * 3 + row;
  }
}

final cubeScanSteps = _steps();

List<CubeScanStep> _steps() {
  var pose = CubeScanPose.forFace(CubeFace.u);
  final steps = <CubeScanStep>[];
  for (final turn in const [
    CubeScanTurn.up,
    CubeScanTurn.left,
    CubeScanTurn.up,
    CubeScanTurn.left,
    CubeScanTurn.up,
  ]) {
    steps.add(CubeScanStep(pose, turn));
    pose = pose.turn(turn);
  }
  steps.add(CubeScanStep(pose, null));
  return List.unmodifiable(steps);
}

int cubeScanNumber(CubeFace position) =>
    cubeScanSteps.indexWhere((step) => step.pose.front == position) + 1;
