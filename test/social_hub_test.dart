import 'package:dizi_film_quiz/core/services/social_hub_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PlayerProfileData parses mutual follow and DM status cleanly', () {
    final p = PlayerProfileData.fromJson({
      'player': '11111111-1111-1111-1111-111111111111',
      'username': 'Cinephile',
      'avatarAsset': 'assets/images/avatars/av_03.png',
      'league': 'Yönetmen',
      'totalPoints': 2450,
      'matchesPlayed': 18,
      'wins': 12,
      'favoriteShowIds': ['tr_003', 'mobland'],
      'socialLinks': {'Instagram': 'cinephile_tr', 'Letterboxd': 'cine_tr'},
      'allowRandomInvites': true,
      'followers': 14,
      'following': 9,
      'iFollow': true,
      'followsMe': true,
      'isMutual': true,
      'isBlocked': false,
      'isSelf': false,
      'dmStatus': 'mutual',
      'threadId': '22222222-2222-2222-2222-222222222222',
    });

    expect(p.username, 'Cinephile');
    expect(p.isMutual, isTrue);
    expect(p.dmStatus, 'mutual');
    expect(p.followers, 14);
    expect(p.following, 9);
    expect(p.favoriteShowIds, ['tr_003', 'mobland']);
    expect(p.socialLinks['Instagram'], 'cinephile_tr');
  });

  test('DirectThreadDetail enforces pending request canSend flag', () {
    final pendingOut = DirectThreadDetail.fromJson({
      'threadId': '33333333-3333-3333-3333-333333333333',
      'peerPlayer': '44444444-4444-4444-4444-444444444444',
      'status': 'pending',
      'requester': '11111111-1111-1111-1111-111111111111',
      'isMutual': false,
      'canSend': false,
      'messages': [
        {
          'id': 1,
          'sender': '11111111-1111-1111-1111-111111111111',
          'isMine': true,
          'body': 'Merhaba, Gibi düellosuna var mısın?',
          'createdAt': '2027-01-01T10:00:00Z',
        },
      ],
    });

    expect(pendingOut.isMutual, isFalse);
    expect(pendingOut.status, 'pending');
    expect(pendingOut.canSend, isFalse);
    expect(pendingOut.messages.single.body, contains('Gibi'));
  });
}
