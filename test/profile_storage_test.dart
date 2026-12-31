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
  test('Active session restores across restart until explicit logout', () async {
    SharedPreferences.setMockInitialValues({});
    final b = DemoBackend.instance;
    await b.initStorage();

    // Online user sign-in -> simulated app restart
    b.signIn(
      username: 'Sinefil',
      email: 'user@example.com',
      accountId: 'online-uid-1',
      action: 'online',
    );
    b.currentUser!.coins = 99;
    b.saveLocal();
    b.endSession();
    expect(b.currentUser, isNull);

    expect(b.restoreActiveSession(), isTrue);
    expect(b.currentUser, isNotNull);
    expect(b.currentUser!.uid, 'online-uid-1');
    expect(b.currentUser!.email, 'user@example.com');
    expect(b.currentUser!.coins, 99);

    // Explicit logout clears active session so next launch shows LoginScreen
    await b.clearActiveSession();
    b.endSession();
    expect(b.restoreActiveSession(), isFalse);
    expect(b.currentUser, isNull);

    // Local guest also persists until logout or removal
    b.signIn(username: 'Misafir', email: '', action: 'local');
    expect(b.currentUser!.favoriteShowIds, isEmpty);
    expect(b.favoriteShows, isEmpty);
    b.endSession();
    expect(b.restoreActiveSession(), isTrue);
    expect(b.currentUser!.uid, 'local');
    expect(b.currentUser!.favoriteShowIds, isEmpty);
    expect(await b.removeLocal('local'), isTrue);
    expect(b.restoreActiveSession(), isFalse);
  });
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
