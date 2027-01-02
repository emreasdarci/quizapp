import 'dart:io';
import 'dart:ui' as ui;
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/services/studio.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/features/social/live_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const outDir =
      'C:/Users/ZBOOK/.gemini/antigravity/brain/d5c8e78e-9c54-4267-bfef-d9a18c29fe66';

  setUpAll(() async {
    await AppTranslations.instance.loadAll();
    await DemoBackend.instance.loadPack();
    DemoBackend.instance.language = 'tr';
    DemoBackend.instance.signIn(username: 'Emre', email: '', action: 'guest');
  });

  testWidgets('Render in-match live chat screenshots', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    Studio.instance.setMotion(false);
    Studio.instance.setSound(false);

    await tester.runAsync(() async {
      for (final f in {
        'DM': 'assets/fonts/dmsans-DMSans.ttf',
        'Barlow': 'assets/fonts/barlowcondensed-BarlowCondensed-Bold.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        final loader = FontLoader(f.key)..addFont(rootBundle.load(f.value));
        await loader.load();
      }
    });

    final seed = <String, dynamic>{
      'me': 'p1',
      'code': 'M4X8Q2',
      'floatingBanner': 'Zeynep: İyi tahmin!',
      'quickUnread': 2,
      'state': {
        'type': 'state',
        'title': 'Gibi',
        'phase': 'question',
        'round': 3,
        'total': 10,
        'epoch': 1,
        'left': 11000,
        'text': {
          'tr':
              'Gibi’nin açılış bölümü "Kokariç"te Yılmaz ve İlkkan’ın başına gelen absürt olayların fitilini ne ateşler?',
          'en':
              'In Gibi’s premiere episode "Kokariç", what sparks the absurd chain of events for Yılmaz and İlkkan?',
        },
        'opts': [
          {
            'tr': 'Kokariç tabelasıyla dalga geçmeleri',
            'en': 'Mocking the "Kokariç" sign',
          },
          {
            'tr': 'Yanlış sipariş teslim etmeleri',
            'en': 'Delivering the wrong order',
          },
          {
            'tr': 'Ersoy’un dükkân sahibiyle tartışması',
            'en': 'Ersoy arguing with the shop owner',
          },
          {
            'tr': 'Hesabı ödemeden çıkmaları',
            'en': 'Leaving without paying the bill',
          },
        ],
        'players': [
          {
            'id': 'p1',
            'player': '11111111-1111-1111-1111-111111111111',
            'name': 'Emre',
            'score': 340,
            'ready': true,
            'links': {},
          },
          {
            'id': 'p2',
            'player': '22222222-2222-2222-2222-222222222222',
            'name': 'Zeynep',
            'score': 290,
            'ready': true,
            'links': {},
          },
        ],
      },
      'quickChat': [
        {
          'id': 'p2',
          'player': '22222222-2222-2222-2222-222222222222',
          'name': 'Zeynep',
          'body': 'Selam! Gibi soruları bayağı kaliteliymiş',
          'isReaction': false,
          'time': DateTime.now(),
        },
        {
          'id': 'p1',
          'player': '11111111-1111-1111-1111-111111111111',
          'name': 'Emre',
          'body': 'Hoş geldin! Önceki tur çok hızlıydın',
          'isReaction': false,
          'time': DateTime.now(),
        },
        {
          'id': 'p2',
          'player': '22222222-2222-2222-2222-222222222222',
          'name': 'Zeynep',
          'body': 'İyi tahmin!',
          'isReaction': true,
          'time': DateTime.now(),
        },
      ],
    };

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: LiveRoom(
            const {'op': 'matchmake', 'pool': 'tr_003', 'title': 'Gibi'},
            '',
            const {},
            previewSeed: seed,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    Future<void> snap(String filename) async {
      await tester.runAsync(() async {
        final raw =
            await (boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2.0);
        final bytes = await raw.toByteData(format: ui.ImageByteFormat.png);
        await File('$outDir/$filename').writeAsBytes(bytes!.buffer.asUint8List());
        raw.dispose();
      });
    }

    // 1. Question active with floating toast, quick reactions, and bottom chat bar
    await snap('live_chat_active.png');

    // 2. Tap "Sohbet" to open the half-screen bottom sheet overlay
    await tester.tap(find.text('Sohbet'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await snap('live_chat_sheet.png');

    // 3. Render finished match + rematch prompt
    final finishedSeed = Map<String, dynamic>.from(seed)
      ..['floatingBanner'] = null
      ..['state'] = {
        ...Map<String, dynamic>.from(seed['state'] as Map),
        'phase': 'finished',
      };
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: LiveRoom(
            const {'op': 'matchmake', 'pool': 'tr_003', 'title': 'Gibi'},
            '',
            const {},
            key: const ValueKey('finished_preview'),
            previewSeed: finishedSeed,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await snap('live_chat_rematch.png');
  });
}
