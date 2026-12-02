import 'cube.dart';

abstract interface class CubeSolveApi {
  Future<List<CubeMove>> solveCube(String accessToken, CubeState cube);
}
