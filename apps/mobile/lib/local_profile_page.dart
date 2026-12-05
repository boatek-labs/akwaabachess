import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class LocalProfilePage extends StatefulWidget{const LocalProfilePage({super.key});@override State<LocalProfilePage> createState()=>_LocalProfilePageState();}
class _LocalProfilePageState extends State<LocalProfilePage>{
 final _name=TextEditingController();List<Map<String,dynamic>> _games=[];bool _loading=true;
 @override void initState(){super.initState();_load();}
 Future<void> _load()async{final p=await SharedPreferences.getInstance();_name.text=p.getString('local_player_name')??'Guest Player';final raw=p.getString('local_match_history')??'[]';try{_games=List<Map<String,dynamic>>.from(jsonDecode(raw));}catch(_){_games=[];}if(mounted)setState(()=>_loading=false);}
 Future<void> _save()async{final p=await SharedPreferences.getInstance();await p.setString('local_player_name',_name.text.trim().isEmpty?'Guest Player':_name.text.trim());if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Local profile saved on this device.')));}
 @override void dispose(){_name.dispose();super.dispose();}
 @override Widget build(BuildContext context){final wins=_games.where((g)=>g['result']=='win').length;final losses=_games.where((g)=>g['result']=='loss').length;final draws=_games.where((g)=>g['result']=='draw').length;return Scaffold(appBar:AppBar(title:const Text('MY PLAYER PROFILE')),body:_loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(18),children:[
  const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:34)),const SizedBox(height:12),
  TextField(controller:_name,maxLength:24,decoration:const InputDecoration(labelText:'Player name')),
  Align(alignment:Alignment.centerRight,child:TextButton(onPressed:_save,child:const Text('Save profile name'))),
  const SizedBox(height:20),const Text('LOCAL RECORD',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[_stat('Wins',wins),_stat('Draws',draws),_stat('Losses',losses),_stat('Games',_games.length)]),
  const Divider(height:32),const Text('MATCH HISTORY',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),
  if(_games.isEmpty)const Padding(padding:EdgeInsets.symmetric(vertical:18),child:Text('Your completed offline games will appear here.',style:TextStyle(color:Colors.black54))),
  for(final g in _games)ListTile(contentPadding:EdgeInsets.zero,title:Text(g['title']??'Offline match'),subtitle:Text(g['date']??''),trailing:Text((g['result']??'draw').toString().toUpperCase(),style:const TextStyle(fontWeight:FontWeight.w900))),
 ]));}
 Widget _stat(String label,int value)=>Expanded(child:Column(children:[Text('$value',style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),Text(label,style:const TextStyle(fontSize:11,color:Colors.black54))]));
}
