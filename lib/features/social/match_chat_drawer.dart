import 'package:flutter/material.dart';
import 'chat_thread.dart';
export 'chat_thread.dart' show SocialChatMessage;

class MatchChatDrawer extends StatefulWidget {
  const MatchChatDrawer({
    super.key,
    required this.lang,
    required this.messages,
    required this.onSend,
    this.chatMutedUntil,
  });

  final String lang;
  final List<SocialChatMessage> messages;
  final ValueChanged<String> onSend;
  final DateTime? chatMutedUntil;

  @override
  State<MatchChatDrawer> createState() => _MatchChatDrawerState();
}

class _MatchChatDrawerState extends State<MatchChatDrawer> {

 @override
 Widget build(BuildContext context){
   final en=widget.lang=='en';
   final inset=MediaQuery.viewInsetsOf(context).bottom;
   return Padding(padding:EdgeInsets.only(bottom:inset),child:SafeArea(top:false,child:SizedBox(
     height:(MediaQuery.sizeOf(context).height-inset)*.86,
     child:Column(children:[
       const SizedBox(height:9),
       Container(height:4,width:38,decoration:BoxDecoration(color:Theme.of(context).dividerColor,borderRadius:BorderRadius.circular(6))),
       ListTile(leading:const CircleAvatar(child:Icon(Icons.sports_esports_rounded)),title:Text(en?'Match chat':'Ma? sohbeti',style:const TextStyle(fontWeight:FontWeight.w800)),
         subtitle:Text(en?'Local chat':'Yerel sohbet'),trailing:const CloseButton()),
       Expanded(child:ChatThread(en:en,group:true,inputKey:'match_chat',messages:widget.messages,mutedUntil:widget.chatMutedUntil,
         notice:Padding(padding:const EdgeInsets.all(6),child:Text(en?'Only on this device until the match ends.':'Ma? bitene kadar yaln?zca bu cihazda.',style:Theme.of(context).textTheme.bodySmall)),
         onSend:(text)async=>widget.onSend(text))),
     ]))));
 }
}
