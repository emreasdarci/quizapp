import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/features/social/live_room.dart';
import 'package:dizi_film_quiz/features/social/chat_safety.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'During a question only incoming messages have safety actions and blocking keeps the quiz open',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = DemoBackend.instance;
      b.language = 'tr';
      b.signIn(username: 'Ece', email: '', action: 'guest');
      addTearDown(b.endSession);
      final calls = <(String, String?)>[];
      Map<String, dynamic> player(String id, String name) => {
        'id': id,
        'player': 'user-$id',
        'name': name,
        'score': 5,
        'ready': true,
        'links': <String, String>{},
      };
      final me = player('a', 'Ece'),
          other = player('b', 'Deniz'),
          third = player('c', 'Can');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: LiveRoom(
            const {'op': 'matchmake', 'pool': 'tr_003', 'title': 'Gibi'},
            '',
            const {},
            submitModeration: (id, {evidence}) async {
              calls.add((id, evidence));
            },
            previewSeed: {
              'me': 'a',
              'code': 'ABC123',
              'state': {
                'type': 'state',
                'phase': 'question',
                'title': 'Gibi',
                'round': 1,
                'total': 10,
                'epoch': 1,
                'left': 11000,
                'text': {'tr': 'Soru metni', 'en': 'Question'},
                'opts': [
                  for (final v in ['A', 'B', 'C', 'D']) {'tr': v, 'en': v},
                ],
                'players': [me, other, third],
              },
              'quickChat': [
                {...other, 'body': 'İlk mesaj'},
                {...me, 'body': 'Benim mesajım'},
                {...other, 'body': 'Tepki', 'isReaction': true},
                {...third, 'body': 'Merhaba'},
              ],
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Sohbet'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatSafetyMenu), findsNWidgets(3));
      await tester.longPress(find.text('İlk mesaj'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Taciz veya hakaret'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bildir'));
      await tester.pumpAndSettle();
      expect(calls.single, (
        'user-b',
        'Taciz veya hakaret • room=ABC123 • İlk mesaj',
      ));
      expect(find.text('İlk mesaj'), findsOneWidget);
      await tester.tap(find.byType(ChatSafetyMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesajları engelle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Engelle'));
      await tester.pumpAndSettle();
      expect(calls.last, ('user-b', null));
      expect(find.text('İlk mesaj'), findsNothing);
      expect(find.text('Tepki'), findsNothing);
      expect(find.text('Benim mesajım'), findsOneWidget);
      expect(find.text('Merhaba'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();
      expect(find.text('Sohbet'), findsOneWidget);
    },
  );
}
