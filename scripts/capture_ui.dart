import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/core/widgets/projection.dart';
import 'package:dizi_film_quiz/features/home/home_screen.dart';
import 'package:dizi_film_quiz/features/auth/login_screen.dart';

void main() {
  testWidgets('Local design previews', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final entry in {
        'DM': 'assets/fonts/dmsans-DMSans.ttf',
        'Barlow': 'assets/fonts/barlowcondensed-BarlowCondensed-Bold.ttf',
        'Roboto': 'C:/Windows/Fonts/segoeui.ttf',
        'serif': 'C:/Windows/Fonts/georgiab.ttf',
        'MaterialIcons':
            'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
      }.entries) {
        if (!File(entry.value).existsSync()) continue;
        final loader = FontLoader(entry.key)
          ..addFont(
            File(
              entry.value,
            ).readAsBytes().then((b) => ByteData.sublistView(b)),
          );
        await loader.load();
      }
      await AppTranslations.instance.loadAll();
      await DemoBackend.instance.loadPack();
    });
    final frames = <String>[];
    Future<void> capture(String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await tester.runAsync(() async {
        final img = await boundary.toImage();
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        final png = bytes!.buffer.asUint8List();
        if (name.isEmpty) {
          frames.add(base64Encode(png));
        } else {
          await File('output/$name.png').writeAsBytes(png);
        }
        img.dispose();
      });
    }

    Widget app(Widget child) => RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: child,
      ),
    );
    await tester.pumpWidget(
      app(
        Projection(
          child: LoginScreen(onSignedIn: () {}, onLanguageChanged: (_) {}),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    for (int i = 0; i <= 50; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 0 : 33));
      await capture('');
      if (i == 22) await capture('opening');
    }
    await tester.runAsync(
      () => File('output/acilis.html').writeAsString('''<!doctype html>
<html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>QuiZapp • Açılış</title>
<style>body{background:#111113;color:#f4f4f7;font:16px system-ui;text-align:center;margin:0;padding:2vh}canvas{height:min(83vh,194vw);border-radius:18px;display:block;margin:auto}button{margin:1em;background:#f5a623;border:0;border-radius:10px;padding:.8em 1.5em;font:inherit;font-weight:bold;color:#111113}</style>
<canvas width="390" height="844" aria-label="QuiZapp açılış önizlemesi"></canvas>
<button disabled>Tekrar oynat</button>
<script>
const frames=${jsonEncode(frames)}.map(data=>{const img=new Image();img.src="data:image/png;base64,"+data;return img});
const ctx=document.querySelector("canvas").getContext("2d"),btn=document.querySelector("button");
let handle;
function play(){
 cancelAnimationFrame(handle);
 const start=performance.now();
 function show(t){
  const frame=Math.max(0,Math.min(frames.length-1,Math.floor((t-start)/33)));
  ctx.drawImage(frames[frame],0,0);
  if(frame<frames.length-1)handle=requestAnimationFrame(show);
 }
 handle=requestAnimationFrame(show);
}
Promise.all(frames.map(img=>img.decode())).then(()=>{btn.disabled=false;btn.onclick=play;play()});
</script></html>'''),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 450)),
    );
    await tester.pumpAndSettle();
    await capture('welcome');
    DemoBackend.instance.signIn(
      username: 'Test',
      email: 'test@example.com',
      action: 'guest',
    );
    await tester.pumpWidget(
      app(HomeScreen(onLoggedOut: () {}, onLanguageChanged: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pumpAndSettle();
    await capture('explore');
    for (final name in ['duel', 'rank', 'profile']) {
      await tester.dragFrom(const Offset(300, 240), const Offset(-290, 0));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 240)),
      );
      await tester.pumpAndSettle();
      await capture(name);
    }
    await tester.tap(find.text('Keşfet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick_play_button')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await capture('quiz');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: HomeScreen(onLoggedOut: () {}, onLanguageChanged: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    await capture('light');
    final key = ValueKey(
      'category_card_${DemoBackend.instance.categories.firstWhere((c) => c.kind == "collection").id}',
    );
    await tester.dragFrom(const Offset(205, 425), const Offset(0, -530));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 480)),
    );
    await tester.pumpAndSettle();
    await capture('collections');
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    await capture('catalog');
    await tester.pumpWidget(const SizedBox());
  });
}
