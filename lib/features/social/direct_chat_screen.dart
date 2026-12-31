import 'package:flutter/material.dart';
import 'chat_thread.dart';


/// Device-only preview. Network messages use the verified LiveRoom session.
class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.peerName,
    required this.peerAvatarAsset,
    required this.lang,
    this.isBlocked = false,
    this.chatMutedUntil,
    this.initialMessages = const [],
  });

  final String peerName;
  final String peerAvatarAsset;
  final String lang;
  final bool isBlocked;
  final DateTime? chatMutedUntil;
  final List<SocialChatMessage> initialMessages;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
 late final messages=List.of(widget.initialMessages);
 @override
 Widget build(BuildContext context){
  final en=widget.lang=='en';
  return Scaffold(appBar:AppBar(titleSpacing:0,title:Row(children:[
    CircleAvatar(backgroundImage:AssetImage(widget.peerAvatarAsset)),
    const SizedBox(width:12),
    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(widget.peerName,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
      Text(en?'Local chat':'Yerel sohbet',style:Theme.of(context).textTheme.bodySmall),
    ]))
  ])),body:SafeArea(child:ChatThread(en:en,messages:messages,emptyTitle:widget.peerName,
    avatar:CircleAvatar(radius:38,backgroundImage:AssetImage(widget.peerAvatarAsset)),disabled:widget.isBlocked,mutedUntil:widget.chatMutedUntil,
    notice:Padding(padding:const EdgeInsets.all(12),child:Text(widget.isBlocked?(en?'Blocked':'Engellendi'):(en?'Only on this device. Messages disappear when you leave.':'Yalnızca bu cihazda. Ekrandan çıkınca mesajlar silinir.'),textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)),
    onSend:(text)async{final now=DateTime.now();setState(()=>messages.add(SocialChatMessage(id:now.microsecondsSinceEpoch.toString(),senderName:'',text:text,isMine:true,at:now)));})));
 }
}
