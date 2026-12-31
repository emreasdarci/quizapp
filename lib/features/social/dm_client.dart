import '../../core/services/play_mode.dart';
import '../../core/services/message_moderation_service.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase/supabase.dart';
import '../../core/services/dm_protocol.dart';
import 'live_web.dart' if (dart.library.io) 'live_socket.dart';

class Letter {
  Letter(
    this.id,
    this.peer,
    this.mine,
    this.name,
    this.text,
    this.at,
    this.removed,
  );
  final String id, peer, name, text;
  final bool mine, removed;
  final DateTime at;
  int status = 1;
}

class DmClient extends ChangeNotifier {
  DmClient(this.identity, this.name);
  final DmIdentity identity;
  final String name;
  String get address => identity.address;
  static Future<void> erase(String account) async {
    final digest = await Sha256().hash(
      utf8.encode(account.trim().toLowerCase()),
    );
    await const FlutterSecureStorage().delete(
      key: 'quiz_dm_v1_${base64Url.encode(digest.bytes)}',
    );
  }

  static Future<DmClient> load(String account, String name) async {
    const store = FlutterSecureStorage();
    final digest = await Sha256().hash(
      utf8.encode(account.trim().toLowerCase()),
    );
    final key = 'quiz_dm_v1_${base64Url.encode(digest.bytes)}';
    var seed = await store.read(key: key);
    if (seed == null) {
      seed = base64Encode(randomBytes(64));
      await store.write(key: key, value: seed);
      if (await store.read(key: key) != seed) {
        throw StateError('Storage unavailable');
      }
    }
    return DmClient(
      await DmIdentity.restore(base64Decode(seed)),
      name.characters.take(32).toString(),
    );
  }

  final letters = <String, Letter>{};
  final _pending = <String, Completer<void>>{};
  final _receipts = <String, int>{};
  final aliases = <String, String>{};
  List<Letter> thread(String peer) =>
      letters.values.where((m) => m.peer == peer).toList()
        ..sort((a, b) => a.at.compareTo(b.at));
  String label(String peer) => aliases[peer] ?? '${peer.substring(0, 8)}…';
  bool online = false, connecting = false;
  dynamic _socket;
  RealtimeChannel? _channel;
  Timer? _poll;
  bool _cloud = false;
  int _generation = 0;
  Timer? _deadline;
  Future<void> _queue = Future.value();
  void _disconnect() {
    _generation++;
    _deadline?.cancel();
    _poll?.cancel();
    _poll = null;
    _socket?.close();
    _socket = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(accounts.removeChannel(ch));
    }
    _cloud = false;
    online = false;
    connecting = false;
    _receipts.clear();
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('Offline'));
    }
    _pending.clear();
  }

  Future<void> registerDevice() async {
    if (!signedInOnline) return;
    await accounts.rpc('quiz_dm_sync', params: {'device': address});
  }

  Future<void> _syncCloudRows(int gen) async {
    final List rows =
        await accounts.rpc('quiz_dm_sync', params: {'device': address}) as List;
    for (final raw in rows.reversed) {
      if (gen != _generation) return;
      if (raw is! Map) continue;
      try {
        await _receive(Map<String, dynamic>.from(raw), gen);
      } catch (_) {
        /* Ignore unauthenticated data. */
      }
    }
  }

  Future<void> connectCloud() async {
    _disconnect();
    final gen = _generation;
    if (!signedInOnline) {
      notifyListeners();
      return;
    }
    connecting = true;
    notifyListeners();
    void lost() {
      if (gen != _generation) return;
      _disconnect();
      notifyListeners();
    }

    _deadline = Timer(const Duration(seconds: 25), lost);
    try {
      final token = accounts.auth.currentSession?.accessToken;
      if (token == null) {
        lost();
        return;
      }
      await accounts.realtime.setAuth(token);
      await _syncCloudRows(gen);
      if (gen != _generation) return;

      final channel = accounts.channel(
        'dm:$address',
        opts: const RealtimeChannelConfig(private: true),
      );
      _channel = channel;
      _cloud = true;
      final ready = Completer<void>();
      channel
          .onBroadcast(
            event: 'dm_event',
            callback: (raw) {
              final payload = unwrapRealtimePayload(raw);
              if (payload == null) return;
              _queue = _queue.then<void>((_) async {
                if (gen != _generation) return;
                try {
                  await _receive(payload, gen);
                } catch (_) {
                  /* Ignore unauthenticated data. */
                }
              });
            },
          )
          .subscribe((status, [error]) {
            if (gen != _generation) return;
            if (status == RealtimeSubscribeStatus.subscribed) {
              if (!ready.isCompleted) ready.complete();
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut ||
                status == RealtimeSubscribeStatus.closed) {
              if (!ready.isCompleted) {
                ready.completeError(error ?? StateError('Realtime error'));
              } else if (online) {
                lost();
              }
            }
          });
      await ready.future.timeout(const Duration(seconds: 18));
      if (gen != _generation) return;

      _deadline?.cancel();
      online = true;
      connecting = false;
      notifyListeners();
      _poll = Timer.periodic(const Duration(seconds: 20), (_) {
        if (gen == _generation && online) {
          unawaited(_syncCloudRows(gen).catchError((Object _) {}));
        }
      });
      for (final m in letters.values.toList()) {
        if (gen != _generation) return;
        if (!m.mine && !m.removed && m.status == 1) {
          await receipt(m, 2);
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }
    } catch (_) {
      lost();
    }
  }

  Future<void> connect(Uri uri) async {
    _disconnect();
    final gen = _generation;
    connecting = true;
    notifyListeners();
    void lost() {
      if (gen != _generation) return;
      _disconnect();
      notifyListeners();
    }

    _deadline = Timer(const Duration(seconds: 25), lost);
    try {
      final dynamic ws = await connectRoom(uri);
      if (gen != _generation) {
        ws.close();
        return;
      }
      _socket = ws;
      _queue = Future.value();
      ws.listen(
        (dynamic raw) {
          _queue = _queue
              .then<void>((_) async {
                if (gen != _generation) return;
                final Frame data = jsonDecode(raw);
                if (data.containsKey('nonce')) {
                  final proof = await identity.login(data['nonce']);
                  if (!networkPreview &&
                      accountsEnabled &&
                      !(kDebugMode &&
                          uri.scheme == 'ws' &&
                          uri.host == '127.0.0.1')) {
                    if (!signedInOnline ||
                        uri != Uri.parse(serverUrl).replace(path: '/dm')) {
                      throw StateError('Untrusted endpoint');
                    }
                    proof['access'] = accounts.auth.currentSession!.accessToken;
                    proof['terms'] = 1;
                  }
                  if (gen == _generation) ws.add(jsonEncode(proof));
                } else if (data.containsKey('rejected')) {
                  _pending
                      .remove("${data['op']}:${data['rejected']}")
                      ?.completeError(StateError('Unavailable'));
                } else if (data['synced'] == true) {
                  _deadline?.cancel();
                  online = true;
                  connecting = false;
                  notifyListeners();
                  for (final m in letters.values.toList()) {
                    if (gen != _generation) return;
                    if (!m.mine && !m.removed && m.status == 1) {
                      await receipt(m, 2);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 25),
                      );
                    }
                  }
                } else {
                  try {
                    await _receive(data, gen);
                  } catch (_) {
                    /* Ignore unauthenticated data. */
                  }
                }
              })
              .catchError((Object _) => lost());
        },
        onError: (Object _) => lost(),
        onDone: lost,
      );
    } catch (_) {
      lost();
    }
  }

  Future<void> _receive(Frame record, int gen) async {
    final Frame f = record['message'];
    final String id = f['id'];
    final mine = f['from'] == address;
    final String peer = mine ? f['to'] : f['from'];
    final previous = letters[id];
    if (previous != null &&
        (previous.removed || previous.peer != peer || previous.mine != mine)) {
      return;
    }
    final removed = f['op'] == 'undo';
    final body = await identity.open(f);
    if (!mine &&
        !removed &&
        (!MessageModerationService.instance.evaluate(body.last).allowed ||
            (body.first.isNotEmpty &&
                !MessageModerationService.instance
                    .evaluate(body.first)
                    .allowed))) {
      return;
    }
    final next = Letter(
      id,
      peer,
      mine,
      body.first,
      body.last,
      DateTime.fromMillisecondsSinceEpoch(record['created']),
      removed,
    );
    final Frame? r = record['receipt'];
    if (!removed &&
        r != null &&
        r['from'] == f['to'] &&
        r['to'] == f['from'] &&
        r['id'] == id &&
        await verifyFrame(r)) {
      if (r['op'] == 'read') next.status = 3;
      if (r['op'] == 'delivered') next.status = 2;
    }
    if (gen != _generation) return;
    if (!removed && previous != null && previous.status > next.status) {
      next.status = previous.status;
    }
    if (!mine && body.first.isNotEmpty) aliases[peer] = body.first;
    final changed =
        previous == null ||
        previous.removed != next.removed ||
        previous.status != next.status ||
        previous.text != next.text;
    letters[id] = next;
    if (mine) _pending.remove('${f['op']}:$id')?.complete();
    if (online) {
      if (changed) notifyListeners();
      if (!mine && !removed && next.status == 1) await receipt(next, 2);
    }
  }

  Future<void> receipt(Letter m, int level) async {
    if (!online ||
        m.mine ||
        m.removed ||
        m.status >= level ||
        (_receipts[m.id] ?? 0) >= level) {
      return;
    }
    _receipts[m.id] = level;
    final gen = _generation;
    try {
      final f = await identity.event(
        m.peer,
        level == 3 ? 'read' : 'delivered',
        id: m.id,
      );
      if (gen == _generation && letters[m.id]?.removed == false) {
        if (_cloud) {
          final res = await accounts.rpc(
            'quiz_dm_deliver',
            params: {'packet': f},
          );
          if (gen == _generation &&
              res is Map &&
              letters[m.id]?.removed == false) {
            _queue = _queue.then<void>((_) async {
              if (gen == _generation) {
                try {
                  await _receive(Map<String, dynamic>.from(res), gen);
                } catch (_) {}
              }
            });
          } else if (res == null) {
            _receipts.remove(m.id);
          }
        } else {
          _socket.add(jsonEncode(f));
        }
      }
    } catch (_) {
      _receipts.remove(m.id);
    }
  }

  Future<void> send(String peer, String text, {String? undo}) async {
    if (!online) throw StateError('Offline');
    if (undo == null &&
        !MessageModerationService.instance.evaluate(text).allowed) {
      throw const FormatException();
    }
    final gen = _generation;
    final f = await identity.event(
      peer,
      undo == null ? 'send' : 'undo',
      id: undo,
      name: name,
      text: text,
    );
    final key = '${f['op']}:${f['id']}';
    if (gen != _generation || _pending.containsKey(key)) {
      throw StateError('Unavailable');
    }
    final done = Completer<void>();
    _pending[key] = done;
    try {
      if (_cloud) {
        final res = await accounts
            .rpc('quiz_dm_deliver', params: {'packet': f})
            .timeout(const Duration(seconds: 12));
        if (gen != _generation) throw StateError('Offline');
        if (res is! Map) throw StateError('Unavailable');
        await (_queue = _queue.then<void>((_) async {
          if (gen == _generation) {
            await _receive(Map<String, dynamic>.from(res), gen);
          }
        }));
        if (!done.isCompleted) throw StateError('Unavailable');
        await done.future;
      } else {
        _socket.add(jsonEncode(f));
        await done.future.timeout(const Duration(seconds: 10));
      }
    } finally {
      _pending.remove(key);
    }
  }

  @override
  void dispose() {
    _disconnect();
    identity.dispose();
    super.dispose();
  }
}
