import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
const _tApi='https://akwaaba-chess-api.onrender.com';
class TournamentDetailPage extends StatefulWidget{
 const TournamentDetailPage({super.key,required this.tournament}); final Map<String,dynamic> tournament;
 @override State<TournamentDetailPage> createState()=>_TournamentDetailPageState();
}
class _TournamentDetailPageState extends State<TournamentDetailPage>{
 List<dynamic> _standings=[],_rounds=[]; bool _loading=true; String? _error;
 @override void initState(){super.initState();_load();}
 Future<void> _load() async{final id=widget.tournament['id'];try{final responses=await Future.wait([http.get(Uri.parse('$_tApi/api/tournaments/$id/standings')),http.get(Uri.parse('$_tApi/api/tournaments/$id/rounds'))]);if(responses.any((r)=>r.statusCode!=200))throw Exception('Tournament details unavailable');if(mounted)setState((){_standings=List<dynamic>.from(jsonDecode(responses[0].body)['standings']??[]);_rounds=List<dynamic>.from(jsonDecode(responses[1].body)['rounds']??[]);});}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_loading=false);}}
 @override Widget build(BuildContext context){final t=widget.tournament;return Scaffold(appBar:AppBar(title:const Text('TOURNAMENT')),body:ListView(padding:const EdgeInsets.all(18),children:[
  Text(t['name']??'Tournament',style:const TextStyle(fontSize:28,fontWeight:FontWeight.w900)),
  const SizedBox(height:8),Text('${t['format']??'—'} · ${t['time_control']??'rapid'} · ${t['status']??'—'}',style:const TextStyle(color:Colors.black54)),
  if(t['description']!=null) Padding(padding:const EdgeInsets.only(top:12),child:Text(t['description'].toString())),
  const SizedBox(height:18),
  if(t['status']=='registration') const Text('Registration is open. Player sign-in will be enabled in a later account release.',style:TextStyle(color:Colors.black54)),
  const SizedBox(height:18),const Text('STANDINGS',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  if(_loading) const Padding(padding:EdgeInsets.all(18),child:Center(child:CircularProgressIndicator())),
  if(_error!=null) Text(_error!,style:const TextStyle(color:Colors.red)),
  for(var i=0;i<_standings.length;i++) ListTile(contentPadding:EdgeInsets.zero,leading:Text('${i+1}'.padLeft(2,'0'),style:const TextStyle(color:Color(0xFFCE2B37),fontWeight:FontWeight.w900)),title:Text(_standings[i]['display_name']??'Player'),subtitle:Text('${_standings[i]['games_played']??0} games'),trailing:Text('${_standings[i]['score']??0} pts',style:const TextStyle(fontWeight:FontWeight.w800))),
  const Divider(),const Text('ROUNDS & PAIRINGS',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  for(final r in _rounds) ListTile(contentPadding:EdgeInsets.zero,title:Text('Round ${r['round_number']}'),subtitle:Text('${r['white_name']??'Bye'} vs ${r['black_name']??'Bye'}'),trailing:Text(r['result']??'*')),
 ]));}
}
