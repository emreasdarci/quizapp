import 'dart:convert';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/ota_content_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('OTA storage path validation blocks traversal and invalid characters', () {
    expect(OtaContentService.isValidStoragePath('packs/quiz_pack_v2.json.gz'), isTrue);
    expect(OtaContentService.isValidStoragePath('covers'), isTrue);
    expect(OtaContentService.isValidStoragePath('../secret'), isFalse);
    expect(OtaContentService.isValidStoragePath('packs/..%2fbad'), isFalse);
    expect(OtaContentService.isValidStoragePath('https://evil.test/a.gz'), isFalse);
  });

  test('OTA remoteCoverUrl builds safe Supabase Storage CDN URL', () {
    final url = OtaContentService.instance.remoteCoverUrl(
      'assets/images/covers/mobland.jpg',
    );
    expect(url, contains('/storage/v1/object/public/quiz-content/covers/mobland.jpg'));
    expect(
      OtaContentService.instance.remoteCoverUrl('assets/images/covers/bad file?.jpg'),
      isNull,
    );
  });

  test('DemoBackend.applyPackJsonString hot-reloads new shows without wiping custom events', () async {
    final b = DemoBackend.instance;
    await b.loadPack();
    b.signIn(username: 'Tester', email: 't@test.test', action: 'test');
    b.currentUser!.rankPoints = DemoBackend.customQuestionMinRp;
    final ev = b.createCustomEvent(
      title: 'Local Night',
      eventType: 'test',
      scheduledAtLabel: 'now',
      draftQuestions: const [
        (text: 'Q1', options: ['a', 'b', 'c', 'd'], correctIndex: 2),
      ],
    );

    final miniPack = jsonEncode({
      'packVersion': 99,
      'categories': [
        {
          'id': 'imdb_top_100_shows',
          'kind': 'collection',
          'name': {'tr': 'Diziler', 'en': 'Shows'},
          'icon': '🎬',
          'coverAsset': 'assets/images/covers/cat_imdb_shows.jpg',
        },
      ],
      'shows': [
        {
          'id': 'mobland',
          'type': 'series',
          'categoryId': 'imdb_top_100_shows',
          'collections': ['imdb_top_100_shows'],
          'genres': ['crime_thriller'],
          'allCategoryKeys': ['imdb_top_100_shows', 'crime_thriller'],
          'year': '2025-',
          'coverAsset': 'assets/images/covers/mobland.jpg',
          'title': {'tr': 'MobLand', 'en': 'MobLand'},
        },
      ],
      'questions': [
        {
          'id': 'q_mob_1',
          'categoryId': 'imdb_top_100_shows',
          'showId': 'mobland',
          'allCategoryKeys': ['imdb_top_100_shows', 'crime_thriller'],
          'questionType': 'text',
          'text': {'tr': 'Harry Da Souza kimdir?', 'en': 'Who is Harry Da Souza?'},
          'options': [
            {'tr': 'A', 'en': 'A'},
            {'tr': 'B', 'en': 'B'},
            {'tr': 'C', 'en': 'C'},
            {'tr': 'D', 'en': 'D'},
          ],
          'explanation': {'tr': 'B', 'en': 'B'},
        },
      ],
      'question_secrets': [
        {'questionId': 'q_mob_1', 'correctIndex': 1},
      ],
    });

    expect(await b.applyPackJsonString(miniPack, packVersion: 99), isTrue);
    expect(b.packVersion, 99);
    expect(b.shows.single.id, 'mobland');
    expect(b.getRevealCorrectIndex('q_mob_1'), 1);
    expect(b.getRevealCorrectIndex(ev.customQuestions.single.id), 2);

    // Reject malformed payloads safely without corrupting state
    expect(await b.applyPackJsonString('{"shows":[]}'), isFalse);
    expect(b.shows.single.id, 'mobland');
  });
}
