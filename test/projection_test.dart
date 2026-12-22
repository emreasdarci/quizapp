import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/studio.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/core/widgets/projection.dart';
import 'package:dizi_film_quiz/core/widgets/swipe_nav_scaffold.dart';
import 'package:dizi_film_quiz/features/home/home_screen.dart';
import 'package:dizi_film_quiz/features/rooms/create_custom_room_screen.dart';
import 'package:dizi_film_quiz/features/leaderboard/leaderboard_and_rank_screen.dart';
import 'package:dizi_film_quiz/features/profile/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await AppTranslations.instance.loadAll();
    await DemoBackend.instance.loadPack();
    DemoBackend.instance.signIn(
      username: 'Test',
      email: 'demo@test.test',
      action: 'guest',
    );
  });
  testWidgets(
    'Projection opens once, skips on tap and respects reduced motion',
    (tester) async {
      const splash = ValueKey('projection');
      Widget app(bool off) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: off),
          child: const Projection(child: Scaffold()),
        ),
      );
      await tester.pumpWidget(app(false));
      expect(find.byKey(splash), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 820));
      await tester.tap(find.byKey(splash));
      await tester.pumpAndSettle();
      expect(find.byKey(splash), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(true));
      expect(find.byKey(splash), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      expect(find.byKey(splash), findsNothing);
    },
  );
  testWidgets('Slow drag navigates without a fling', (tester) async {
    var count = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SwipeNavRegion(
          onSwipeLeft: () => count++,
          child: const Scaffold(),
        ),
      ),
    );
    await tester.timedDrag(
      find.byType(Scaffold),
      const Offset(-210, 0),
      const Duration(seconds: 2),
    );
    expect(count, 1);
  });
  testWidgets('Swipe through the four pages, return, and sign out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Studio.instance.setMotion(true);
    var signedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HomeScreen(
          onLoggedOut: () => signedOut = true,
          onLanguageChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> swipe(double dx) async {
      await tester.dragFrom(const Offset(195, 268), Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    await swipe(-320);
    expect(find.byType(CreateCustomRoomScreen), findsOneWidget);
    await swipe(-320);
    expect(find.byType(LeaderboardAndRankScreen), findsOneWidget);
    await swipe(-320);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await swipe(320);
    expect(find.byType(LeaderboardAndRankScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick_play_button')), findsOneWidget);
    final total = DemoBackend.instance.questionCountForShow('show_101');
    expect(total, greaterThan(10));
    expect(find.textContaining('Toplam $total soru'), findsOneWidget);
    expect(find.text('Turu başlat · 10 soru'), findsOneWidget);
    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    final logout = find.byIcon(Icons.logout);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tester.dragUntilVisible(
      logout,
      find.byType(ProfileScreen),
      const Offset(0, -380),
    );
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    await tester.tap(logout);
    await tester.pump();
    expect(signedOut, isTrue);
  });
}
