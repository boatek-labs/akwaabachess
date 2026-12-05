import 'package:chess/chess.dart' as rules;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_profile_page.dart';
import 'online_chess_page.dart';
import 'feature_hub_page.dart';
// Flutter's Material library remains the supported Flutter UI entry point.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() => runApp(const AkwaabaChessApp());

const ink = Color(0xFF171717);
const paper = Color(0xFFF7F6F2);
const red = Color(0xFFCE2B37);
const gold = Color(0xFFE5B72F);
const green = Color(0xFF16834A);
const lightSquare = Color(0xFFECE7D9);
const darkSquare = Color(0xFF7C806E);

class AkwaabaChessApp extends StatelessWidget {
  const AkwaabaChessApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Akwaaba Chess',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.light,
          scaffoldBackgroundColor: paper,
          colorScheme: ColorScheme.fromSeed(seedColor: red, brightness: Brightness.light),
          useMaterial3: true,
          fontFamily: 'Roboto',
          appBarTheme: const AppBarTheme(backgroundColor: paper, foregroundColor: ink, elevation: 0),
        ),
        home: const ChessHomePage(),
      );
}

class ChessHomePage extends StatefulWidget {
  const ChessHomePage({super.key});

  @override
  State<ChessHomePage> createState() => _ChessHomePageState();
}

class _ChessHomePageState extends State<ChessHomePage> {
  rules.Chess game = rules.Chess();
  String? selected;
  List<String> targets = [];
  bool flipped = false;
  bool vsComputer = false;
  bool computerThinking = false;
  bool _recordedCurrentGame = false;
  final List<String> moveLog = [];

  static const symbols = {
    'K': '♔', 'Q': '♕', 'R': '♖', 'B': '♗', 'N': '♘', 'P': '♙',
    'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟',
  };

  List<List<String>> get board {
    final rows = game.fen.split(' ').first.split('/');
    return rows.map((row) {
      final cells = <String>[];
      for (final char in row.split('')) {
        final empty = int.tryParse(char);
        if (empty != null) {
          cells.addAll(List.filled(empty, ''));
        } else {
          cells.add(char);
        }
      }
      return cells;
    }).toList();
  }

  String get status {
    if (game.in_checkmate) return 'Checkmate — ${game.turn == rules.Color.WHITE ? 'Black' : 'White'} wins';
    if (game.in_stalemate) return 'Draw by stalemate';
    if (game.in_draw) return 'Game drawn';
    if (game.in_check) return '${game.turn == rules.Color.WHITE ? 'White' : 'Black'} is in check';
    return '${game.turn == rules.Color.WHITE ? 'White' : 'Black'} to move';
  }

  Future<void> tapSquare(int row, int col) async {
    if (game.game_over) return;
    final actualRow = flipped ? 7 - row : row;
    final actualCol = flipped ? 7 - col : col;
    final square = '${String.fromCharCode(97 + actualCol)}${8 - actualRow}';
    final current = board[actualRow][actualCol];

    if (selected != null && targets.contains(square)) {
      final move = <String, String>{'from': selected!, 'to': square};
      if (current.toLowerCase() == 'p' && (square.endsWith('8') || square.endsWith('1'))) {
        final choice = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Promote pawn'),
            content: const Text('Choose the piece your pawn becomes.'),
            actions: [
              for (final option in const [('q', 'Queen'), ('r', 'Rook'), ('b', 'Bishop'), ('n', 'Knight')])
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, option.$1),
                  child: Text(option.$2),
                ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        move['promotion'] = choice;
      }
      try {
        final legalMove = game.moves({'square': selected, 'verbose': true})
            .cast<Map>()
            .firstWhere((candidate) => candidate['to'] == square);
        final san = legalMove['san']?.toString() ?? '$selected-$square';
        final result = game.move(move);
        if (result) moveLog.add(san);
      } catch (_) {
        // An invalid move is simply ignored; the engine remains authoritative.
      }
      setState(() { selected = null; targets = []; });
      if (game.game_over) await _saveOfflineResult();
      if (vsComputer && !game.game_over && game.turn == rules.Color.BLACK) {
        await _playComputerMove();
      }
      return;
    }

    if (current.isNotEmpty && ((game.turn == rules.Color.WHITE && current == current.toUpperCase()) ||
        (game.turn == rules.Color.BLACK && current == current.toLowerCase()))) {
      final legal = game.moves({'square': square, 'verbose': true});
      setState(() {
        selected = square;
        targets = legal.map((move) => (move as Map)['to'].toString()).toList();
      });
    } else {
      setState(() { selected = null; targets = []; });
    }
  }

  void resetGame() => setState(() {
        game = rules.Chess();
        selected = null;
        targets = [];
        moveLog.clear();
        computerThinking = false;
        _recordedCurrentGame = false;
      });

  double _evaluate(rules.Chess position) {
    const values = {'p': 100, 'n': 320, 'b': 330, 'r': 500, 'q': 900, 'k': 20000};
    var score = 0.0;
    final rows = position.fen.split(' ').first.split('/');
    for (var r = 0; r < rows.length; r++) {
      for (final ch in rows[r].split('')) {
        final empty = int.tryParse(ch);
        if (empty != null) continue;
        final value = (values[ch.toLowerCase()] ?? 0).toDouble();
        score += ch == ch.toUpperCase() ? value : -value;
      }
    }
    if (position.in_checkmate) {
      return position.turn == rules.Color.WHITE ? -100000 : 100000;
    }
    return score;
  }

  double _search(rules.Chess position, int depth, double alpha, double beta) {
    if (depth == 0 || position.game_over) return _evaluate(position);
    final moves = position.moves({'verbose': true}).cast<Map>();
    if (moves.isEmpty) return _evaluate(position);
    final maximizing = position.turn == rules.Color.WHITE;
    var best = maximizing ? -double.infinity : double.infinity;
    for (final move in moves) {
      final next = (rules.Chess()..load(position.fen));
      next.move({'from': move['from'], 'to': move['to'], if (move['promotion'] != null) 'promotion': move['promotion']});
      final score = _search(next, depth - 1, alpha, beta);
      if (maximizing) {
        if (score > best) best = score;
        if (best > alpha) alpha = best;
      } else {
        if (score < best) best = score;
        if (best < beta) beta = best;
      }
      if (beta <= alpha) break;
    }
    return best;
  }

  Future<void> _playComputerMove() async {
    if (!vsComputer || game.game_over || game.turn != rules.Color.BLACK) return;
    setState(() => computerThinking = true);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    final moves = game.moves({'verbose': true}).cast<Map>();
    if (moves.isNotEmpty) {
      Map? bestMove;
      var bestScore = double.infinity;
      for (final move in moves) {
        final next = (rules.Chess()..load(game.fen));
        next.move({'from': move['from'], 'to': move['to'], if (move['promotion'] != null) 'promotion': move['promotion']});
        final score = _search(next, 2, -double.infinity, double.infinity);
        if (score < bestScore) { bestScore = score; bestMove = move; }
      }
      if (bestMove != null && mounted) {
        final san = bestMove['san']?.toString() ?? '${bestMove['from']}-${bestMove['to']}';
        game.move({'from': bestMove['from'], 'to': bestMove['to'], if (bestMove['promotion'] != null) 'promotion': bestMove['promotion']});
        moveLog.add(san);
      }
    }
    if (game.game_over) await _saveOfflineResult();
    if (mounted) setState(() => computerThinking = false);
  }

  Future<void> _saveOfflineResult() async {
    if (_recordedCurrentGame) return;
    _recordedCurrentGame = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('local_match_history') ?? '[]';
    List<Map<String,dynamic>> history;
    try { history = List<Map<String,dynamic>>.from((jsonDecode(raw) as List).map((e)=>Map<String,dynamic>.from(e))); }
    catch (_) { history = []; }
    String result = 'draw';
    if (game.in_checkmate) {
      final whiteWon = game.turn == rules.Color.BLACK;
      result = vsComputer ? (whiteWon ? 'win' : 'loss') : 'completed';
    }
    history.insert(0, {
      'title': vsComputer ? 'Vs Computer' : 'Local two-player',
      'result': result,
      'date': DateTime.now().toLocal().toString().split('.').first,
      'pgn': game.pgn,
    });
    if (history.length > 100) history = history.take(100).toList();
    await prefs.setString('local_match_history', jsonEncode(history));
  }

  void undoMove() {
    if (moveLog.isEmpty) return;
    setState(() {
      game.undo();
      moveLog.removeLast();
      selected = null;
      targets = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final cells = board;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Row(children: [
          Icon(Icons.workspace_premium, color: gold, size: 26),
          SizedBox(width: 9),
          Text('AKWAABA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
          SizedBox(width: 6),
          Text('CHESS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: red, letterSpacing: 2)),
        ]),
        actions: [IconButton(tooltip: 'Flip board', onPressed: () => setState(() => flipped = !flipped), icon: const Icon(Icons.flip))],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                children: [
                  Row(children: [
                    Expanded(child: TextButton.icon(
                      onPressed: () => setState(() { vsComputer = !vsComputer; resetGame(); }),
                      icon: Icon(vsComputer ? Icons.smart_toy : Icons.people_outline, size: 16),
                      label: Text(vsComputer ? 'VS COMPUTER' : 'TWO PLAYERS'),
                    )),
                    if (computerThinking) const Text('Computer thinking…', style: TextStyle(fontSize: 11, color: Colors.black54)),
                  ]),
                  Row(children: [
                    Container(width: 9, height: 9, decoration: const BoxDecoration(color: green, shape: BoxShape.circle)),
                    const SizedBox(width: 9),
                    Expanded(child: Text(status, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                    const Text('OFFLINE GAME', style: TextStyle(fontSize: 9, letterSpacing: 1.2, color: Colors.black54, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: ink,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF343434), width: 1),
                            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 22, offset: Offset(0, 10))],
                          ),
                          child: Column(
                            children: List.generate(8, (displayRow) {
                              final row = flipped ? 7 - displayRow : displayRow;
                              return Expanded(
                                child: Row(
                                  children: List.generate(8, (displayCol) {
                                    final col = flipped ? 7 - displayCol : displayCol;
                                    final piece = cells[row][col];
                                    final square = '${String.fromCharCode(97 + col)}${8 - row}';
                                    final isSelected = selected == square;
                                    final isTarget = targets.contains(square);
                                    final isWhite = piece.isNotEmpty && piece == piece.toUpperCase();
                                    final isLight = (row + col).isEven;
                                    return Expanded(
                                      child: GestureDetector(
                                        onTap: () => tapSquare(displayRow, displayCol),
                                        child: Semantics(
                                          label: '${String.fromCharCode(97 + col)} ${8 - row} ${piece.isEmpty ? 'empty' : piece}',
                                          button: true,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFFE5B72F) : (isLight ? const Color(0xFFF0EBDD) : const Color(0xFF78816D)),
                                              border: isTarget ? Border.all(color: const Color(0xFFB5D8A5), width: 2) : null,
                                            ),
                                            child: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                if (isTarget && piece.isEmpty) Container(width: 13, height: 13, decoration: BoxDecoration(color: const Color(0xFF244D35).withValues(alpha: 0.55), shape: BoxShape.circle)),
                                                if (isTarget && piece.isNotEmpty) Container(width: 34, height: 34, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF244D35), width: 3))),
                                                if (piece.isNotEmpty) Text(symbols[piece] ?? '', style: TextStyle(
                                                  fontSize: 36,
                                                  height: 1,
                                                  color: isWhite ? const Color(0xFFFFFEF8) : const Color(0xFF171A17),
                                                  shadows: const [Shadow(color: Color(0x66000000), blurRadius: 2, offset: Offset(0, 1))],
                                                )),
                                                if (displayCol == 0) Positioned(left: 3, top: 2, child: Text('${8 - row}', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: isLight ? const Color(0xFF78816D) : const Color(0xFFF0EBDD)))),
                                                if (displayRow == 7) Positioned(right: 3, bottom: 1, child: Text(String.fromCharCode(97 + col), style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: isLight ? const Color(0xFF78816D) : const Color(0xFFF0EBDD)))),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: _ActionButton(icon: Icons.undo, label: 'Undo', onTap: undoMove)),
                    const SizedBox(width: 10),
                    Expanded(child: _ActionButton(icon: Icons.refresh, label: 'New game', onTap: resetGame, primary: true)),
                  ]),
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnlineChessPage())),
                    icon: const Icon(Icons.public), label: const Text('Online play · Rankings · Friends'),
                    style: OutlinedButton.styleFrom(foregroundColor: ink, side: const BorderSide(color: gold), padding: const EdgeInsets.symmetric(vertical: 13)),
                  )),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocalProfilePage())),
                    icon: const Icon(Icons.person_outline), label: const Text('My profile · Match history'),
                    style: TextButton.styleFrom(foregroundColor: red, padding: const EdgeInsets.symmetric(vertical: 12)),
                  )),
                  const SizedBox(height: 4),
                  SizedBox(width: double.infinity, child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeatureHubPage())),
                    icon: const Icon(Icons.explore_outlined), label: const Text('Academy · Puzzles · Competitions'),
                    style: TextButton.styleFrom(foregroundColor: green, padding: const EdgeInsets.symmetric(vertical: 12)),
                  )),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE8E6E2)), borderRadius: BorderRadius.circular(8)),
                    child: Row(children: [
                      const Icon(Icons.history, size: 17, color: Colors.black54),
                      const SizedBox(width: 9),
                      Expanded(child: Text(moveLog.isEmpty ? 'Your moves will appear here.' : moveLog.join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.black87))),
                    ]),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 13),
                    child: Text('Two players · One device · No internet required', style: TextStyle(fontSize: 10, color: Colors.black54)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.onTap, this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 17),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          backgroundColor: primary ? ink : Colors.white,
          foregroundColor: primary ? Colors.white : ink,
          side: BorderSide(color: primary ? ink : const Color(0xFFDDDBD5)),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      );
}
