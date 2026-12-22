import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dizi_film_quiz/core/services/dm_protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import '../server/mailbox.dart';
import '../server/accounts.dart';

class _Store implements InboxStore {
  final devices = <String, String>{};
  bool blocked = false;
  @override
  Future<dynamic> call(String method, Frame params) async {
    if (method == 'quiz_sync') {
      devices[params['device']] = params['who'];
      return [];
    }
    expect(method, 'quiz_deliver');
    final Frame packet = params['packet'];
    expect(devices[packet['from']], params['who']);
    if (blocked) return null;
    return {'created': 1, 'message': packet};
  }
}

void main() {
  test(
    'Authenticated relay binds signed devices, delivers only accepted events and skips file storage',
    () async {
      final temp = await Directory.systemTemp.createTemp('quiz-relay-');
      final store = _Store();
      final box = Mailbox(
        temp,
        store: store,
        authenticate: (token) async => Membership(token, {}),
      );
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(
        (req) async => box.serve(await WebSocketTransformer.upgrade(req)),
      );
      final devices = <DmIdentity>[],
          clients = <WebSocket>[],
          streams = <StreamIterator<dynamic>>[];
      Future<Frame> read(int n) async {
        expect(
          await streams[n].moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return jsonDecode(streams[n].current);
      }

      try {
        for (var i = 0; i < 2; i++) {
          final identity = await DmIdentity.restore(randomBytes(64));
          devices.add(identity);
          final ws = await WebSocket.connect(
            'ws://127.0.0.1:${server.port}/dm',
          );
          clients.add(ws);
          streams.add(StreamIterator(ws));
          final proof = await identity.login((await read(i))['nonce']);
          ws.add(jsonEncode({...proof, 'terms': 1, 'access': 'player$i'}));
          expect((await read(i))['synced'], isTrue);
        }
        final event = await devices.first.event(
          devices.last.address,
          'send',
          text: 'Selam',
        );
        clients.first.add(jsonEncode(event));
        expect((await read(0))['message'], event);
        expect(
          (await devices.last.open((await read(1))['message'])).last,
          'Selam',
        );
        store.blocked = true;
        final other = await devices.first.event(
          devices.last.address,
          'send',
          text: 'Yeni',
        );
        clients.first.add(jsonEncode(other));
        expect((await read(0))['rejected'], other['id']);
        expect(temp.listSync(), isEmpty);
      } finally {
        for (final d in devices) {
          d.dispose();
        }
        for (final ws in clients) {
          await ws.close();
        }
        for (final stream in streams) {
          await stream.cancel();
        }
        await server.close(force: true);
        await temp.delete(recursive: true);
      }
    },
  );
}
