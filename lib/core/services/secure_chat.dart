import 'dart:convert';
import 'package:cryptography/cryptography.dart';

typedef ChatFrame = Map<String,dynamic>;

/// One ephemeral identity per connection. No secret leaves this device.
class ChatIdentity {
  ChatIdentity._(this._pair,this.publicKey);
  final SimpleKeyPair _pair;
  final String publicKey;
  static Future<ChatIdentity> create() async {
    final pair=await X25519().newKeyPair();
    return ChatIdentity._(pair,base64Encode((await pair.extractPublicKey()).bytes));
  }
  void dispose()=>_pair.destroy();
}

/// Every recipient gets a distinct authenticated envelope. The server cannot
/// turn a private message into a group message or change its sender.
class SecureChat {
  SecureChat._(this.me,this.epoch,this._digest,this._names);
  final String me;
  final int epoch;
  final List<int> _digest;
  final Map<String,String> _names;
  final _keys=<String,SecretKey>{};
  final _seen=<String,int>{};
  final _cipher=AesGcm.with256bits();
  bool _verified=false;
  int _counter=0;
  bool get verified=>_verified;
  String get fingerprint=>List.generate(8,(i)=>_digest.skip(2*i).take(2).map((x)=>x.toRadixString(16).padLeft(2,'0')).join()).join(' ').toUpperCase();
  String? name(String id)=>_names[id];
  static String roster(String room,int epoch,List<ChatFrame> players){
    final rows=players.map((p)=>[p['id'] as String,p['name'] as String,p['key'] as String]).toList()
      ..sort((a,b)=>a.first.compareTo(b.first));
    return jsonEncode(['QuiZapp/chat/v1',room,epoch,rows]);
  }
  static Future<SecureChat> start(ChatIdentity identity,String me,String room,int epoch,List<ChatFrame> players) async {
    final names=<String,String>{};
    final keys=<String,String>{};
    if(players.length<2||players.length>12||room.isEmpty||epoch<1)throw const FormatException();
    for(final p in players){
      final id=p['id'] as String;
      final key=p['key'] as String;
      final bytes=base64Decode(key);
      if(id.isEmpty||names.containsKey(id)||keys.containsValue(key)||bytes.length!=32||base64Encode(bytes)!=key)throw const FormatException();
      names[id]=p['name'] as String;
      keys[id]=key;
    }
    if(keys[me]!=identity.publicKey)throw const FormatException();
    final digest=(await Sha256().hash(utf8.encode(roster(room,epoch,players)))).bytes;
    final session=SecureChat._(me,epoch,digest,names);
    try{
      for(final e in keys.entries){
        if(e.key==me)continue;
        final secret=await X25519().sharedSecretKey(keyPair:identity._pair,remotePublicKey:SimplePublicKey(base64Decode(e.value),type:KeyPairType.x25519));
        try{
          if((await secret.extractBytes()).every((b)=>b==0))throw const FormatException();
          session._keys[e.key]=await Hkdf(hmac:Hmac.sha256(),outputLength:32).deriveKey(secretKey:secret,nonce:digest,info:utf8.encode('QuiZapp/v1/pair/AES256GCM'));
        }finally{secret.destroy();}
      }
      return session;
    }catch(_){session.dispose();rethrow;}
  }
  void confirm(String comparedCode){
    if(comparedCode!=fingerprint||_keys.isEmpty)throw StateError('Unverified chat');
    _verified=true;
  }
  List<int> _aad(String sender,String receiver,String? to,int seq)=>utf8.encode(jsonEncode([base64Encode(_digest),sender,receiver,to,seq]));
  Future<ChatFrame> seal(String text,{String? to})async{
    if(!verified||text.trim().isEmpty||text.length>500||(to!=null&&!_keys.containsKey(to)))throw StateError('Invalid recipient or message');
    final seq=++_counter;
    final boxes=<String,String>{};
    for(final e in _keys.entries.toList()){
      if(to!=null&&e.key!=to)continue;
      final box=await _cipher.encrypt(utf8.encode(text),secretKey:e.value,aad:_aad(me,e.key,to,seq));
      boxes[e.key]=base64Encode(box.concatenation());
    }
    if(!verified)throw StateError('Expired session');
    return {'op':'sealed','epoch':epoch,'seq':seq,'boxes':boxes,'to':?to};
  }
  Future<String> open(ChatFrame packet) async{
    final sender=packet['id'] as String;
    final seq=packet['seq'] as int;
    final to=packet['to'] as String?;
    if(!verified||packet['type']!='sealed'||packet['epoch']!=epoch||!_keys.containsKey(sender)||(to!=null&&to!=me)||seq<=(_seen[sender]??0))throw const FormatException();
    final data=packet['box'] as String;
    if(data.length>2040)throw const FormatException();
    final box=SecretBox.fromConcatenation(base64Decode(data),nonceLength:12,macLength:16);
    final bytes=await _cipher.decrypt(box,secretKey:_keys[sender]!,aad:_aad(sender,me,to,seq));
    final text=utf8.decode(bytes);
    if(!verified||seq<=(_seen[sender]??0)||text.trim().isEmpty||text.length>500)throw const FormatException();
    _seen[sender]=seq;
    return text;
  }
  void dispose(){
    _verified=false;
    for(final k in _keys.values){k.destroy();}
    _keys.clear();
  }
}
