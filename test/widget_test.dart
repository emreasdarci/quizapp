import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('leagueForRp maps thresholds to ascending leagues', () {
    expect(DemoBackend.leagueForRp(0), DemoBackend.leagues.first);
    expect(DemoBackend.leagueForRp(999999), DemoBackend.leagues.last);
  });
}
