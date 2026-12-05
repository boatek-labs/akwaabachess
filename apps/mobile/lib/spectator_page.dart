import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
const _watchApi='https://akwaaba-chess-api.onrender.com';
class SpectatorPage extends StatefulWidget{const SpectatorPage({super.key,required this.token});final String token;@override State<SpectatorPage> createState()=>_SpectatorPageState();}
class _SpectatorPageState extends State<SpectatorPage>{
 final _code=TextEditingController();io.Socket? _socket;Map<String,dynamic>? _room;String _message='Enter a shared game code to watch.';bool _connecting=false;
 static const glyph={'K':'♔','Q':'♕','R':'♖','B':'♗','N':'♘','P':'♙','k':'♚','q':'♛','r':'♜','b':'♝','n':'♞','p':'♟'};
 void _connect() { _socket?.dispose();_socket=io.io(_watchApi,io.OptionBuilder().setTransports(['websocket']).setAuth({'token':widget.token}).disableAutoConnect().build());_socket!.onConnect((_)=>_join());_socket!.onConnectError((e){if(mounted)setState(()=>_message='Connection failed: $e');});_socket!.on('game_state',(d){if(mounted)setState(()=>_room=Map<String,dynamic>.from(d));});_socket!.on('game_finished',(d){if(mounted)setState(()=>_message='Game finished: ${d['result']}');});_socket!.connect(); }
 void _join(){final code=_code.text.trim().toUpperCase();_socket?.emitWithAck('join_spectator',{'code':code},ack:(d){if(!mounted)return;final data=Map<String,dynamic>.from(d??{});setState(()=>_message=data['ok']==true?'Watching game $code':'${data['error']??'Could not join game.'}');if(data['room']!=null)setState(()=>_room=Map<String,dynamic>.from(data['room']));});}
 List<List<String>> _board(String fen){final rows=fen.split(' ').first.split('/');return rows.map((row){final out=<String>[];for(final ch in row.split('')){final n=int.tryParse(ch);if(n!=null){out.addAll(List.filled(n,''));}else{out.add(ch);}}return out;}).toList();}
 @override void dispose(){if(_room?['code']!=null)_socket?.emit('leave_spectator',{'code':_room!['code']});_socket?.dispose();_code.dispose();super.dispose();}
 @override Widget build(BuildContext context){final b=_room==null?null:_board(_room!['fen'].toString());return Scaffold(appBar:AppBar(title:const Text('SPECTATOR MODE')),body:ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Watch the game.',style:TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
  Text(_message,style:const TextStyle(color:Colors.black54)),
  if(_room==null)Row(children:[Expanded(child:TextField(controller:_code,decoration:const InputDecoration(labelText:'Game code'))),const SizedBox(width:8),FilledButton(onPressed:(){setState(()=>_connecting=true);_connect();},child:const Text('Watch'))]),
  if(b!=null)...[
   const SizedBox(height:18),Text('${(_room!['players'] as List? ?? []).map((p)=>p['name']).join('  vs  ')}',textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.w800)),
   const SizedBox(height:8),AspectRatio(aspectRatio:1,child:Column(children:List.generate(8,(r)=>Expanded(child:Row(children:List.generate(8,(c){final p=b[r][c];return Expanded(child:Container(color:(r+c).isEven?const Color(0xFFECE7D9):const Color(0xFF7C806E),alignment:Alignment.center,child:Text(glyph[p]??'',style:TextStyle(fontSize:32,color:p.isNotEmpty&&p==p.toUpperCase()?Colors.white:const Color(0xFF171717)))));})))))),
   const SizedBox(height:12),Text('Status: ${_room!['status']} · Spectators: ${_room!['spectators']??0}'),
   SelectableText(_room!['pgn']?.toString()??''),
   TextButton(onPressed:(){_socket?.emit('leave_spectator',{'code':_room!['code']});setState(()=>_room=null);},child:const Text('Stop watching')),
  ]
 ]));}
}
