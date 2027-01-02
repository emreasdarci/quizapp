import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/features/profile/social_links.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  test('Last theme selection survives reopening with device storage', () async {
    SharedPreferences.setMockInitialValues({});
    ThemeModeController device() =>
        ThemeModeController(storage: DeviceThemeStorage());
    final controller = device();
    await controller.load();
    await Future.wait([
      controller.setMode(ThemeMode.light),
      controller.setMode(ThemeMode.dark),
      controller.setMode(ThemeMode.light),
    ]);
    final next = device();
    await next.load();
    expect(next.mode, ThemeMode.light);
    await next.setMode(ThemeMode.dark);
    final last = device();
    await last.load();
    expect(last.mode, ThemeMode.dark);
  });

  testWidgets('First online session keeps identity and saves profile choices', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final b = DemoBackend.instance;
    await b.initStorage();
    b.language = 'tr';
    b.avatars = const [
      DemoAvatar(
        id: 'av_003',
        name: 'Yılmaz',
        show: 'Gibi',
        group: 'turkish',
        assetPath: 'assets/images/avatars/av_003.jpg',
      ),
    ];
    b.shows = const [
      DemoShow(
        id: 'tr_003',
        type: 'series',
        categoryId: 'tv',
        collections: [],
        genres: [],
        allCategoryKeys: ['tv'],
        titleTr: 'Gibi',
        titleEn: 'Gibi',
        year: '2021',
        coverAsset: 'assets/images/covers/tr_003.jpg',
      ),
    ];
    b.signIn(
      username: 'Deniz',
      email: 'a@example.com',
      action: 'online',
      accountId: 'uid1',
    );
    b.currentUser!.points = 135;
    b.saveLocal();
    b.endSession();
    expect(b.restoreActiveSession(), isTrue);
    expect(b.currentUser!.needsProfileSetup, isTrue);
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: QuickOnboardingScreen(
          initialEmail: 'a@example.com',
          provider: 'online',
          onCompleted: () => done = true,
        ),
      ),
    );
    final submit = find.byKey(const ValueKey('onboarding_start_button'));
    expect(tester.widget<TactileButton>(submit).enabled, isFalse);
    await tester.enterText(
      find.byKey(const ValueKey('onboarding_username_field')),
      'Deniz_34',
    );
    await tester.tap(find.text('Avatar seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yılmaz').first);
    await tester.pumpAndSettle();
    expect(
      b.currentUser!.avatarAsset,
      isNot('assets/images/avatars/av_003.jpg'),
    );
    await tester.tap(find.byKey(const ValueKey('onboarding_favorites')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gibi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorileri kaydet (1/4)'));
    await tester.pumpAndSettle();
    final social = find.byKey(const ValueKey('onboarding_social'));
    await tester.ensureVisible(social);
    await tester.tap(social);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '@deniz');
    final save = find.text('Kaydet');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(done, isTrue);
    b.endSession();
    expect(b.restoreActiveSession(), isTrue);
    expect(b.currentUser!.uid, 'uid1');
    expect(b.currentUser!.avatarAsset, 'assets/images/avatars/av_003.jpg');
    expect(b.currentUser!.needsProfileSetup, isFalse);
    expect(b.currentUser!.points, 135);
    expect(b.currentUser!.username, 'Deniz_34');
    expect(b.currentUser!.favoriteShowIds, ['tr_003']);
    expect(await profileLinks('uid1'), {'Instagram': 'deniz'});
    expect(await profileLinks('local'), isEmpty);
    b.endSession();
  });
  testWidgets('Offline first play opens setup and returning players skip it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final b = DemoBackend.instance;
    b.endSession();
    await b.initStorage();
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var logins = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: LoginScreen(
          onSignedIn: () => logins++,
          onLanguageChanged: (_) {},
        ),
      ),
    );
    final play = find.byKey(const ValueKey('login_guest_button'));
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(find.byType(QuickOnboardingScreen), findsOneWidget);
    expect(logins, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(b.currentUser, isNull);
    b.signIn(username: 'Ada', email: '', action: 'local');
    b.endSession();
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(logins, 1);
    expect(b.currentUser?.username, 'Ada');
    b.endSession();
  });
}
