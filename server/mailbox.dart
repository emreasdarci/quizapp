import 'accounts.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dizi_film_quiz/core/services/dm_protocol.dart';

/// Single server process. One canonical ciphertext per message, two indexes.
class Mailbox {
  Mailbox(this.root, {this.authenticate, this.store}) {
    if ((authenticate == null) != (store == null)) {
      throw ArgumentError('Incomplete mailbox configuration');
    }
  }
  final Authenticate? authenticate;
  final InboxStore? store;
  final Directory root;
  final _online = <String, Set<WebSocket>>{};
  Directory _index(String address) {
    final key = base64Url
        .decode(base64Url.normalize(address))
        .map((n) => n.toRadixString(16).padLeft(2, '0'))
        .join();
    return Directory('${root.path}/$key');
  }

  File _file(String id) =>
      File('${root.path}/messages/${id.substring(0, 2)}/$id.json');
  void _store(File file, Frame record) {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(jsonEncode(record), flush: true);
    temp.renameSync(file.path);
  }

  void _apply(Frame event) {
    final String id = event['id'], from = event['from'], to = event['to'];
    final file = _file(id);
    final op = event['op'];
    late Frame record;
    if (op == 'send') {
      if (file.existsSync()) return;
      for (final who in [from, to]) {
        File('${_index(who).path}/$id').createSync(recursive: true);
      }
      record = {
        'message': event,
        'created': DateTime.now().millisecondsSinceEpoch,
      };
    } else {
      if (!file.existsSync()) return;
      record = jsonDecode(file.readAsStringSync());
      final m = record['message'];
      if (m['op'] != 'send') return;
      if (op == 'undo') {
        if (m['from'] != from || m['to'] != to) return;
        record['message'] = event;
        record.remove('receipt');
      } else {
        if (m['from'] != to ||
            m['to'] != from ||
            record['receipt']?['op'] == 'read' ||
            record['receipt']?['op'] == op) {
          return;
        }
        record['receipt'] = event;
      }
    }
    _store(file, record);
    for (final who in [from, to]) {
      for (final ws in _online[who] ?? <WebSocket>{}) {
        ws.add(jsonEncode(record));
      }
    }
  }

  Future<void> serve(WebSocket ws) async {
    final nonce = randomId();
    final deadline = Timer(const Duration(seconds: 12), () => ws.close());
    String? user;
    Membership? membership;
    final lifetime = Timer(const Duration(minutes: 45), () => ws.close());
    var count = 0;
    final limit = Timer.periodic(const Duration(seconds: 1), (_) => count = 0);
    try {
      ws.add(jsonEncode({'nonce': nonce}));
      await for (final raw in ws) {
        if (raw is! String || raw.length > 7600 || ++count > 100) break;
        final Frame f = jsonDecode(raw);
        if (user == null) {
          if (!await verifyLogin(f['address'], nonce, f['proof'])) break;
          if (authenticate != null) {
            if (f['terms'] != 1) break;
            membership = await authenticate!(f['access'] as String);
          }
          user = f['address'] as String;
          deadline.cancel();
          final index = _index(user);
          if (store != null) {
            final List rows = await store!.call('quiz_sync', {
              'who': membership!.player,
              'device': user,
            });
            for (final row in rows.reversed) {
              ws.add(jsonEncode(row));
            }
          } else if (index.existsSync()) {
            (_online[user] ??= {}).add(ws);
            await for (final entry in index.list(followLinks: false)) {
              final id = entry.uri.pathSegments.last;
              if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) continue;
              final file = _file(id);
              if (file.existsSync()) {
                final Frame data = jsonDecode(file.readAsStringSync());
                final msg = data['message'];
                if (msg['from'] == user || msg['to'] == user) {
                  ws.add(jsonEncode(data));
                }
              }
            }
          }
          (_online[user] ??= {}).add(ws);
          ws.add('{"synced":true}');
        } else {
          if (f['from'] != user || !await verifyFrame(f)) break;
          if (store == null) {
            _apply(f);
          } else {
            final data = await store!.call('quiz_deliver', {
              'who': membership!.player,
              'packet': f,
            });
            if (data == null) {
              ws.add(jsonEncode({'rejected': f['id'], 'op': f['op']}));
            } else {
              for (final addr in [user, f['to']]) {
                for (final dest in _online[addr] ?? <WebSocket>{}) {
                  if (dest.readyState == WebSocket.open) {
                    dest.add(jsonEncode(data));
                  }
                }
              }
            }
          }
        }
      }
    } catch (_) {
      // Invalid frames terminate this connection only.
    } finally {
      deadline.cancel();
      limit.cancel();
      lifetime.cancel();
      if (user != null) {
        _online[user]?.remove(ws);
        if (_online[user]?.isEmpty == true) _online.remove(user);
      }
      ws.pingInterval = null;
      await ws.close();
    }
  }
}
