import 'package:dizi_film_quiz/features/social/chat_safety.dart';
import 'package:dizi_film_quiz/features/social/chat_thread.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Report includes only selected incoming message. Block requires confirmation and no evidence.',
    (tester) async {
      final calls = <(String, String?)>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) {
              Future<void> run(
                ChatSafetyAction action, [
                SocialChatMessage? message,
              ]) async {
                await moderateChat(
                  context,
                  action: action,
                  player: 'peer',
                  name: 'Ada',
                  en: false,
                  message: message?.text,
                  messageId: message?.id,
                  threadId: 'chat1',
                  submit: (player, {evidence}) async {
                    calls.add((player, evidence));
                  },
                );
              }

              return Scaffold(
                appBar: AppBar(
                  actions: [ChatSafetyMenu(en: false, onSelected: run)],
                ),
                body: ChatThread(
                  en: false,
                  onSend: (_) async {},
                  onReport: (m) => run(ChatSafetyAction.report, m),
                  messages: const [
                    SocialChatMessage(
                      id: '1',
                      senderName: 'Ada',
                      text: 'ilk mesaj',
                      isMine: false,
                    ),
                    SocialChatMessage(
                      id: '2',
                      senderName: 'Ada',
                      text: 'seçilen mesaj',
                      isMine: false,
                    ),
                    SocialChatMessage(
                      id: '3',
                      senderName: 'Ben',
                      text: 'benim mesajım',
                      isMine: true,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.text('benim mesajım'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.longPress(find.text('seçilen mesaj'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Bildir'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Taciz veya hakaret'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bildir'));
      await tester.pumpAndSettle();
      expect(calls.single, (
        'peer',
        'Taciz veya hakaret • thread=chat1 • message=2 • seçilen mesaj',
      ));
      for (final choice in ['Vazgeç', 'Engelle']) {
        await tester.tap(find.byTooltip('Sohbet güvenliği'));
        await tester.pumpAndSettle();
        expect(find.text('Kullanıcıyı bildir'), findsOneWidget);
        await tester.tap(find.text('Mesajları engelle'));
        await tester.pumpAndSettle();
        expect(calls.length, 1);
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
      }
      expect(calls.last, ('peer', null));
    },
  );
}
