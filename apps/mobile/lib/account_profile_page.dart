import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
const _accountApi='https://akwaaba-chess-api.onrender.com';
class AccountProfilePage extends StatefulWidget{const AccountProfilePage({super.key,required this.token});final String token;@override State<AccountProfilePage> createState()=>_AccountProfilePageState();}
class _AccountProfilePageState extends State<AccountProfilePage>{
 Map<String,dynamic>? _user;List<dynamic> _ratings=[],_games=[];String? _error;bool _loading=true;
 Map<String,String> get _headers=>{'Authorization':'Bearer ${widget.token}'};
 @override void initState(){super.initState();_load();}
 Future<void> _load()async{try{final responses=await Future.wait([http.get(Uri.parse('$_accountApi/api/me'),headers:_headers),http.get(Uri.parse('$_accountApi/api/games'),headers:_headers)]);if(responses.any((r)=>r.statusCode!=200))throw Exception('Account history is unavailable.');final me=jsonDecode(responses[0].body);final games=jsonDecode(responses[1].body);if(mounted)setState(() { _user=Map<String,dynamic>.from(me['user']); _ratings=List<dynamic>.from(me['ratings']??[]); _games=List<dynamic>.from(games['games']??[]); });}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_loading=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('MY CHESS RECORD')),body:_loading?const Center(child:CircularProgressIndicator()):_error!=null?Center(child:Text(_error!)):ListView(padding:const EdgeInsets.all(18),children:[
  Text(_user?['display_name']??'Player',style:const TextStyle(fontSize:30,fontWeight:FontWeight.w900)),
  Text('@${_user?['username']??'player'} · ${_user?['country_code']??'GH'}',style:const TextStyle(color:Colors.black54)),
  const SizedBox(height:22),const Text('RATINGS & RECORD',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.1)),
  for(final r in _ratings)ListTile(contentPadding:EdgeInsets.zero,title:Text('${r['time_control']}'),subtitle:Text('${r['games_played']} games · ${r['wins']}W ${r['draws']}D ${r['losses']}L'),trailing:Text('${r['rating']}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
  const Divider(height:32),const Text('MATCH HISTORY',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.1)),
  if(_games.isEmpty)const Text('No online games recorded yet.',style:TextStyle(color:Colors.black54)),
  for(final g in _games)ListTile(contentPadding:EdgeInsets.zero,title:Text('vs ${g['opponent_name']??'Player'}'),subtitle:Text('${g['time_control']} · ${g['player_color']} · ${g['started_at']}'),trailing:Text(g['result']??'*',style:const TextStyle(fontWeight:FontWeight.w900))),
 ]));
}
