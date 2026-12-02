import 'cube.dart';

typedef RequestCubeSolution = Future<List<CubeMove>> Function(CubeState cube);

abstract interface class CubeSolveApi {
  Future<List<CubeMove>> solveCube(String accessToken, CubeState cube);
}
