import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/handles.dart';
import 'package:dizi_film_quiz/core/services/play_mode.dart';
import 'package:dizi_film_quiz/features/home/home_screen.dart';
import 'package:dizi_film_quiz/features/profile/social_links.dart';
import 'package:dizi_film_quiz/features/quiz_room/quiz_room_screen.dart';
import 'package:dizi_film_quiz/features/rooms/create_custom_room_screen.dart';
import 'package:dizi_film_quiz/features/social/live_room.dart';
import 'package:dizi_film_quiz/features/social/match_chat_drawer.dart';
import 'package:dizi_film_quiz/features/events/events_hub_screen.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final b = DemoBackend.instance;
  void login(String user) =>
      b.signIn(username: user, email: '$user@test.test', action: 'test');
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppTranslations.instance.loadAll();
    await b.loadPack();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    login('Alice');
  });
  test(
    'Event schedule, isolation, retention, validation and answer key',
    () async {
      b.currentUser!.rankPoints = DemoBackend.customQuestionMinRp;
      final start = DateTime.now().add(const Duration(days: 1));
      final event = b.createCustomEvent(
        title: 'Quiz',
        eventType: 'test',
        scheduledAtLabel: 'tomorrow',
        startsAt: start,
        draftQuestions: [
          for (int i = 0; i < 15; i++)
            (text: 'Q$i', options: ['a', 'b', 'c', 'd'], correctIndex: i % 4),
        ],
      );
      expect(b.questionsForRoom('EVENT_${event.id}'), isEmpty);
      expect(b.questionsForRoom('EVENT_missing'), isEmpty);
      expect(await b.saveEvents(), isTrue);
      login('Bob');
      await b.restoreEvents();
      expect(b.findEventByCode(event.inviteCode), isNull);
      login('Alice');
      await b.restoreEvents();
      final loaded = b.findEventByCode(event.inviteCode)!;
      expect(
        loaded.startsAt.millisecondsSinceEpoch,
        start.millisecondsSinceEpoch,
      );
      expect(loaded.customQuestions, hasLength(15));
      expect(b.getRevealCorrectIndex(loaded.customQuestions.last.id), 2);
      expect(
        () => b.createCustomEvent(
          title: 'Invalid',
          eventType: 'test',
          scheduledAtLabel: 'now',
          draftQuestions: [
            (text: 'Q', options: ['a', 'A', 'c', 'd'], correctIndex: 0),
          ],
        ),
        throwsA(isA<DemoFunctionsException>()),
      );
    },
  );
  test('Social links accept only supported handles', () {
    expect(checkedHandles({'Instagram': ' @ada ', 'X': ''}), {
      'Instagram': 'ada',
    });
    expect(
      () => checkedHandles({'X': 'https://example.test'}),
      throwsFormatException,
    );
    expect(() => checkedHandles({'Unknown': 'name'}), throwsFormatException);
  });
  test('Chat rejects empty, abusive and rapid sends', () {
    expect(() => b.sendChatMessage(' '), throwsFormatException);
    expect(() => b.sendChatMessage('s.1.k.t.i.r'), throwsFormatException);
    expect(b.sendChatMessage(' Merhaba ').displayText, 'Merhaba');
    expect(() => b.sendChatMessage('Merhaba'), throwsException);
  });
  testWidgets('Live setup defaults to no sharing and refuses plain websocket', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiveRoom(
          const {'op': 'join'},
          'ws://localhost',
          const {'Instagram': 'Ada'},
        ),
      ),
    );
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sunucu adresini'), findsOneWidget);
  });
  testWidgets('Profile editor stores and removes optional handles', (
    tester,
  ) async {
    final uid = b.currentUser!.uid;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SocialLinks(uid: uid)),
      ),
    );
    await tester.pumpAndSettle();
    for (final value in ['@sinemasever', '']) {
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, value);
      await tester.ensureVisible(find.text('Kaydet'));
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(
        (await profileLinks(uid))['Instagram'],
        value.isEmpty ? null : 'sinemasever',
      );
    }
  });
  testWidgets('Event editor fits a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const EventsHubScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Etkinlik Oluştur'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  test('Serverless Supabase live mode and broadcast unwrapping', () {
    expect(accountsEnabled, isTrue);
    expect(liveEnabled, isTrue);
    expect(
      unwrapRealtimePayload({
        'event': 'room_state',
        'payload': {'phase': 'lobby', 'epoch': 1},
      }),
      {'phase': 'lobby', 'epoch': 1},
    );
    expect(unwrapRealtimePayload({'phase': 'reveal'}), {'phase': 'reveal'});
    expect(unwrapRealtimePayload('invalid'), isNull);
  });
  testWidgets(
    'Live controls, inbox, join code and match chat are discoverable without QUIZ_SERVER',
    (tester) async {
      login('Alice');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HomeScreen(onLoggedOut: () {}, onLanguageChanged: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mesajlar'), findsOneWidget);
      expect(find.text('Kodla katıl'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const CreateCustomRoomScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('live_create')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const QuizRoomScreen(
            roomId: 'ROOM-show_101',
            questionCount: 1,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 550));
      await tester.tap(find.byTooltip('Sohbet'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(MatchChatDrawer), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  testWidgets(
    'LiveRoom serverless mode requires online login instead of WSS URL',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiveRoom(const {'op': 'join', 'code': 'ABC234'}, '', const {}),
        ),
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('yeniden giriş yap'), findsOneWidget);
    },
  );
}
