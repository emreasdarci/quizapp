import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/services/dm_protocol.dart';
import 'package:dizi_film_quiz/features/social/chat_thread.dart';
import 'package:dizi_film_quiz/features/social/dm_client.dart';
import '../server/mailbox.dart';

Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 250 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(ok(), isTrue);
}

void main() {
  test('DM proofs bind both keys, recipient and operation', () async {
    final a = await DmIdentity.restore(randomBytes(64)),
        b = await DmIdentity.restore(randomBytes(64));
    final proof = await a.login('one');
    expect(await verifyLogin(a.address, 'two', proof['proof']), isFalse);
    final f = await a.event(b.address, 'send', text: 'gizli');
    expect(jsonEncode(f), isNot(contains('gizli')));
    expect((await b.open(f)).last, 'gizli');
    expect(await verifyFrame({...f, 'op': 'undo'}), isFalse);
    expect(await verifyFrame({...f, 'box': 'damaged'}), isFalse);
    expect(await verifyFrame({...f, 'to': a.address}), isFalse);
    a.dispose();
    b.dispose();
  });
  test(
    'Offline delivery, signed read, reconnect and withdrawal on disk',
    () async {
      final dir = await Directory.systemTemp.createTemp('quiz-dm');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final box = Mailbox(dir);
      server.listen((req) async {
        await box.serve(await WebSocketTransformer.upgrade(req));
      });
      final uri = Uri.parse('ws://127.0.0.1:${server.port}/dm');
      final seed = randomBytes(64);
      final a = DmClient(await DmIdentity.restore(randomBytes(64)), 'Deniz');
      var b = DmClient(await DmIdentity.restore(seed), 'Ece');
      try {
        await a.connect(uri);
        await until(() => a.online);
        await a.send(b.address, 'gizli mesaj');
        final id = a.letters.keys.single;
        expect(a.letters[id]!.status, 1);
        final file = dir
            .listSync(recursive: true)
            .whereType<File>()
            .singleWhere((f) => f.path.endsWith('.json'));
        final before = jsonDecode(file.readAsStringSync())['message']['box'];
        expect(file.readAsStringSync(), isNot(contains('gizli mesaj')));
        await b.connect(uri);
        await until(() => a.letters[id]?.status == 2);
        expect(b.letters[id]!.text, 'gizli mesaj');
        await b.receipt(b.letters[id]!, 3);
        await until(() => a.letters[id]?.status == 3);
        await b.send(a.address, stickers.first);
        expect(stickerAsset(b.letters.values.last.text), isNotNull);
        b.dispose();
        b = DmClient(await DmIdentity.restore(seed), 'Ece');
        await b.connect(uri);
        await until(() => b.online);
        expect(b.letters[id]!.status, 3);
        await a.send(b.address, '', undo: id);
        await until(() => b.letters[id]?.removed == true);
        expect(b.letters[id]!.text, isEmpty);
        expect(file.readAsStringSync(), isNot(contains(before)));
        b.dispose();
        b = DmClient(await DmIdentity.restore(seed), 'Ece');
        await b.connect(uri);
        await until(() => b.online);
        expect(b.letters[id]!.removed, isTrue);
      } finally {
        a.dispose();
        b.dispose();
        await server.close(force: true);
        await dir.delete(recursive: true);
      }
    },
  );
  testWidgets('Sticker picker, ticks and unsend action', (tester) async {
    String? sent, undone;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatThread(
            en: false,
            messages: const [
              SocialChatMessage(
                id: '1',
                senderName: '',
                text: 'Selam',
                isMine: true,
                status: 3,
              ),
              SocialChatMessage(
                id: '2',
                senderName: '',
                text: '',
                isMine: false,
                removed: true,
              ),
            ],
            onSend: (s) async {
              sent = s;
            },
            onUndo: (id) async {
              undone = id;
            },
          ),
        ),
      ),
    );
    expect(find.byTooltip('Okundu'), findsOneWidget);
    expect(find.text('Göndermekten vazgeçti'), findsOneWidget);
    await tester.longPress(find.text('Selam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Herkesten sil'));
    await tester.pumpAndSettle();
    expect(undone, '1');
    await tester.tap(find.byTooltip('Çıkartmalar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(sent, stickers.first);
  });
}
