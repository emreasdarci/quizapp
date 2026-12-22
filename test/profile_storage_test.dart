import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/play_mode.dart';
import '../server/accounts.dart';

void main() {
  test(
    'Offline and authenticated saves stay separate and can be erased',
    () async {
      SharedPreferences.setMockInitialValues({});
      final b = DemoBackend.instance;
      await b.initStorage();
      b.signIn(username: 'Emre', email: '', action: 'local');
      b.currentUser!.coins = 72;
      b.solvedQuestionIds.add('q-1');
      b.saveLocal();
      b.signIn(
        username: 'Online',
        email: 'account@example.com',
        accountId: 'abc',
        action: 'online',
      );
      expect(b.solvedQuestionIds, isEmpty);
      b.endSession();
      expect(b.resumeLocal(), isTrue);
      expect(b.currentUser!.coins, 72);
      expect(b.solvedQuestionIds, contains('q-1'));
      expect(await b.removeLocal('local'), isTrue);
      expect(b.resumeLocal(), isFalse);
      expect(b.resumeLocal(uid: 'abc'), isTrue);
      expect(b.currentUser!.username, 'Online');
      expect(await b.removeLocal('abc'), isTrue);
      expect(b.currentUser, isNull);
    },
  );
  test('Service origins and mutual room exclusions', () {
    expect(validService('wss://example.com:8443', 'wss'), isTrue);
    for (final url in [
      'ws://example.com',
      'wss://a@b',
      'wss://example.com/x',
      'wss://a?secret',
    ]) {
      expect(validService(url, 'wss'), isFalse);
    }
    const a = Membership('a', {'b'}),
        b = Membership('b', {}),
        c = Membership('c', {});
    expect(a.excludes(b), isTrue);
    expect(b.excludes(a), isTrue);
    expect(a.excludes(a), isTrue);
    expect(a.excludes(c), isFalse);
  });
}
