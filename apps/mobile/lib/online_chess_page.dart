import 'dart:async';
import 'dart:convert';
// ignore: deprecated_member_use
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:chess/chess.dart' as rules;
import 'social_hub_page.dart';
import 'spectator_page.dart';
import 'match_voice_controller.dart';
import 'account_profile_page.dart';

const apiBase = 'https://akwaaba-chess-api.onrender.com';
const _storage = FlutterSecureStorage();

class OnlineChessPage extends StatefulWidget {
  const OnlineChessPage({super.key});
  @override
  State<OnlineChessPage> createState() => _OnlineChessPageState();
}

class _OnlineChessPageState extends State<OnlineChessPage> {
  final _code = TextEditingController();
  String? _token, _playerName, _roomCode, _myColor;
  String _message = 'Sign in securely to play online, build your rating and connect with friends.';
  bool _signingIn = false;
  final GoogleSignIn _google = GoogleSignIn.instance;
  late final Future<void> _googleInitialization;
  String _timeControl = 'rapid';
  bool _searching = false, _online = false;
  io.Socket? _socket;
  final rules.Chess _game = rules.Chess();
  Map<String, dynamic>? _room;
  List<Map<String, dynamic>> _leaders = [];
  Timer? _clockTicker;
  MatchVoiceController? _voice;
  bool _voiceRequested=false, _voiceReady=false, _voiceMuted=false;

  @override
  void initState() {
    super.initState();
    _googleInitialization = _google.initialize(
      serverClientId: const String.fromEnvironment(
        'GOOGLE_SERVER_CLIENT_ID',
        defaultValue: '631381557341-n3mq2hnro3if4d74upvs96sbt44aed1a.apps.googleusercontent.com',
      ),
    );
    _restoreSession();
  }
  Future<void> _restoreSession() async {
    final token = await _storage.read(key: 'akwaaba_session');
    if (token == null || !mounted) return;
    setState(() { _token = token; _message = 'Session restored. Connect to play.'; });
    await _loadMe();
    await _loadLeaderboard();
  }
  Future<void> _signInWithGoogle() async {
    if (_signingIn) return;
    setState(() { _signingIn = true; _message = 'Connecting to Google…'; });
    try {
      await _googleInitialization;
      if (!_google.supportsAuthenticate()) {
        throw Exception('Google sign-in is unavailable on this device.');
      }
      final account = await _google.authenticate();
      final credential = account.authentication.idToken;
      if (credential == null || credential.isEmpty) {
        throw Exception('Google did not return an ID token. Check the Android and Web OAuth client configuration.');
      }
      final response = await http.post(
        Uri.parse('$apiBase/api/auth/google'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'credential': credential}),
      ).timeout(const Duration(seconds: 25));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || data['token'] == null) {
        throw Exception(data['error']?.toString() ?? 'Google sign-in failed.');
      }
      final token = data['token'].toString();
      await _storage.write(key: 'akwaaba_session', value: token);
      if (!mounted) return;
      setState(() {
        _token = token;
        _playerName = data['user']?['display_name']?.toString() ?? account.displayName ?? 'Player';
        _message = 'Welcome to Akwaaba Chess.';
      });
      await _loadMe();
      await _loadLeaderboard();
    } catch (error) {
      if (mounted) setState(() => _message = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _signOut() async {
    await _storage.delete(key: 'akwaaba_session');
    try {
      await _googleInitialization;
      await _google.signOut();
    } catch (_) {}
    _socket?.dispose();
    if (!mounted) return;
    setState(() {
      _token = null; _online = false; _room = null; _roomCode = null;
      _playerName = null; _searching = false; _message = 'You are signed out.';
    });
  }

  Future<void> _loadMe() async {
    if (_token == null) return;
    try {
      final r = await http.get(Uri.parse('$apiBase/api/me'), headers: {'Authorization': 'Bearer $_token'});
      if (r.statusCode == 200) _playerName = jsonDecode(r.body)['user']['display_name']?.toString();
    } catch (_) {}
    if (mounted) setState(() {});
  }
  Future<void> _loadLeaderboard() async {
    try {
      final r = await http.get(Uri.parse('$apiBase/api/leaderboard?timeControl=$_timeControl'));
      if (r.statusCode == 200 && mounted) setState(() => _leaders = List<Map<String,dynamic>>.from(jsonDecode(r.body)['players']));
    } catch (_) {}
  }
  void _connect() {
    if (_token == null) { setState(() => _message = 'Sign in before starting an online game.'); return; }
    if (_socket?.connected == true) return;
    _socket = io.io(apiBase, io.OptionBuilder().setTransports(['websocket']).setAuth({'token': _token}).disableAutoConnect().build());
    _socket!.onConnect((_) {
      if (mounted) setState(() => _message = 'Connected to online chess.');
    });
    _socket!.onConnectError((e) { if (mounted) setState(() => _message = e.toString()); });
    _socket!.onDisconnect((_) { if (mounted) setState(() => _message = 'Connection interrupted.'); });
    _socket!.on('match_found', (d) => _applyRoom(Map<String,dynamic>.from(d['room']), d['color']));
    _socket!.on('game_state', (d) {
      if (_roomCode != null && d['code'] == _roomCode) _applyRoom(Map<String,dynamic>.from(d), _myColor);
    });
    _socket!.on('draw_offered', (d) async {
      if (!mounted) return;
      final accept = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Draw offered'), content: Text('${d['by'] ?? 'Your opponent'} offers a draw.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Decline')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Accept'))]));
      _socket?.emit('respond_draw', {'code': _roomCode, 'accept': accept == true});
    });
    _socket!.on('game_finished', (d) { if (mounted) setState(() => _message = 'Game finished: ${d['result']} · ${d['reason']}'); });
    _socket!.on('voice_ready', (d) async {
      final ready=d is Map && d['ready']==true;
      if(!ready){await _voice?.stop();_voice=null;}
      if(mounted)setState(()=>_voiceReady=ready);
      if(ready && _voiceRequested) await _beginVoice();
    });
    _socket!.connect();
  }
  Future<void> _emit(String event, Map<String,dynamic> payload, {bool waiting = false}) async {
    _connect();
    if (_token == null) return;
    for (var i = 0; i < 100 && _socket?.connected != true; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (_socket?.connected != true) {
      if (mounted) setState(() => _message = 'Could not connect to the game server. Try again.');
      return;
    }
    _socket!.emitWithAck(event, payload, ack: (data) {
      final result = Map<String,dynamic>.from(data ?? {});
      if (result['ok'] != true) { if (mounted) setState(() => _message = result['error']?.toString() ?? 'Action failed.'); return; }
      if (result['waiting'] == true) { if (mounted) setState(() { _searching = true; _message = 'Searching for an opponent…'; }); return; }
      if (result['room'] != null) _applyRoom(Map<String,dynamic>.from(result['room']), result['color']);
    });
  }
  void _applyRoom(Map<String,dynamic> room, dynamic color) {
    try { if (room['fen'] != null) _game.load(room['fen'].toString()); } catch (_) {}
    if (!mounted) return;
    setState(() {
      _room = room; _roomCode = room['code']?.toString(); _myColor = color?.toString() ?? _myColor;
      _online = true; _searching = false; _message = 'Online game · $_roomCode';
    });
    _clockTicker?.cancel();
    _clockTicker = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }
  Future<void> _beginVoice() async {
    if(_voice!=null||_socket==null||_roomCode==null||_myColor==null)return;
    final voice=MatchVoiceController(socket:_socket!,gameCode:_roomCode!,isInitiator:_myColor=='w');
    _voice=voice;await voice.start();
    if(mounted){setState(()=>_message=voice.status);}
  }
  Future<void> _toggleVoice() async {
    if(_socket?.connected!=true||_roomCode==null){setState(()=>_message='Join a live match before enabling voice.');return;}
    if(_voiceRequested){
      _socket?.emitWithAck('voice_opt_in',{'code':_roomCode,'enabled':false});
      await _voice?.stop();_voice=null;
      if(mounted){setState(() { _voiceRequested=false; _voiceReady=false; _voiceMuted=false; });}
      return;
    }
    _socket?.emitWithAck('voice_opt_in',{'code':_roomCode,'enabled':true},ack:(d) async {
      if(d is Map && d['ok']==true){
        if(mounted){setState(() { _voiceRequested=true; _message='Voice consent enabled. Waiting for your opponent.'; });}
        if(_voiceReady) await _beginVoice();
      } else if(mounted){
        setState(()=>_message=d is Map?(d['error']??'Voice could not start').toString():'Voice could not start.');
      }
    });
  }
  Future<void> _toggleMute() async {
    _voiceMuted=!_voiceMuted;await _voice?.setMuted(_voiceMuted);if(mounted)setState((){});
  }
  String _clock(dynamic raw) {
    final ms = (raw as num?)?.toInt() ?? 0;
    final sec = (ms / 1000).ceil();
    return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2,'0')}';
  }
  List<List<String>> _fenBoard() {
    final rows = _game.fen.split(' ').first.split('/');
    return rows.map((row) {
      final out = <String>[];
      for (final ch in row.split('')) {
        final n = int.tryParse(ch);
        if (n != null) { out.addAll(List.filled(n, '')); } else { out.add(ch); }
      }
      return out;
    }).toList();
  }
  void _tap(int displayRow, int displayCol) {
    if (!_online || _roomCode == null || _myColor == null || _game.turn == (_myColor == 'w' ? rules.Color.BLACK : rules.Color.WHITE)) return;
    final row = _myColor == 'w' ? displayRow : 7-displayRow;
    final col = _myColor == 'w' ? displayCol : 7-displayCol;
    final square = '${String.fromCharCode(97+col)}${8-row}';
    final piece = _fenBoard()[row][col];
    if (_selected != null && _targets.contains(square)) {
      final from = _selected!;
      _selected = null; _targets = [];
      _socket?.emitWithAck('make_move', {'code':_roomCode,'from':from,'to':square,'promotion':'q'}, ack:(d) {
        if (d is Map && d['ok'] != true && mounted) setState(() => _message = d['error']?.toString() ?? 'Move rejected.');
      });
      return;
    }
    if (piece.isNotEmpty && ((_myColor == 'w' && piece == piece.toUpperCase()) || (_myColor == 'b' && piece == piece.toLowerCase()))) {
      final moves = _game.moves({'square':square,'verbose':true}).cast<Map>();
      setState(() { _selected = square; _targets = moves.map((m)=>m['to'].toString()).toList(); });
    } else { setState(() { _selected = null; _targets = []; }); }
  }
  String? _selected;
  List<String> _targets = [];
  static const _glyph = {'K':'♔','Q':'♕','R':'♖','B':'♗','N':'♘','P':'♙','k':'♚','q':'♛','r':'♜','b':'♝','n':'♞','p':'♟'};

  @override
  void dispose() { _clockTicker?.cancel(); _voice?.stop(); _socket?.dispose(); _code.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final clocks = Map<String,dynamic>.from(_room?['clocks'] ?? {'w':600000,'b':600000});
    final board = _fenBoard();
    return Scaffold(
      appBar: AppBar(title: const Text('ONLINE CHESS'), actions: [if (_token != null) IconButton(tooltip: 'Sign out', onPressed: _signOut, icon: const Icon(Icons.logout))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(_playerName ?? 'Play with the world', style: const TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
        const SizedBox(height:6), Text(_message, style: const TextStyle(color:Colors.black54)),
        if (_token == null) ...[
          const SizedBox(height: 18),
          Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('YOUR NEXT MOVE STARTS HERE', style: TextStyle(color: Color(0xFFE5B72F), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
            const SizedBox(height: 10),
            const Text('One account.\nA world of chess.', style: TextStyle(color: Colors.white, fontSize: 27, height: 1.12, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text('Save your rating, challenge friends and compete across Ghana.', style: TextStyle(color: Colors.white70, height: 1.45)),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _signingIn ? null : _signInWithGoogle, icon: _signingIn ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.account_circle_outlined), label: Text(_signingIn ? 'Connecting…' : 'Continue with Google'), style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF171717), padding: const EdgeInsets.symmetric(vertical: 15)))),
          ])),
          const Padding(padding: EdgeInsets.only(top: 12), child: Text('Google verifies your account. Akwaaba Chess never asks for your Google password.', style: TextStyle(fontSize: 11, color: Colors.black54))),
        ],
        if (_token != null) ...[
          Wrap(spacing:8,children:[
            OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountProfilePage(token:_token!))),icon:const Icon(Icons.person_outline),label:const Text('My profile & history')),
            OutlinedButton.icon(onPressed:(){_connect();Navigator.push(context,MaterialPageRoute(builder:(_)=>SocialHubPage(token:_token!,socket:_socket!)));},icon:const Icon(Icons.people_outline),label:const Text('Friends & safety')),
            OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SpectatorPage(token:_token!))),icon:const Icon(Icons.visibility_outlined),label:const Text('Watch a game')),
          ]),
          const SizedBox(height:16),
          DropdownButtonFormField<String>(initialValue:_timeControl,decoration:const InputDecoration(labelText:'Time control'),items:const [
            DropdownMenuItem(value:'bullet',child:Text('Bullet · 1 minute')),
            DropdownMenuItem(value:'blitz',child:Text('Blitz · 5 minutes')),
            DropdownMenuItem(value:'rapid',child:Text('Rapid · 10 minutes')),
            DropdownMenuItem(value:'classical',child:Text('Classical · 30 minutes'))],
            onChanged:(v){if(v!=null){setState(()=>_timeControl=v);_loadLeaderboard();}}),
          Wrap(spacing:8,runSpacing:8,children:[
            FilledButton(onPressed:()=>_emit('find_match',{'timeControl':_timeControl},waiting:true),child:const Text('Find match')),
            OutlinedButton(onPressed:()=>_emit('create_game',{'timeControl':_timeControl}),child:const Text('Create private')),
            OutlinedButton(onPressed:()=>_emit('join_game',{'code':_code.text.trim().toUpperCase()}),child:const Text('Join code')),
            if(_searching) TextButton(onPressed:()=>_socket?.emitWithAck('cancel_matchmaking',{},ack:(_){setState(()=>_searching=false);}),child:const Text('Cancel search')),
          ]),
          TextField(controller:_code,decoration:const InputDecoration(labelText:'Private game code',hintText:'Six-character code')),
        ],
        if (_online && _room != null) ...[
          const SizedBox(height:18),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            Text('Black  ${_clock(clocks['b'])}',style:const TextStyle(fontWeight:FontWeight.bold)),
            Text('White  ${_clock(clocks['w'])}',style:const TextStyle(fontWeight:FontWeight.bold)),
          ]),
          const SizedBox(height:10),
          AspectRatio(aspectRatio:1,child:Column(children:List.generate(8,(r)=>Expanded(child:Row(children:List.generate(8,(c){
            final rr=_myColor=='w'?r:7-r, cc=_myColor=='w'?c:7-c, piece=board[rr][cc], sq='${String.fromCharCode(97+cc)}${8-rr}';
            return Expanded(child:GestureDetector(onTap:()=>_tap(r,c),child:Container(
              color:_selected==sq?const Color(0xFFE5B72F):((rr+cc).isEven?const Color(0xFFF0EBDD):const Color(0xFF78816D)),
              child:Stack(alignment:Alignment.center,children:[
                if(_targets.contains(sq) && piece.isEmpty) Container(width:12,height:12,decoration:BoxDecoration(color:const Color(0x88244D35),borderRadius:BorderRadius.circular(20))),
                if(_targets.contains(sq) && piece.isNotEmpty) Container(width:34,height:34,decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:const Color(0xFF244D35),width:3))),
                if(piece.isNotEmpty) Text(_glyph[piece]??'',style:TextStyle(fontSize:35,height:1,color:piece==piece.toUpperCase()?const Color(0xFFFFFEF8):const Color(0xFF171A17),shadows:const [Shadow(color:Color(0x66000000),blurRadius:2,offset:Offset(0,1))])),
                if(c==0) Positioned(left:3,top:2,child:Text('${8-rr}',style:TextStyle(fontSize:8,fontWeight:FontWeight.w800,color:(rr+cc).isEven?const Color(0xFF78816D):const Color(0xFFF0EBDD)))),
                if(r==7) Positioned(right:3,bottom:1,child:Text(String.fromCharCode(97+cc),style:TextStyle(fontSize:8,fontWeight:FontWeight.w800,color:(rr+cc).isEven?const Color(0xFF78816D):const Color(0xFFF0EBDD)))),
              ]))));})))))),
          const SizedBox(height:12),
          SelectableText('Share code: $_roomCode'),
          Wrap(spacing:8,children:[
            OutlinedButton.icon(onPressed:_toggleVoice,icon:Icon(_voiceRequested?Icons.mic_off:Icons.mic),label:Text(_voiceRequested?'Disable voice':'Enable voice')),
            if(_voiceReady) TextButton.icon(onPressed:_toggleMute,icon:Icon(_voiceMuted?Icons.mic_off:Icons.mic_none),label:Text(_voiceMuted?'Unmute':'Mute')),
          ]),
          if(_voiceRequested) Text(_voiceReady?(_voice?.status??'Connecting voice…'):'Waiting for both players to opt in.',style:const TextStyle(fontSize:12,color:Colors.black54)),
          Wrap(spacing:8,children:[
            TextButton(onPressed:()=>_socket?.emitWithAck('offer_draw',{'code':_roomCode},ack:(_){setState(()=>_message='Draw offer sent.');}),child:const Text('Offer draw')),
            TextButton(onPressed:()=>_socket?.emitWithAck('resign',{'code':_roomCode},ack:(_){setState(()=>_message='You resigned.');}),child:const Text('Resign')),
          ]),
        ],
        const Divider(height:32),
        const Text('PLAYER RANKINGS',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
        for(final player in _leaders) ListTile(dense:true,title:Text(player['display_name']?.toString()??'Player'),subtitle:Text('${player['games_played']??0} games'),trailing:Text('${player['rating']??1200}',style:const TextStyle(fontWeight:FontWeight.bold))),
      ]),
    );
  }
}
