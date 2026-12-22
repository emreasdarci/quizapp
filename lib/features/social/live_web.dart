import 'package:web_socket_channel/web_socket_channel.dart';

Future<BrowserRoom> connectRoom(Uri uri) async {
 final channel=WebSocketChannel.connect(uri);
 await channel.ready;
 return BrowserRoom(channel);
}
class BrowserRoom{
 BrowserRoom(this.channel);
 final WebSocketChannel channel;
 void add(String raw)=>channel.sink.add(raw);
 Future<void> close()async{await channel.sink.close();}
 void listen(void Function(dynamic) onData,{required void Function() onDone,required void Function(Object) onError}){
   channel.stream.listen(onData,onDone:onDone,onError:onError);
 }
}
