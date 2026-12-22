import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:dizi_film_quiz/features/auth/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/studio.dart';
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/features/home/home_screen.dart';
import 'package:dizi_film_quiz/features/profile/profile_screen.dart';
import 'package:dizi_film_quiz/features/quiz_room/quiz_room_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final backend = DemoBackend.instance;
  setUpAll(() async {
    await AppTranslations.instance.loadAll();
    await backend.loadPack();
    backend.signIn(username: 'Emre', email: '', action: 'guest');
  });
  testWidgets('Preview', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    Studio.instance.setMotion(false);
    Studio.instance.setSound(false);
    await tester.runAsync(() async {
      for (final f in {
        'DM': 'dmsans-DMSans.ttf',
        'Barlow': 'barlowcondensed-BarlowCondensed-Bold.ttf',
        'MaterialIcons': 'MaterialIcons-Regular.otf',
      }.entries) {
        final loader = FontLoader(f.key)
          ..addFont(
            rootBundle.load(
              'fonts/${f.value}'.replaceFirst(
                'fonts/',
                f.key == 'MaterialIcons' ? 'fonts/' : 'assets/fonts/',
              ),
            ),
          );
        await loader.load();
      }
    });
    for (final row in <String, Widget>{
      'welcome': LoginScreen(onSignedIn: () {}, onLanguageChanged: (_) {}),
      'discover': HomeScreen(onLoggedOut: () {}, onLanguageChanged: (_) {}),
      'profile': ProfileScreen(onLanguageChanged: (_) {}),
      'quiz': const QuizRoomScreen(roomId: 'ROOM-show_101'),
    }.entries) {
      final k = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: k,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark,
            home: row.value,
          ),
        ),
      );
      for (int i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 180)),
        );
        await tester.pump(const Duration(milliseconds: 160));
      }
      await tester.runAsync(() async {
        final raw =
            await (k.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = await raw.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'output/new-${row.key}.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        raw.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
