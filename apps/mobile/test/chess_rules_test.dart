import 'package:chess/chess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Akwaaba Chess rules engine', () {
    test('starts with twenty legal moves', () {
      final game = Chess();
      expect(game.moves(), hasLength(20));
    });

    test('accepts legal moves and updates turn', () {
      final game = Chess();
      game.move('e4');
      game.move('e5');
      expect(game.turn, 'w');
      expect(game.getHistory(), ['e4', 'e5']);
    });

    test('rejects an illegal move', () {
      final game = Chess();
      expect(() => game.move('e5'), throwsA(anything));
      expect(game.fen, Chess().fen);
    });

    test('detects checkmate', () {
      final game = Chess();
      for (final move in ['f3', 'e5', 'g4', 'Qh4#']) {
        game.move(move);
      }
      expect(game.in_checkmate, isTrue);
    });
  });
}
