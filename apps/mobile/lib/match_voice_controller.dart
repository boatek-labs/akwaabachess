import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

class MatchVoiceController {
  MatchVoiceController({required this.socket,required this.gameCode,required this.isInitiator});
  final io.Socket socket; final String gameCode; final bool isInitiator;
  RTCPeerConnection? _peer; MediaStream? _local; bool _closed=false; bool _remoteReady=false;
  String status='Waiting for both players to enable voice.';
  Future<void> start() async {
    if(_closed)return;
    try {
      _local=await navigator.mediaDevices.getUserMedia({'audio':true,'video':false});
      _peer=await createPeerConnection({'iceServers':[{'urls':'stun:stun.l.google.com:19302'}]});
      for(final track in _local!.getAudioTracks()){await _peer!.addTrack(track,_local!);}
      _peer!.onIceCandidate=(candidate){if(candidate.candidate!=null)socket.emit('voice_signal',{'code':gameCode,'kind':'candidate','data':candidate.toMap()});};
      _peer!.onConnectionState=(state){status='Voice: ${state.name}';};
      socket.on('voice_signal',_onSignal);
      if(isInitiator) await _makeOffer();
      status='Voice connected when your opponent accepts.';
    } catch(e){status='Voice unavailable: $e';await stop();}
  }
  Future<void> _makeOffer() async {
    if(_peer==null)return;
    final offer=await _peer!.createOffer();
    await _peer!.setLocalDescription(offer);
    socket.emit('voice_signal',{'code':gameCode,'kind':'offer','data':offer.toMap()});
  }
  Future<void> _onSignal(dynamic raw) async {
    if(_closed||_peer==null||raw is! Map)return;
    final kind=raw['kind']?.toString();final data=Map<String,dynamic>.from(raw['data']??{});
    try {
      if(kind=='offer'){
        await _peer!.setRemoteDescription(RTCSessionDescription(data['sdp']?.toString(),data['type']?.toString()));
        final answer=await _peer!.createAnswer();await _peer!.setLocalDescription(answer);
        socket.emit('voice_signal',{'code':gameCode,'kind':'answer','data':answer.toMap()});
      } else if(kind=='answer'){
        await _peer!.setRemoteDescription(RTCSessionDescription(data['sdp']?.toString(),data['type']?.toString()));
      } else if(kind=='candidate'){
        await _peer!.addCandidate(RTCIceCandidate(data['candidate']?.toString(),data['sdpMid']?.toString(),data['sdpMLineIndex'] as int?));
      }
    } catch(e){status='Voice connection issue: $e';}
  }
  Future<void> setMuted(bool muted) async {
    for(final track in _local?.getAudioTracks()??<MediaStreamTrack>[]){track.enabled=!muted;}
  }
  Future<void> stop() async {
    if(_closed)return;_closed=true;socket.off('voice_signal',_onSignal);
    try{await _peer?.close();}catch(_){}
    try{await _local?.dispose();}catch(_){}
    _peer=null;_local=null;status='Voice disconnected.';
  }
}
