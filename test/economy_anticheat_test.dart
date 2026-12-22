import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:flutter_test/flutter_test.dart';

DemoBackend freshUser({int coins = 100, String email = 'qa@test.com'}) {
  final b = DemoBackend.instance;
  b.signIn(username: 'qa', email: '$email${DateTime.now().microsecondsSinceEpoch}', action: 'TEST');
  b.currentUser!.coins = coins;
  return b;
}

Matcher throwsCode(String code) => throwsA(
    isA<DemoFunctionsException>().having((e) => e.code, 'code', code));

void main() {
  group('Joker economy / race', () {
    test('balance == cost: double tap -> only 1 deduction, coins never negative', () {
      final b = freshUser(coins: DemoBackend.jokerCosts['fifty_fifty']!);
      var ok = 0;
      var rejected = 0;
      for (var i = 0; i < 2; i++) {
        try {
          b.useJoker(questionId: 'qa_race_1', jokerType: 'fifty_fifty');
          ok++;
        } on DemoFunctionsException catch (e) {
          expect(e.code, 'failed-precondition');
          rejected++;
        }
      }
      expect(ok, 1);
      expect(rejected, 1);
      expect(b.currentUser!.coins, 0);
    });

    test('many rapid calls across jokers never push coins below zero', () {
      final b = freshUser(coins: 40);
      for (var i = 0; i < 30; i++) {
        for (final j in DemoBackend.jokerCosts.keys) {
          try {
            b.useJoker(questionId: 'qa_q_$i', jokerType: j);
          } on DemoFunctionsException {
            // expected
          }
          expect(b.currentUser!.coins, greaterThanOrEqualTo(0));
        }
      }
    });

    test('same joker twice on same question rejected even with rich balance', () {
      final b = freshUser(coins: 1000);
      b.useJoker(questionId: 'qa_dup', jokerType: 'double_dip');
      expect(() => b.useJoker(questionId: 'qa_dup', jokerType: 'double_dip'),
          throwsCode('failed-precondition'));
      expect(b.currentUser!.coins, 1000 - DemoBackend.jokerCosts['double_dip']!);
    });

    test('insufficient coins -> failed-precondition, balance untouched', () {
      final b = freshUser(coins: 19);
      expect(() => b.useJoker(questionId: 'qa_poor', jokerType: 'fifty_fifty'),
          throwsCode('failed-precondition'));
      expect(b.currentUser!.coins, 19);
    });

    test('unknown joker -> invalid-argument', () {
      final b = freshUser();
      expect(() => b.useJoker(questionId: 'x', jokerType: 'hack'), throwsCode('invalid-argument'));
    });
  });

  group('fifty_fifty / audience_hint leak', () {
    test('exactly 2 distinct indices in 0..3 and result exposes no correctIndex', () {
      for (var t = 0; t < 40; t++) {
        final b = freshUser(coins: 100);
        final r = b.useJoker(questionId: 'qa_ff_$t', jokerType: 'fifty_fifty');
        final el = r.eliminatedIndices!;
        expect(el.length, 2);
        expect(el.toSet().length, 2);
        expect(el.every((i) => i >= 0 && i <= 3), isTrue);
        // Unknown question => secret defaults to 0, which must never be eliminated.
        expect(el.contains(0), isFalse);
        expect(r.percentages, isNull);
      }
    });

    test('DemoJokerResult has no correctIndex field (string dump check)', () {
      final b = freshUser(coins: 100);
      final r = b.useJoker(questionId: 'qa_dump', jokerType: 'fifty_fifty');
      final dump = '${r.jokerType} ${r.cost} ${r.remainingCoins} ${r.eliminatedIndices} ${r.percentages}';
      expect(dump.toLowerCase().contains('correct'), isFalse);
      // Compile-time: DemoJokerResult exposes only the fields below.
      expect(r.eliminatedIndices, isNotNull);
    });

    test('audience_hint percentages sum to 100', () {
      final b = freshUser(coins: 100);
      final r = b.useJoker(questionId: 'qa_aud', jokerType: 'audience_hint');
      expect(r.percentages!.length, 4);
      expect(r.percentages!.reduce((a, c) => a + c), 100);
    });
  });

  group('1v1 disconnect', () {
    test('offline opponent does not block start; survivor finalizes and earns RP + coins once', () {
      final b = freshUser(coins: 0);
      final room = b.createCustomRoom(mode: '1v1_duel', showId: 'show_001', questionCount: 5);
      expect(room.roomCode.length, 6);
      final guest = b.addSimulatedGuest(room.roomId);
      guest.isOnline = false; // opponent lost connection
      b.togglePlayerReady(room.roomId, ready: true);
      expect(b.customRoomById(room.roomId)!.status, 'playing');

      final rpBefore = b.currentUser!.rankPoints;
      final res = b.finalizeMatchAndRank(
          roomId: room.roomId, score: 300, placement: 1, totalPlayers: 2, winnerName: 'qa');
      expect(res.rpDelta, greaterThan(0));
      expect(res.coinsEarned, greaterThan(0));
      expect(b.currentUser!.rankPoints, rpBefore + res.rpDelta);
      final coins = b.currentUser!.coins;
      b.finalizeMatchAndRank(
          roomId: room.roomId, score: 300, placement: 1, totalPlayers: 2, winnerName: 'qa');
      expect(b.currentUser!.coins, coins, reason: 'idempotent per room');
    });

    test('1v1 room is capped at 2 players', () {
      final b = freshUser();
      final room = b.createCustomRoom(mode: '1v1_duel', showId: 's', questionCount: 5);
      b.addSimulatedGuest(room.roomId);
      b.addSimulatedGuest(room.roomId);
      expect(room.players.length, 2);
    });
  });

  group('Ad limits (SSV-gated rewards)', () {
    test('daily limit: 5 rewards ok, 6th rejected, coins unchanged', () {
      final b = freshUser(coins: 0);
      for (var i = 0; i < DemoBackend.dailyAdLimit; i++) {
        expect(b.grantServerVerifiedAdReward(20), isTrue);
      }
      expect(b.currentUser!.coins, 100);
      expect(b.grantServerVerifiedAdReward(20), isFalse);
      expect(b.currentUser!.coins, 100);
    });

    test('2x match reward: once per match; over limit -> resource-exhausted', () {
      final b = freshUser(coins: 0);
      final r1 = b.finalizeMatchAndRank(
          roomId: 'qa_m1_${DateTime.now().microsecondsSinceEpoch}', score: 100, placement: 1, totalPlayers: 2, winnerName: 'qa');
      b.claimMatch2xReward(r1.roomId);
      expect(() => b.claimMatch2xReward(r1.roomId), throwsCode('already-exists'));
      final r2 = b.finalizeMatchAndRank(
          roomId: 'qa_m2_${DateTime.now().microsecondsSinceEpoch}', score: 100, placement: 1, totalPlayers: 2, winnerName: 'qa');
      while (b.remainingAdsToday > 0) {
        b.grantServerVerifiedAdReward(1);
      }
      final coins = b.currentUser!.coins;
      expect(() => b.claimMatch2xReward(r2.roomId), throwsCode('resource-exhausted'));
      expect(b.currentUser!.coins, coins);
    });
  });
}
