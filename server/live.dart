import 'package:dizi_film_quiz/core/services/privacy_notice.dart'
    show roomConsentVersion;
import 'accounts.dart';
import 'package:dizi_film_quiz/core/services/message_moderation_service.dart';
import 'dart:async';
import 'mailbox.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:math';
import 'package:dizi_film_quiz/core/services/handles.dart';

typedef Data = Map<String, dynamic>;
final _random = Random.secure();
String _code(int length) => List.generate(
  length,
  (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_random.nextInt(32)],
).join();

class Audit {
  final Directory directory;
  Audit(this.directory);
  void expire(DateTime now) {
    directory.createSync(recursive: true);
    for (final f in directory.listSync(followLinks: false).whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!RegExp(r'^connections-\d+\.jsonl$').hasMatch(name)) continue;
      final hour = int.parse(name.split('-').last.split('.').first);
      if (now.millisecondsSinceEpoch ~/ 3600000 - hour >= 168) f.deleteSync();
    }
  }

  void record(Player player, {bool withdrawal = false}) {
    final peer = player.peer;
    final event = {
      'session': player.id,
      if (!withdrawal) ...{
        'ip': peer.remoteAddress.address,
        'port': peer.remotePort,
      },
      if (player.links.isNotEmpty) ...{
        'sharing': withdrawal ? 'withdrawn' : 'granted',
        'version': roomConsentVersion,
        'networks': player.links.keys.toList(),
      },
    };
    final now = DateTime.now().toUtc();
    final hour = now.millisecondsSinceEpoch ~/ 3600000;
    final file = File('${directory.path}/connections-$hour.jsonl');
    file.writeAsStringSync(
      '${jsonEncode({'time': now.toIso8601String(), ...event})}\n',
      mode: FileMode.append,
      flush: true,
    );
  }
}

class Player {
  Player(this.socket, this.peer);
  final WebSocket socket;
  final HttpConnectionInfo peer;
  final id = _code(16);
  Membership? membership;
  late String name;
  late String key;
  bool verified = false;
  int lastSequence = 0;
  Map<String, String> links = {};
  final muted = <String>{};
  int score = 0;
  int? answer;
  bool ready = false;
  DateTime? lastChat;
  void send(Data data) {
    if (socket.readyState != WebSocket.open) return;
    try {
      socket.add(jsonEncode(data));
    } on StateError {
      // The sink can already be closed while the close handshake is pending.
    }
  }
}

class Room {
  Room(this.title, this.limit, this.questions, this.expires);
  final String title;
  final int limit;
  final List<Data> questions;
  final DateTime expires;
  final players = <Player>[];
  int round = 0;
  String phase = 'lobby';
  Timer? timer;
  DateTime? deadline;
  void broadcast(Data data) {
    for (final player in players) {
      player.send(data);
    }
  }

  int epoch = 0;
  void membershipChanged() {
    epoch++;
    for (final p in players) {
      p.verified = false;
      p.lastSequence = 0;
    }
  }

  void sync() {
    final reveal = phase == 'reveal';
    broadcast({
      'type': 'state',
      'epoch': epoch,
      'title': title,
      'phase': phase,
      'round': round,
      'total': questions.length,
      'players': [
        for (final p in players)
          {
            'id': p.id,
            if (p.membership != null) 'player': p.membership!.player,
            'name': p.name,
            'key': p.key,
            'verified': p.verified,
            'links': p.links,
            'ready': p.ready,
            'score': p.score,
          },
      ],
      if (phase == 'question' || reveal) ...{
        'text': questions[round]['text'],
        'opts': questions[round]['opts'],
        'left': deadline!.difference(DateTime.now()).inMilliseconds,
        if (reveal) 'key': questions[round]['key'],
      },
    });
  }

  void ask() {
    if (round >= questions.length) {
      phase = 'finished';
      sync();
      return;
    }
    phase = 'question';
    for (final p in players) {
      p.answer = null;
    }
    deadline = DateTime.now().add(const Duration(seconds: 15));
    timer = Timer(const Duration(seconds: 15), reveal);
    sync();
  }

  void reveal() {
    timer?.cancel();
    phase = 'reveal';
    for (final p in players) {
      if (p.answer == questions[round]['key']) p.score += 100;
    }
    sync();
    timer = Timer(const Duration(seconds: 3), () {
      round++;
      ask();
    });
  }

  void receive(Player p, Data msg) {
    switch (msg['op']) {
      case 'ready':
        if (phase != 'lobby') return;
        p.ready = !p.ready;
        if (players.length >= 2 && players.every((x) => x.ready)) {
          ask();
        } else {
          sync();
        }
      case 'answer':
        final choice = msg['choice'];
        if (phase != 'question' ||
            msg['round'] != round ||
            p.answer != null ||
            choice is! int ||
            choice < 0 ||
            choice > 3 ||
            !DateTime.now().isBefore(deadline!)) {
          return;
        }
        p.answer = choice;
        if (players.every((x) => x.answer != null)) reveal();
      case 'mute':
        final target = msg['id'];
        if (target is String &&
            target != p.id &&
            players.any((x) => x.id == target)) {
          if (msg['value'] == true) {
            p.muted.add(target);
          } else {
            p.muted.remove(target);
          }
        }
      case 'chat':
        p.send({'type': 'blocked'});
      case 'verified':
        if (msg['epoch'] == epoch && !p.verified && players.length > 1) {
          p.verified = true;
          sync();
        }
      case 'sealed':
        final now = DateTime.now();
        final boxes = msg['boxes'];
        final seq = msg['seq'];
        final to = msg['to'];
        if (!p.verified ||
            msg['epoch'] != epoch ||
            msg.containsKey('text') ||
            boxes is! Map ||
            seq is! int ||
            seq <= p.lastSequence ||
            (p.lastChat != null &&
                now.difference(p.lastChat!).inMilliseconds < 2000)) {
          p.send({'type': 'blocked'});
          return;
        }
        final targets = players
            .where((x) => x != p && (to == null || x.id == to))
            .toList();
        if (targets.isEmpty ||
            targets.length != boxes.length ||
            targets.any((x) => !x.verified || !boxes.containsKey(x.id)) ||
            (to != null &&
                (targets.first.muted.contains(p.id) || p.muted.contains(to)))) {
          p.send({'type': 'unreachable'});
          return;
        }
        for (final box in boxes.values) {
          if (box is! String ||
              box.length < 40 ||
              box.length > 2040 ||
              !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(box) ||
              box.length % 4 != 0) {
            p.send({'type': 'blocked'});
            return;
          }
        }
        p.lastSequence = seq;
        p.lastChat = now;
        for (final peer in targets) {
          if (peer.muted.contains(p.id)) continue;
          peer.send({
            'type': 'sealed',
            'id': p.id,
            'seq': seq,
            'epoch': epoch,
            'box': boxes[peer.id],
            'to': ?to,
          });
        }
        p.send({'type': 'accepted', 'seq': seq, 'epoch': epoch});
    }
  }
}

class LiveServer {
  final Set<String> allowedOrigins;
  final Authenticate? authenticate;
  final InboxStore? store;
  LiveServer(
    this.audit,
    Data pack, {
    required this.authenticate,
    this.store,
    this.allowedOrigins = const {},
  }) {
    final answers = {
      for (final a in pack['question_secrets'])
        a['questionId']: a['correctIndex'],
    };
    final titles = {
      for (final show in pack['shows']) show['id']: show['title'],
    };
    for (final q in pack['questions']) {
      if (!['text', 'classic'].contains(q['questionType'])) continue;
      for (final key in [q['showId'], ...q['allCategoryKeys']]) {
        catalog.putIfAbsent(key, () => []).add({
          'text': {
            for (final lang in ['tr', 'en'])
              lang:
                  key == q['showId'] ||
                      q['text'][lang].contains(titles[q['showId']][lang])
                  ? q['text'][lang]
                  : "${titles[q['showId']][lang]}\n${q['text'][lang]}",
          },
          'opts': q['options'],
          'key': answers[q['id']],
        });
      }
    }
  }
  final Audit audit;
  final catalog = <String, List<Data>>{};
  final rooms = <String, Room>{};
  final connections = <WebSocket>{};
  Timer? sweep;
  void serve(HttpServer server) {
    final mail = authenticate != null && store == null
        ? null
        : Mailbox(
            Directory('${audit.directory.path}/dm'),
            authenticate: authenticate,
            store: store,
          );
    audit.expire(DateTime.now());
    sweep = Timer.periodic(const Duration(minutes: 1), (_) {
      audit.expire(DateTime.now());
      for (final r in rooms.values.toList()) {
        if (DateTime.now().isAfter(r.expires)) {
          for (final p in r.players.toList()) {
            p.socket.close(1000, 'expired');
          }
        }
      }
    });
    server.listen((request) async {
      final peer = request.connectionInfo;
      if (peer == null ||
          !{'/room', '/dm'}.contains(request.uri.path) ||
          (request.uri.path == '/dm' && mail == null) ||
          connections.length >= 500 ||
          (request.headers.value('origin') != null &&
              !allowedOrigins.contains(request.headers.value('origin'))) ||
          !WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = 403;
        await request.response.close();
        return;
      }
      try {
        final ws = await WebSocketTransformer.upgrade(
          request,
          compression: CompressionOptions.compressionOff,
        );
        ws.pingInterval = const Duration(seconds: 20);
        connections.add(ws);
        if (request.uri.path == '/dm') {
          try {
            await mail!.serve(ws);
          } finally {
            connections.remove(ws);
          }
        } else {
          handle(Player(ws, peer));
        }
      } catch (_) {
        return;
      }
    }, onDone: () => sweep?.cancel());
  }

  Room create(Data d) {
    final event = d['custom'];
    final list = <Data>[];
    if (event != null) {
      if (event is! List || event.isEmpty || event.length > 15) {
        throw const FormatException();
      }
      for (final row in event) {
        final text = (row['text'] as String).trim();
        final options = (row['opts'] as List)
            .cast<String>()
            .map((v) => v.trim())
            .toList();
        final key = row['key'] as int;
        if (!MessageModerationService.instance.evaluate(text).allowed ||
            options.any(
              (v) => !MessageModerationService.instance.evaluate(v).allowed,
            ) ||
            text.isEmpty ||
            text.length > 300 ||
            options.length != 4 ||
            options.any((o) => o.isEmpty || o.length > 120) ||
            options.map((v) => v.toLowerCase()).toSet().length != 4 ||
            key < 0 ||
            key > 3) {
          throw const FormatException();
        }
        list.add({
          'text': {'tr': text, 'en': text},
          'opts': [
            for (final opt in options) {'tr': opt, 'en': opt},
          ],
          'key': key,
        });
      }
    } else {
      final pool = catalog[d['pool']];
      if (pool == null || ![5, 10, 15].contains(d['count'])) {
        throw const FormatException();
      }
      list.addAll((pool.toList()..shuffle(_random)).take(d['count']));
    }
    final title = (d['title'] as String).trim();
    if (!MessageModerationService.instance.evaluate(title).allowed ||
        title.isEmpty ||
        title.length > 150 ||
        list.isEmpty) {
      throw const FormatException();
    }
    return Room(
      title,
      d['party'] == true ? 12 : 2,
      list,
      DateTime.now().add(const Duration(hours: 2)),
    );
  }

  Future<void> handle(Player p) async {
    Room? room;
    String code = '';
    final timeout = Timer(const Duration(seconds: 10), () => p.socket.close());
    var burst = 0;
    final reset = Timer.periodic(const Duration(seconds: 1), (_) => burst = 0);
    try {
      await for (final raw in p.socket) {
        if (raw is! String || raw.length > 28000 || ++burst > 12) break;
        final msg = jsonDecode(raw) as Data;
        if (room == null) {
          if (authenticate != null) {
            if (msg['terms'] != 1) break;
            p.membership = await authenticate!(msg['access'] as String);
            if (p.socket.readyState != WebSocket.open) break;
          }
          p.name = (msg['name'] as String).trim();
          if (p.name.isEmpty ||
              p.name.length > 40 ||
              !MessageModerationService.instance.evaluate(p.name).allowed) {
            break;
          }
          p.key = msg['key'] as String;
          if (p.key.length != 44 ||
              base64Decode(p.key).length != 32 ||
              base64Encode(base64Decode(p.key)) != p.key) {
            break;
          }
          p.links = checkedHandles(msg['links'] as Map);
          if (p.links.isNotEmpty && msg['linkConsent'] != roomConsentVersion) {
            p.send({'type': 'invalid'});
            break;
          }
          if (p.links.values.any(
            (v) => !MessageModerationService.instance.evaluate(v).allowed,
          )) {
            break;
          }
          if (msg['op'] == 'create') {
            do {
              code = _code(6);
            } while (rooms.containsKey(code));
            room = create(msg);
          } else if (msg['op'] == 'join') {
            code = msg['code'] as String;
            room = rooms[code];
          }
          if (room == null ||
              room.phase != 'lobby' ||
              room.players.length >= room.limit ||
              room.players.any(
                (x) =>
                    x.key == p.key ||
                    (p.membership != null &&
                        p.membership!.excludes(x.membership!)),
              )) {
            p.send({'type': 'unavailable'});
            break;
          }
          audit.record(p);
          rooms[code] = room;
          room.players.add(p);
          room.membershipChanged();
          timeout.cancel();
          p.send({'type': 'joined', 'id': p.id, 'code': code});
          room.sync();
        } else if (msg['op'] == 'unshare') {
          if (p.links.isNotEmpty) {
            // A failed audit write closes this connection and removes the player.
            audit.record(p, withdrawal: true);
            p.links = {};
            room.sync();
          }
        } else {
          room.receive(p, msg);
        }
      }
    } catch (_) {
      p.send({'type': 'invalid'});
    } finally {
      timeout.cancel();
      reset.cancel();
      connections.remove(p.socket);
      if (room != null && room.players.remove(p)) {
        room.membershipChanged();
        if (room.players.isEmpty) {
          room.timer?.cancel();
          rooms.remove(code);
        } else if (room.players.length < 2 &&
            room.phase != 'lobby' &&
            room.phase != 'finished') {
          room.timer?.cancel();
          room.phase = 'aborted';
          room.sync();
        } else {
          room.sync();
        }
      }
      p.socket.pingInterval = null;
      await p.socket.close();
    }
  }
}

Future<void> main() async {
  final env = Platform.environment;
  final context = SecurityContext()
    ..useCertificateChain(env['QUIZ_CERT']!)
    ..usePrivateKey(env['QUIZ_KEY']!);
  final audit = Audit(Directory(env['QUIZ_PRIVATE_DIR']!));
  final app = LiveServer(
    audit,
    jsonDecode(await File('assets/data/quiz_pack.json').readAsString()),
    store: env['QUIZ_LOCAL_TEST'] == '1' ? null : InboxStore(env),
    authenticate: env['QUIZ_LOCAL_TEST'] == '1' ? null : verifier(env),
    allowedOrigins: (env['QUIZ_WEB_ORIGINS'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where(
          (s) =>
              s.startsWith('https://') ||
              s == 'http://127.0.0.1:8793' ||
              s == 'http://localhost:8793',
        )
        .toSet(),
  );
  final server = await HttpServer.bindSecure(
    env['QUIZ_LOCAL_TEST'] == '1'
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4,
    int.parse(env['QUIZ_PORT'] ?? '8443'),
    context,
  );
  app.serve(server);
}
