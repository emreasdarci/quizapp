import 'dart:io';
import 'package:dizi_film_quiz/core/services/privacy_notice.dart';
import 'package:dizi_film_quiz/features/auth/account.dart';
import 'package:dizi_film_quiz/features/privacy/privacy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../tool/render_privacy.dart' as web;

void main() {
  test(
    'Published draft matches both in-app notices and preserves store anchors',
    () {
      final html = File(
        'store/privacy.html',
      ).readAsStringSync().replaceAll('\r\n', '\n');
      expect(html, web.renderPrivacy());
      expect(html, contains('info@quizapp.blog'));
      expect(html, contains('quizapp.blog'));
      expect(html, contains('Apple iCloud+'));
      expect(html, contains('Resend'));
      expect(html, contains('Google AdMob'));
      expect(html, isNot(contains('Reklam veya kullanıcı takibi yapmayız')));
      expect(html, isNot(contains('emreasdarci@icloud.com')));
      for (final id in ['sil', 'support', 'english', 'kvkk', 'kurallar']) {
        expect(html, contains('id="$id"'));
      }
    },
  );

  for (final en in [false, true]) {
    testWidgets(
      'Notice accessible before account submission without consent ($en)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AccountSheet(en: en)),
          ),
        );
        expect(find.byType(CheckboxListTile), findsNothing);
        await tester.tap(find.text(noticeTitle(en)));
        await tester.pumpAndSettle();
        expect(find.textContaining('Frankfurt'), findsOneWidget);
        expect(find.textContaining('info@quizapp.blog'), findsWidgets);
        expect(find.textContaining('quizapp.blog'), findsWidgets);
        expect(find.textContaining('30 '), findsOneWidget);
        expect(find.byType(CheckboxListTile), findsNothing);
        Navigator.pop(tester.element(find.byType(SelectableText).first));
        await tester.pumpAndSettle();
        final create = find.text(en ? 'Create account' : 'Hesap oluştur');
        await tester.ensureVisible(create);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text(noticeTitle(en)), findsOneWidget);
        expect(find.byType(CheckboxListTile), findsOneWidget);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isFalse,
        );
        expect(
          find.textContaining(en ? 'accept these rules' : 'Kuralları kabul'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('Room consent is specific, optional and never carried over', (
    tester,
  ) async {
    Map<String, String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await chooseRoomSharing(context, false, {
                  'Instagram': 'ada',
                  'X': 'ikinci',
                });
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('open');
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Açık rıza veriyorum'),
          )
          .onPressed,
      isNull,
    );
    await tap('Instagram');
    await tap('Açık rıza veriyorum');
    expect(result, {'Instagram': 'ada'});
    await tap('open');
    expect(
      tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .every((e) => e.value == false),
      isTrue,
    );
    await tap('Paylaşma');
    expect(result, isNull);
  });
}
