import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/features/quiz_room/quiz_room_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final backend = DemoBackend.instance;
  setUpAll(() async {
    await backend.loadPack();
    backend.signIn(
      username: 'Test',
      email: 'test@example.org',
      action: 'guest',
    );
  });

  test(
    'Scene round assets, answers and category membership survive import',
    () async {
      final rows = backend.questions
          .where((q) => q.id.startsWith('scene01_'))
          .toList();
      expect(rows.length, 52);
      expect(rows.map((q) => q.showId).toSet().length, 52);
      final categories = rows.expand((q) => q.allCategoryKeys).toSet();
      expect(categories, containsAll(backend.categories.map((c) => c.id)));
      final slots = List.filled(4, 0);
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final paths = manifest.listAssets().toSet();
      final raw = jsonDecode(
        await rootBundle.loadString('assets/data/quiz_pack.json'),
      );
      final questions = {for (final q in raw['questions']) q['id']: q};
      var images = 0;
      var sounds = 0;
      for (final q in rows) {
        expect(q.optionsTr.toSet().length, 4);
        expect(q.optionsEn.toSet().length, 4);
        expect(questions[q.id].containsKey('correctIndex'), isFalse);
        final index = backend.getRevealCorrectIndex(q.id);
        slots[index]++;
        expect(q.optionsTr[index], questions[q.id]['options'][index]['tr']);
        expect(q.optionsEn[index], questions[q.id]['options'][index]['en']);
        if (q.questionType == 'visual_clue') {
          expect(paths, contains(q.imageAsset));
          images++;
        }
        if (q.questionType == 'audio_clue') {
          expect(paths, contains(q.audioAsset));
          sounds++;
        }
      }
      expect(slots, [13, 13, 13, 13]);
      expect(images, 12);
      expect(sounds, 12);
    },
  );

  test('Each title has two new scenes and one credit with a balanced key', () {
    final slots = List.filled(4, 0);
    for (final show in backend.shows) {
      final rows = backend.questions
          .where((q) => q.showId == show.id && q.id.startsWith('stage_'))
          .toList();
      expect(rows.length, 3, reason: show.id);
      expect(rows.where((q) => q.id.startsWith('stage_k_')), hasLength(1));
      for (final q in rows) {
        slots[backend.getRevealCorrectIndex(q.id)]++;
        expect(q.optionsEn.toSet(), hasLength(4));
        expect(q.optionsTr.toSet(), hasLength(4));
      }
      final first = backend
          .questionsForRoom('ROOM-${show.id}', limit: 1)
          .single;
      expect(first.id.startsWith('stage_k_'), isFalse);
      if (rows.any((q) => q.id.startsWith('stage_v_'))) {
        expect(first.id, startsWith('stage_v_'));
      }
    }
    expect(slots.toSet(), hasLength(1));
  });

  testWidgets('A completed room has no timer or empty index', (tester) async {
    final ids = backend.questions
        .where((q) => q.showId == 'movie_049')
        .map((q) => q.id)
        .toSet();
    backend.solvedQuestionIds.addAll(ids);
    addTearDown(() => backend.solvedQuestionIds.removeAll(ids));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const QuizRoomScreen(roomId: 'ROOM-movie_049'),
      ),
    );
    await tester.pump(const Duration(seconds: 16));
    expect(find.text('Geri dön'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
