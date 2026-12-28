import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('All questions load with answers, media and a playable title', () async {
    final backend = DemoBackend.instance;
    await backend.loadPack();
    final paths = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets()
        .toSet();
    final corrupted = RegExp(
      r'\?[a-zA-ZçğıöşüÇĞİÖŞÜ0-9]|[a-zA-ZçğıöşüÇĞİÖŞÜ0-9]\?[a-zA-ZçğıöşüÇĞİÖŞÜ]|\?\?|\uFFFD',
    );
    final ids = <String>{};
    for (final q in backend.questions) {
      expect(ids.add(q.id), isTrue, reason: q.id);
      expect(backend.getRevealCorrectIndex(q.id), inInclusiveRange(0, 3));
      for (final text in [
        q.textTr,
        q.textEn,
        q.explanationTr,
        q.explanationEn,
        ...q.optionsTr,
        ...q.optionsEn,
      ]) {
        expect(corrupted.hasMatch(text), isFalse, reason: '${q.id}: $text');
      }
      for (final options in [q.optionsTr, q.optionsEn]) {
        expect(options.length, 4, reason: q.id);
        expect(options.toSet().length, 4, reason: q.id);
      }
      if (q.questionType == 'visual_clue') {
        expect(paths.contains(q.imageAsset), isTrue, reason: q.id);
      }
      if (q.questionType == 'audio_clue') {
        expect(paths.contains(q.audioAsset), isTrue, reason: q.id);
      }
    }
    final playable = <String>{};
    for (final show in backend.shows) {
      final count = backend.questionCountForShow(show.id);
      expect(count, greaterThanOrEqualTo(60), reason: show.id);
      final pool = backend.questionsForRoom('ROOM-${show.id}', limit: count);
      expect(pool.length, count);
      for (final q in pool) {
        expect(q.showId, show.id);
        playable.add(q.id);
      }
    }
    expect(playable.length, ids.length);
    expect(ids.difference(playable), isEmpty);
  });
}
