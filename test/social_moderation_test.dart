import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dizi_film_quiz/core/l10n/app_translations.dart';
import 'package:dizi_film_quiz/core/services/message_moderation_service.dart';
import 'package:dizi_film_quiz/core/theme/app_theme.dart';
import 'package:dizi_film_quiz/features/social/active_players_bar.dart';
import 'package:dizi_film_quiz/features/social/direct_chat_screen.dart';
import 'package:dizi_film_quiz/features/social/match_chat_drawer.dart';

void main() {
  test(
    'MessageModerationService catches normalized/leetspeak profanity & mute state',
    () {
      final svc = MessageModerationService.instance;

      expect(svc.evaluate('Harika bir maçtı!').allowed, isTrue);
      expect(svc.evaluate('s.1.k.t.i.r').allowed, isFalse);
      expect(svc.evaluate('Siiiiktir').allowed, isFalse);
      expect(svc.evaluate('a m k').allowed, isFalse);
      expect(svc.evaluate('f.u.c.k you').allowed, isFalse);

      final muted = svc.evaluate(
        'Selam',
        chatMutedUntil: DateTime.now().add(const Duration(minutes: 10)),
      );
      expect(muted.allowed, isFalse);
      expect(muted.reasonCode, 'muted');
    },
  );

  test(
    'AppLocalizations supports TR/EN and runtime locale registration (ES/DE/FR)',
    () {
      AppTranslations.instance.registerLocale('es', {
        'greeting': 'Hola {name}',
      });
      expect(
        const AppLocalizations('es').tr('greeting', params: {'name': 'Ana'}),
        'Hola Ana',
      );
      expect(const AppLocalizations('tr').encryptedLabel, 'Uçtan uca şifreli');
      expect(
        const AppLocalizations('en').encryptedLabel,
        'End-to-end encrypted',
      );
      expect(
        const AppLocalizations('de').encryptedLabel,
        'Ende-zu-Ende-verschlüsselt',
      );
      expect(
        const AppLocalizations('fr').encryptedLabel,
        'Chiffré de bout en bout',
      );
    },
  );

  testWidgets('DirectChatScreen and MatchChatDrawer identify local chat', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const DirectChatScreen(
          peerName: 'Dizi_Gurmesi',
          peerAvatarAsset: 'assets/images/avatars/av_002.jpg',
          lang: 'tr',
        ),
      ),
    );
    expect(find.text('Yerel sohbet'), findsOneWidget);
    expect(
      find.text('Yalnızca bu cihazda. Ekrandan çıkınca mesajlar silinir.'),
      findsOneWidget,
    );
    expect(find.textContaining('AES'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MatchChatDrawer(lang: 'tr', messages: const [], onSend: (_) {}),
        ),
      ),
    );
    expect(find.text('Maç sohbeti'), findsOneWidget);
    expect(find.text('Yerel sohbet'), findsOneWidget);
    expect(find.text('Maç bitene kadar yalnızca bu cihazda.'), findsOneWidget);
    expect(find.textContaining('AES'), findsNothing);
  });

  testWidgets(
    'ActivePlayersBar renders active count and random opponent button',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ActivePlayersBar(
              lang: 'tr',
              players: const [
                ActivePlayerSummary(
                  uid: 'u1',
                  username: 'Sinefil_TR',
                  avatarAsset: 'assets/images/avatars/av_002.jpg',
                ),
              ],
              onFindRandomMatch: () => tapped = true,
              onTapPlayer: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Şu an 1 kişi aktif'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('find_random_match_button')));
      await tester.pump();
      expect(tapped, isTrue);
    },
  );
}
