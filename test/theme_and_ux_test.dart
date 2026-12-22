import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/core/theme/app_tokens.dart';
import 'package:dizi_film_quiz/core/theme/theme_controller.dart';
import 'package:dizi_film_quiz/core/widgets/swipe_nav_scaffold.dart';
import 'package:dizi_film_quiz/core/widgets/tactile_button.dart';
import 'package:dizi_film_quiz/features/auth/login_screen.dart';
import 'package:dizi_film_quiz/features/auth/quick_onboarding_screen.dart';
import 'package:dizi_film_quiz/features/quiz_room/joker_bar_widget.dart';

void main() {
  test('ThemeModeController defaults to Light and persists toggle', () async {
    final storage = MemoryThemeStorage();
    final ctrl = ThemeModeController(storage: storage);
    await ctrl.load();
    expect(ctrl.mode, ThemeMode.light);

    await ctrl.toggleLightDark();
    expect(ctrl.mode, ThemeMode.dark);

    final reloaded = ThemeModeController(storage: storage);
    await reloaded.load();
    expect(reloaded.mode, ThemeMode.dark);
  });

  testWidgets(
    'Tactile QuizOptionTile & JokerBar render cleanly on 320px width in Light & Dark',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final theme in [AppTheme.light, AppTheme.dark]) {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    QuizOptionTile(
                      letter: 'A',
                      label: 'İskender Çınar',
                      state: QuizOptionState.idle,
                      onTap: () => tapped = true,
                    ),
                    const SizedBox(height: 8),
                    QuizOptionTile(
                      letter: 'B',
                      label: 'Mecnun Çınar',
                      state: QuizOptionState.correct,
                      audiencePercent: 72,
                      onTap: null,
                    ),
                    const SizedBox(height: 8),
                    QuizOptionTile(
                      letter: 'C',
                      label: 'Erdal Bakkal',
                      state: QuizOptionState.eliminated,
                      onTap: null,
                    ),
                    const SizedBox(height: 12),
                    JokerBarWidget(
                      lang: 'tr',
                      coins: 15,
                      usedJokers: const {'fifty_fifty'},
                      enabled: true,
                      onUseJoker: (_) {},
                      onWatchAd: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('DOĞRU'), findsOneWidget);
        await tester.tap(find.text('İskender Çınar'));
        await tester.pump();
        expect(tapped, isTrue);

        // Verify theme token binding (no hardcoded bleed)
        final ctx = tester.element(find.byType(Scaffold));
        final colors = QuiZappColors.of(ctx);
        expect(
          colors.bg,
          theme.brightness == Brightness.light
              ? AppTokens.lightBg
              : AppTokens.darkBg,
        );
      }
    },
  );

  testWidgets(
    'SwipeNavRegion triggers back on right swipe and forward on left swipe',
    (tester) async {
      var wentBack = false;
      var wentForward = false;

      await tester.pumpWidget(
        MaterialApp(
          home: SwipeNavRegion(
            onSwipeRight: () => wentBack = true,
            onSwipeLeft: () => wentForward = true,
            child: const Scaffold(body: Center(child: Text('Swipe Area'))),
          ),
        ),
      );

      await tester.fling(find.text('Swipe Area'), const Offset(240, 0), 900);
      await tester.pumpAndSettle();
      expect(wentBack, isTrue);

      await tester.fling(find.text('Swipe Area'), const Offset(-240, 0), 900);
      await tester.pumpAndSettle();
      expect(wentForward, isTrue);
    },
  );

  testWidgets(
    'Login avoids mock providers and gives access to privacy information',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: LoginScreen(onSignedIn: () {}, onLanguageChanged: (_) {}),
        ),
      );

      expect(find.text('Sahneyi hatırladın mı?'), findsOneWidget);
      expect(find.byKey(const ValueKey('login_google_button')), findsNothing);
      expect(find.byKey(const ValueKey('login_apple_button')), findsNothing);
      expect(find.byKey(const ValueKey('login_guest_button')), findsOneWidget);
      await tester.ensureVisible(find.text('Gizlilik ve veriler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gizlilik ve veriler'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is SelectableText && w.data!.contains('Emre ASDARCI'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'QuickOnboardingScreen requires valid username and 3 categories',
    (tester) async {
      var done = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: QuickOnboardingScreen(
            initialEmail: 'sinefil@gmail.com',
            provider: 'google',
            onCompleted: () => done = true,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('onboarding_cat_comedy')));
      await tester.tap(find.byKey(const ValueKey('onboarding_cat_drama')));
      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding_cat_action')),
      );
      await tester.tap(find.byKey(const ValueKey('onboarding_cat_action')));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('onboarding_start_button')),
      );
      await tester.tap(find.byKey(const ValueKey('onboarding_start_button')));
      await tester.pumpAndSettle();
      expect(done, isTrue);
    },
  );
}
