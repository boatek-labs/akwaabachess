import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:chess/chess.dart' as chess;
import 'player_directory_page.dart';
import 'tournament_detail_page.dart';

const _api = 'https://akwaaba-chess-api.onrender.com';
const _ink = Color(0xFF171717);
const _gold = Color(0xFFE5B72F);
const _red = Color(0xFFCE2B37);
const _green = Color(0xFF16834A);

class FeatureHubPage extends StatelessWidget {
  const FeatureHubPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('EXPLORE AKWAABA')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Build your game.', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: _ink)),
      const SizedBox(height: 6),
      const Text('Learn, solve, compete and follow chess across Ghana.', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 28),
      _FeatureLink(icon: Icons.people_alt_outlined, title: 'Find players', detail: 'Search player profiles and recent match records', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlayerDirectoryPage()))),
      _FeatureLink(icon: Icons.school_outlined, title: 'Chess academy', detail: 'Lessons from the rules to tournament strategy', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcademyPage()))),
      _FeatureLink(icon: Icons.extension_outlined, title: 'Daily puzzles', detail: 'Solve a tactical challenge without internet', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PuzzlePage()))),
      _FeatureLink(icon: Icons.leaderboard_outlined, title: 'Global rankings', detail: 'Live player ratings by time control', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PublicRankingsPage()))),
      _FeatureLink(icon: Icons.emoji_events_outlined, title: 'Tournaments', detail: 'Discover upcoming competitions', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PublicTournamentsPage()))),
      _FeatureLink(icon: Icons.school, title: 'School standings', detail: 'Follow school chess participation', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SchoolStandingsPage()))),
      const SizedBox(height: 20),
      const Text('Sign in with Google from Online Play to unlock your player profile, friend challenges and personal match history.', style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.5)),
    ]),
  );
}

class _FeatureLink extends StatelessWidget {
  const _FeatureLink({required this.icon, required this.title, required this.detail, required this.onTap});
  final IconData icon; final String title, detail; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(onTap: onTap, child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 17),
    child: Row(children: [
      Icon(icon, size: 25, color: _green), const SizedBox(width: 16),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 4), Text(detail, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ])),
      const Icon(Icons.arrow_forward_ios, size: 15, color: _gold),
    ]),
  ));
}

class AcademyPage extends StatelessWidget {
  const AcademyPage({super.key});
  static const lessons = [
    ('01', 'The chessboard', 'Files, ranks, squares and board setup', 'Learn how to identify every square and arrange the pieces correctly.'),
    ('02', 'How pieces move', 'King, queen, rook, bishop, knight and pawn', 'Understand legal movement, captures and the special rules for pawns.'),
    ('03', 'Check and checkmate', 'Attacking the king and ending the game', 'Recognise check, escape routes, checkmate and stalemate.'),
    ('04', 'Opening principles', 'Control the centre and develop pieces', 'Develop minor pieces, protect your king and avoid moving the same piece repeatedly.'),
    ('05', 'Tactical patterns', 'Forks, pins, skewers and discovered attacks', 'Look for forcing moves: checks, captures and threats.'),
    ('06', 'Endgame basics', 'King activity and pawn promotion', 'Activate your king, support passed pawns and learn basic mating ideas.'),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('CHESS ACADEMY')), body: ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Learn with purpose.', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
    const Text('A practical path from beginner foundations to competitive play.', style: TextStyle(color: Colors.black54)),
    const SizedBox(height: 20),
    for (final lesson in lessons) ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: Text(lesson.$1, style: const TextStyle(color: _red, fontWeight: FontWeight.w900)),
      title: Text(lesson.$2, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(lesson.$3),
      children: [Padding(padding: const EdgeInsets.fromLTRB(0, 0, 12, 16), child: Text(lesson.$4, style: const TextStyle(height: 1.5)))],
    ),
  ]));
}

class PuzzlePage extends StatefulWidget {
  const PuzzlePage({super.key});
  @override
  State<PuzzlePage> createState() => _PuzzlePageState();
}
class _PuzzlePageState extends State<PuzzlePage> {
  final chess.Chess _game = chess.Chess();
  @override void initState(){super.initState();_game.load('7k/8/5KQ1/8/8/8/8/8 w - - 0 1');}
  String? _selected;
  List<String> _targets = [];
  String _feedback = 'White to play. Find the checkmate in one move.';
  bool _solved = false;
  List<List<String>> get _board {
    final rows = _game.fen.split(' ').first.split('/');
    return rows.map((row) { final cells=<String>[]; for(final ch in row.split('')) { final n=int.tryParse(ch); if(n!=null){cells.addAll(List.filled(n,''));}else{cells.add(ch);} } return cells; }).toList();
  }
  static const glyph={'K':'♔','Q':'♕','R':'♖','B':'♗','N':'♘','P':'♙','k':'♚','q':'♛','r':'♜','b':'♝','n':'♞','p':'♟'};
  void _tap(int r,int c) {
    if(_solved)return;
    final square='${String.fromCharCode(97+c)}${8-r}'; final piece=_board[r][c];
    if(_selected!=null && _targets.contains(square)) {
      final from=_selected!;
      final ok=from=='g6' && square=='g7';
      if(ok){_game.move({'from':from,'to':square});}
      setState((){_selected=null;_targets=[];_solved=ok;_feedback=ok?'Correct — checkmate!':'Not quite. Look for a move that checks the king and covers every escape square.';});
      return;
    }
    if(piece=='Q') { final moves=_game.moves({'square':square,'verbose':true}).cast<Map>(); setState(() { _selected=square; _targets=moves.map((m)=>m['to'].toString()).toList(); }); }
    else {setState(() { _selected=null; _targets=[]; });}
  }
  void _reset(){setState((){_game.load('7k/8/5KQ1/8/8/8/8/8 w - - 0 1');_selected=null;_targets=[];_solved=false;_feedback='White to play. Find the checkmate in one move.';});}
  @override
  Widget build(BuildContext context) {
    final cells=_board;
    return Scaffold(
      appBar: AppBar(title: const Text('DAILY PUZZLE')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Mate in one',style:TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
          const SizedBox(height:6),
          Text(_feedback,style:const TextStyle(color:Colors.black54)),
          const SizedBox(height:20),
          AspectRatio(
            aspectRatio:1,
            child:Column(children:List.generate(8,(r)=>Expanded(
              child:Row(children:List.generate(8,(c){
                final p=cells[r][c];
                final sq='${String.fromCharCode(97+c)}${8-r}';
                final light=(r+c).isEven;
                return Expanded(
                  child:GestureDetector(
                    onTap:()=>_tap(r,c),
                    child:Container(
                      color:_selected==sq?_gold:(light?const Color(0xFFECE7D9):const Color(0xFF7C806E)),
                      child:Stack(alignment:Alignment.center,children:[
                        if(_targets.contains(sq)) const Icon(Icons.circle,size:10,color:_green),
                        if(p.isNotEmpty) Text(glyph[p]??'',style:TextStyle(fontSize:34,color:p==p.toUpperCase()?Colors.white:_ink)),
                      ]),
                    ),
                  ),
                );
              })),
            ))),
          ),
          const SizedBox(height:18),
          if(_solved) const Text('Puzzle completed',style:TextStyle(color:_green,fontWeight:FontWeight.w800)),
          OutlinedButton.icon(onPressed:_reset,icon:const Icon(Icons.refresh),label:const Text('Try again')),
        ],
      ),
    );
  }
}

class _ApiListPage extends StatefulWidget {
  const _ApiListPage({required this.title,required this.path,required this.keyName,required this.render});
  final String title,path,keyName; final Widget Function(Map<String,dynamic>) render;
  @override State<_ApiListPage> createState()=>_ApiListPageState();
}
class _ApiListPageState extends State<_ApiListPage> {
  bool _loading=true; String? _error; List<Map<String,dynamic>> _items=[];
  @override void initState(){super.initState();_load();}
  Future<void> _load() async {try{final r=await http.get(Uri.parse('$_api${widget.path}')).timeout(const Duration(seconds:15));if(r.statusCode!=200)throw Exception('Service unavailable (${r.statusCode}).');final data=jsonDecode(r.body) as Map<String,dynamic>;final list=List<Map<String,dynamic>>.from(data[widget.keyName]??[]);if(mounted)setState(()=>_items=list);}catch(e){if(mounted)setState(()=>_error=e.toString().replaceFirst('Exception: ',''));}finally{if(mounted)setState(()=>_loading=false);}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.title)),body:_loading?const Center(child:CircularProgressIndicator()):_error!=null?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text('Could not load data. $_error',textAlign:TextAlign.center))):_items.isEmpty?const Center(child:Text('No published entries yet.')):RefreshIndicator(onRefresh:_load,child:ListView.separated(padding:const EdgeInsets.all(18),itemCount:_items.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(context,i)=>widget.render(_items[i]))));
}

class PublicRankingsPage extends StatelessWidget {
 const PublicRankingsPage({super.key});
 @override Widget build(BuildContext context)=>_ApiListPage(title:'PLAYER RANKINGS',path:'/api/leaderboard?timeControl=rapid',keyName:'players',render:(p)=>ListTile(leading:Text('${p['rating']??'—'}',style:const TextStyle(fontWeight:FontWeight.w900,color:_green)),title:Text(p['display_name']?.toString()??'Player'),subtitle:Text('@${p['username']??'player'}'),trailing:Text('${p['games_played']??0} games')));
}
class PublicTournamentsPage extends StatefulWidget {
 const PublicTournamentsPage({super.key});
 @override State<PublicTournamentsPage> createState()=>_PublicTournamentsPageState();
}
class _PublicTournamentsPageState extends State<PublicTournamentsPage>{
 bool _loading=true; String? _error; List<Map<String,dynamic>> _items=[]; String? _token;
 @override void initState(){super.initState();_load();}
 Future<void> _loadToken() async { _token=await const FlutterSecureStorage().read(key:'akwaaba_session'); }
 Future<void> _load() async{try{await _loadToken();final r=await http.get(Uri.parse('$_api/api/tournaments')).timeout(const Duration(seconds:12));if(r.statusCode!=200)throw Exception('Tournament listings unavailable');if(mounted)setState(()=>_items=List<Map<String,dynamic>>.from(jsonDecode(r.body)['tournaments']??[]));}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_loading=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('TOURNAMENTS')),body:_loading?const Center(child:CircularProgressIndicator()):_error!=null?Center(child:Text(_error!)):_items.isEmpty?const Center(child:Text('No published tournaments yet.')):RefreshIndicator(onRefresh:_load,child:ListView.separated(padding:const EdgeInsets.all(18),itemCount:_items.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(context,i){final t=_items[i];return ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.emoji_events_outlined,color:_gold),title:Text(t['name']?.toString()??'Tournament',style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text('${t['format']??'—'} · ${t['time_control']??'rapid'} · ${t['participants']??0} players'),trailing:Text(t['status']?.toString()??''),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>TournamentDetailPage(tournament:t,token:_token))));})));
}
class SchoolStandingsPage extends StatelessWidget {
 const SchoolStandingsPage({super.key});
 @override Widget build(BuildContext context)=>_ApiListPage(title:'SCHOOL STANDINGS',path:'/api/schools/leaderboard',keyName:'schools',render:(s)=>ListTile(leading:const Icon(Icons.school_outlined,color:_red),title:Text(s['name']?.toString()??'School'),subtitle:Text('${s['region']??'Ghana'} · ${s['members']??0} players'),trailing:Text('${s['average_rating']??0} avg.')));
}
