import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
const _base='https://akwaaba-chess-api.onrender.com';

class PlayerDirectoryPage extends StatefulWidget {
 const PlayerDirectoryPage({super.key});
 @override State<PlayerDirectoryPage> createState()=>_PlayerDirectoryPageState();
}
class _PlayerDirectoryPageState extends State<PlayerDirectoryPage>{
 final _search=TextEditingController(); bool _loading=false; String? _error; List<dynamic> _players=[];
 Future<void> _find() async {
  final q=_search.text.trim(); if(q.length<2){setState(()=>_error='Enter at least two characters.');return;}
  setState(() { _loading=true; _error=null; });
  try{final r=await http.get(Uri.parse('$_base/api/players/search?q=${Uri.encodeQueryComponent(q)}')).timeout(const Duration(seconds:12));if(r.statusCode!=200)throw Exception(jsonDecode(r.body)['error']??'Search unavailable');if(mounted)setState(()=>_players=List<dynamic>.from(jsonDecode(r.body)['players']??[]));}
  catch(e){if(mounted)setState(()=>_error=e.toString().replaceFirst('Exception: ',''));}
  finally{if(mounted)setState(()=>_loading=false);}
 }
 @override void dispose(){_search.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('FIND PLAYERS')),body:ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Chess is better together.',style:TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
  const Text('Find a player and explore their public chess record.',style:TextStyle(color:Colors.black54)),
  const SizedBox(height:20),
  TextField(controller:_search,onSubmitted:(_)=>_find(),decoration:InputDecoration(hintText:'Player name or username',suffixIcon:IconButton(onPressed:_loading?null:_find,icon:const Icon(Icons.search)))),
  if(_loading) const Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator())),
  if(_error!=null) Padding(padding:const EdgeInsets.only(top:12),child:Text(_error!,style:const TextStyle(color:Colors.red))),
  for(final p in _players) ListTile(contentPadding:EdgeInsets.zero,leading:const CircleAvatar(child:Icon(Icons.person_outline)),title:Text(p['display_name']??'Player'),subtitle:Text('@${p['username']??'player'} · ${p['country_code']??'GH'}'),trailing:const Icon(Icons.arrow_forward_ios,size:14),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PublicPlayerProfilePage(playerId:p['id'].toString())))),
 ]));
}

class PublicPlayerProfilePage extends StatefulWidget{
 const PublicPlayerProfilePage({super.key,required this.playerId});
 final String playerId;
 @override State<PublicPlayerProfilePage> createState()=>_PublicPlayerProfilePageState();
}
class _PublicPlayerProfilePageState extends State<PublicPlayerProfilePage>{
 Map<String,dynamic>? _data; String? _error;
 @override void initState(){super.initState();_load();}
 Future<void> _load() async{try{final r=await http.get(Uri.parse('$_base/api/players/${widget.playerId}')).timeout(const Duration(seconds:12));if(r.statusCode!=200)throw Exception('Player profile unavailable');if(mounted)setState(()=>_data=jsonDecode(r.body));}catch(e){if(mounted)setState(()=>_error=e.toString());}}
 @override Widget build(BuildContext context){final p=_data?['player'];final ratings=List<dynamic>.from(_data?['ratings']??[]);final games=List<dynamic>.from(_data?['recentGames']??[]);return Scaffold(appBar:AppBar(title:const Text('PLAYER PROFILE')),body:_data==null?Center(child:Text(_error??'Loading player…')):ListView(padding:const EdgeInsets.all(18),children:[
  Text(p['display_name']??'Player',style:const TextStyle(fontSize:30,fontWeight:FontWeight.w900)),
  Text('@${p['username']??'player'} · ${p['country_code']??'GH'}',style:const TextStyle(color:Colors.black54)),
  const SizedBox(height:24),const Text('RATINGS',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  for(final r in ratings) ListTile(contentPadding:EdgeInsets.zero,title:Text('${r['time_control']}'),trailing:Text('${r['rating']}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
  const Divider(),const Text('RECENT MATCHES',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  if(games.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:16),child:Text('No completed rated games yet.',style:TextStyle(color:Colors.black54))),
  for(final g in games) ListTile(contentPadding:EdgeInsets.zero,title:Text('vs ${g['opponent_name']??'Player'}'),subtitle:Text('${g['time_control']} · ${g['player_color']}'),trailing:Text(g['result']??'*',style:const TextStyle(fontWeight:FontWeight.w900))),
 ]));}
}
