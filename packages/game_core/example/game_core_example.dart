import 'package:game_core/game_core.dart';

void main() {
  // 10 board categories shared by 5 players: each picks 2.
  print(categoryPickQuota(board: true, categoryCount: 10, players: 5));
}
