import 'package:flutter/material.dart';
import 'package:dizi_film_quiz/features/profile/avatar_picker_sheet.dart';
import 'package:dizi_film_quiz/features/profile/favorite_shows_picker.dart';
import 'package:dizi_film_quiz/features/auth/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/studio.dart';
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/core/widgets/tactile_button.dart';
import 'package:dizi_film_quiz/features/home/home_screen.dart';
import 'package:dizi_film_quiz/features/profile/profile_screen.dart';
import 'package:dizi_film_quiz/features/events/events_hub_screen.dart';
import 'package:dizi_film_quiz/features/leaderboard/leaderboard_and_rank_screen.dart';
import 'package:dizi_film_quiz/features/rooms/create_custom_room_screen.dart';
import 'package:dizi_film_quiz/features/quiz_room/quiz_room_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final backend = DemoBackend.instance;
  setUpAll(() async {
    await AppTranslations.instance.loadAll();
    await backend.loadPack();
    backend.signIn(
      username: 'Test',
      email: 'test@example.org',
      action: 'guest',
    );
  });
  test('Catalog and bundled clues are playable', () {
    final round = backend.questionsForRoom('ROOM-show_101');
    expect(round.length, 10);
    expect(round.every((q) => q.showId == 'show_101'), isTrue);
    final audio = backend.questions.where(
      (q) => q.questionType == 'audio_clue',
    );
    expect(
      audio.where((q) => q.audioAsset != null).length,
      greaterThanOrEqualTo(6),
    );
    expect(audio.any((q) => q.audioAsset == null), isFalse);
  });
  testWidgets(
    'Two correct picks show a combo, timeout reveals the next answer',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const QuizRoomScreen(roomId: 'ROOM-show_101', questionCount: 3),
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.pump(const Duration(milliseconds: 550));
        final q = backend.questions.firstWhere(
          (q) =>
              q.showId == 'show_101' &&
              find.text(q.textTr).evaluate().isNotEmpty,
        );
        final index = backend.getRevealCorrectIndex(q.id);
        final option = find.byType(QuizOptionTile).at(index);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        if (i == 1) expect(find.text('2 doğru üst üste!'), findsOneWidget);
        final next = find.text('Sonraki Soru →');
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('4s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('DOĞRU'), findsOneWidget);
      expect(find.text('2 doğru üst üste!'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  final pages = <String, Widget>{
    'login': LoginScreen(onSignedIn: () {}, onLanguageChanged: (_) {}),
    'avatars': const Scaffold(body: AvatarPickerSheet()),
    'favorites': const Scaffold(body: FavoriteShowsPickerSheet()),
    'home': HomeScreen(onLoggedOut: () {}, onLanguageChanged: (_) {}),
    'profile': ProfileScreen(onLanguageChanged: (_) {}),
    'events': const EventsHubScreen(),
    'ranking': const LeaderboardAndRankScreen(),
    'rooms': const CreateCustomRoomScreen(),
    'quiz': const QuizRoomScreen(roomId: 'ROOM-show_101', questionCount: 1),
  };
  for (final entry in pages.entries) {
    testWidgets('Compact layout: ${entry.key}', (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() {
        Studio.instance.setMotion(true);
        Studio.instance.setSound(true);
      });
      for (final dark in [false, true]) {
        Studio.instance.setMotion(!dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            home: entry.value,
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        if (entry.key == 'home') {
          await tester.enterText(find.byType(TextField).first, 'Dark');
          await tester.pumpAndSettle();
          expect(find.text('Dark'), findsWidgets);
        }
        if (entry.key == 'quiz') {
          final first = find.byType(QuizOptionTile).first;
          await tester.ensureVisible(first);
          await tester.tap(first);
          await tester.pump();
          expect(find.text('DOĞRU'), findsOneWidget);
          final results = find.text('Sonuçları Gör →');
          await tester.ensureVisible(results);
          await tester.tap(results);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('claim_2x_button')), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 500));
        }
        if (entry.key == 'profile') {
          for (final key in ['sound', 'motion']) {
            final tile = find.byKey(Key(key));
            await tester.scrollUntilVisible(
              tile,
              180,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(tile);
            await tester.pumpAndSettle();
          }
          expect(Studio.instance.motion, dark);
          expect(Studio.instance.sound, dark);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }
}
