import 'package:dizi_film_quiz/core/services/privacy_notice.dart'
    show roomConsentVersion;
import 'accounts.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'live.dart';
import 'package:dizi_film_quiz/core/services/secure_chat.dart';
import 'package:dizi_film_quiz/features/social/live_socket.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

class Client {
  Client(this.ws) : events = StreamIterator(ws);
  final WebSocket ws;
  final StreamIterator<dynamic> events;
  void send(Data data) => ws.add(
    jsonEncode({
      if (['join', 'create'].contains(data['op'])) ...{
        'terms': 1,
        'access': data['name'],
      },
      ...data,
    }),
  );
  Future<Data> get(String type) async {
    check(
      await events.moveNext().timeout(const Duration(seconds: 5)),
      'closed',
    );
    final d = jsonDecode(events.current) as Data;
    check(
      d['type'] == type &&
          !events.current.contains('127.0.0.1') &&
          !d.containsKey('port'),
      'unexpected packet $d',
    );
    return d;
  }
}

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('quiz-check-');
  final audit = Audit(dir);
  final app = LiveServer(
    audit,
    authenticate: (token) async {
      if (token == 'invalid') throw const FormatException();
      return Membership(token, token == 'A' ? {'blocked'} : {});
    },
    jsonDecode(await File('assets/data/quiz_pack.json').readAsString()),
  );
  final cert = Platform.environment['QUIZ_TEST_CERT'];
  final secure = cert != null;
  if (secure) SecurityContext.defaultContext.setTrustedCertificates(cert);
  final server = secure
      ? await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          SecurityContext()
            ..useCertificateChain(cert)
            ..usePrivateKey(Platform.environment['QUIZ_TEST_KEY']!),
        )
      : await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  app.serve(server);
  final url = Uri.parse(
    '${secure ? 'wss' : 'ws'}://127.0.0.1:${server.port}/room',
  );
  final clients = <Client>[];
  final identities = await Future.wait(
    List.generate(5, (_) => ChatIdentity.create()),
  );
  final sessions = <SecureChat>[];
  Future<List<SecureChat>> verify(
    List<Client> members,
    Data state,
    String code,
    int offset,
  ) async {
    final players = List<Data>.from(state['players']);
    final group = <SecureChat>[];
    for (var i = 0; i < members.length; i++) {
      final session = await SecureChat.start(
        identities[i + offset],
        players[i]['id'],
        code,
        state['epoch'],
        players,
      );
      group.add(session);
      sessions.add(session);
    }
    for (var i = 0; i < members.length; i++) {
      group[i].confirm(group.first.fingerprint);
      members[i].send({'op': 'verified', 'epoch': state['epoch']});
      for (final member in members) {
        await member.get('state');
      }
    }
    return group;
  }

  Future<Client> connect() async {
    final client = Client(await connectRoom(url));
    clients.add(client);
    return client;
  }

  try {
    final a = await connect();
    final b = await connect();
    a.send({
      'op': 'create',
      'name': 'A',
      'key': identities[0].publicKey,
      'title': 'Test',
      'links': {'X': 'test_user'},
      'linkConsent': roomConsentVersion,
      'custom': [
        {
          'text': 'Test?',
          'opts': ['a', 'b', 'c', 'd'],
          'key': 2,
        },
      ],
    });
    final first = await a.get('joined');
    await a.get('state');
    final join = {
      'op': 'join',
      'code': first['code'],
      'name': 'B',
      'key': identities[1].publicKey,
      'links': {},
    };
    for (final version in [null, 'expired']) {
      final withoutConsent = await connect();
      withoutConsent.send({
        ...join,
        'links': {'X': 'private'},
        'linkConsent': ?version,
      });
      await withoutConsent.get('invalid');
    }
    final rejected = await connect();
    rejected.send({...join, 'access': 'invalid'});
    await rejected.get('invalid');
    final blocked = await connect();
    blocked.send({...join, 'access': 'blocked'});
    await blocked.get('unavailable');
    b.send(join);
    await b.get('joined');
    final shared = await b.get('state');
    check(
      shared['players'][0]['links']['X'] == 'test_user' &&
          shared['players'][1]['links'].isEmpty,
      'visibility',
    );
    await a.get('state');
    a.send({'op': 'unshare'});
    for (final peer in [a, b]) {
      final updated = await peer.get('state');
      check(updated['players'][0]['links'].isEmpty, 'withdrawal');
    }
    final c = await connect();
    c.send(join);
    await c.get('unavailable');
    a.send({'op': 'chat', 'text': 'plaintext'});
    await a.get('blocked');
    final pair = await verify([a, b], shared, first['code'], 0);
    a.send(await pair.first.seal('Merhaba'));
    check(await pair.last.open(await b.get('sealed')) == 'Merhaba', 'chat');
    await a.get('accepted');
    a.send(await pair.first.seal('Tekrar'));
    await a.get('blocked');
    a.send({'op': 'ready'});
    await a.get('state');
    await b.get('state');
    b.send({'op': 'ready'});
    for (final p in [a, b]) {
      final q = await p.get('state');
      check(
        q['phase'] == 'question' && !q.containsKey('key'),
        'key before reveal',
      );
    }
    a.send({'op': 'answer', 'round': 0, 'choice': 2});
    a.send({'op': 'answer', 'round': 0, 'choice': 1});
    b.send({'op': 'answer', 'round': 0, 'choice': 0});
    for (final p in [a, b]) {
      final r = await p.get('state');
      check(
        r['key'] == 2 &&
            r['players'][0]['score'] == 100 &&
            r['players'][1]['score'] == 0,
        'scoring',
      );
    }
    check((await b.get('state'))['phase'] == 'finished', 'end');
    final log = dir
        .listSync()
        .whereType<File>()
        .expand((f) => f.readAsLinesSync())
        .map(jsonDecode)
        .toList();
    check(
      log.length == 3 &&
          log.first['sharing'] == 'granted' &&
          log.first['version'] == roomConsentVersion &&
          log.last['sharing'] == 'withdrawn' &&
          log.last['session'] == first['id'] &&
          !jsonEncode(log).contains('test_user') &&
          !jsonEncode(log).contains('private') &&
          log.first['ip'] == '127.0.0.1' &&
          log.first['port'] > 0 &&
          log.first['session'] == first['id'],
      'audit',
    );
    audit.expire(DateTime.now().add(const Duration(days: 8)));
    check(dir.listSync().isEmpty, 'expiry');
    final d = await connect();
    d.send({
      'op': 'create',
      'name': 'D',
      'key': identities[2].publicKey,
      'title': 'Dark',
      'party': true,
      'links': {},
      'pool': 'show_101',
      'count': 10,
    });
    final host = await d.get('joined');
    check((await d.get('state'))['total'] == 10, 'catalog');
    final e = await connect();
    final f = await connect();
    e.send({
      ...join,
      'code': host['code'],
      'name': 'E',
      'key': identities[3].publicKey,
    });
    final target = await e.get('joined');
    await e.get('state');
    await d.get('state');
    f.send({
      ...join,
      'code': host['code'],
      'name': 'F',
      'key': identities[4].publicKey,
    });
    final other = await f.get('joined');
    final party = await d.get('state');
    await e.get('state');
    await f.get('state');
    final group = await verify([d, e, f], party, host['code'], 2);
    d.send(await group.first.seal('direct', to: target['id']));
    check(
      await group[1].open(await e.get('sealed')) == 'direct',
      'private delivery',
    );
    await d.get('accepted');
    e.send({'op': 'mute', 'id': other['id'], 'value': true});
    e.send({'op': 'ready'});
    for (final peer in [d, e, f]) {
      await peer.get('state');
    }
    f.send(await group.last.seal('blocked', to: target['id']));
    await f.get('unreachable');
  } finally {
    for (final s in sessions) {
      s.dispose();
    }
    for (final i in identities) {
      i.dispose();
    }
    app.sweep?.cancel();
    await Future.wait(
      clients.map((client) async {
        final closed = client.ws.close();
        // Resume the paused iterator so the peer's close frame is processed.
        while (await client.events.moveNext().timeout(
          const Duration(seconds: 5),
        )) {}
        await closed;
      }),
    );
    await server.close(force: true);
    check(app.connections.isEmpty && app.rooms.isEmpty, 'room shutdown');
    await dir.delete(recursive: true);
  }
  stdout.writeln(
    'PASS: auth, block, room, event, chat, moderation, profile, consent version, withdrawal, scoring, audit, expiry, shutdown',
  );
}
