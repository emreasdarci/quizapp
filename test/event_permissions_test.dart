import 'package:dizi_film_quiz/core/services/demo_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final b = DemoBackend.instance;

  setUpAll(() async {
    await b.loadPack();
  });

  final sampleDraft = [
    (
      text: 'Bu yapımdaki ana karakterin mesleği nedir?',
      options: ['Aşçı', 'Dedektif', 'Öğretmen', 'Doktor'],
      correctIndex: 1,
    ),
  ];

  test('Low-level non-partner cannot author custom event questions', () {
    b.signIn(username: 'YeniOyuncu', email: '', action: 'guest');
    b.currentUser!.rankPoints = 150;
    b.currentUser!.isPartnerOrganizer = false;

    expect(b.canAuthorCustomEventQuestions, isFalse);
    expect(
      () => b.createCustomEvent(
        title: 'İzinsiz Özel Etkinlik',
        eventType: 'Arkadaş Grubu',
        scheduledAtLabel: 'Şimdi',
        poolType: 'show',
        poolKey: 'tr_003',
        poolTitle: 'Gibi',
        usesCustomQuestions: true,
        draftQuestions: sampleDraft,
      ),
      throwsA(isA<DemoFunctionsException>()),
    );
  });

  test('Low-level non-partner can create event with curated pool for a selected show', () {
    b.signIn(username: 'YeniOyuncu', email: '', action: 'guest');
    b.currentUser!.rankPoints = 150;
    b.currentUser!.isPartnerOrganizer = false;

    final ev = b.createCustomEvent(
      title: 'Gibi Gecesi',
      eventType: 'Arkadaş Grubu',
      scheduledAtLabel: 'Şimdi',
      poolType: 'show',
      poolKey: 'tr_003',
      poolTitle: 'Gibi',
      usesCustomQuestions: false,
      readyQuestionCount: 5,
      draftQuestions: const [],
    );

    expect(ev.usesCustomQuestions, isFalse);
    expect(ev.poolKey, 'tr_003');
    expect(ev.poolTitle, 'Gibi');
    expect(ev.customQuestions.length, 5);
  });

  test('High-level (Yıldız 2000+ RP) player can author custom event questions', () {
    b.signIn(username: 'UstaSinefil', email: '', action: 'guest');
    b.currentUser!.rankPoints = DemoBackend.customQuestionMinRp;
    b.currentUser!.league = DemoBackend.leagueForRp(b.currentUser!.rankPoints);
    b.currentUser!.isPartnerOrganizer = false;

    expect(b.canAuthorCustomEventQuestions, isTrue);
    final ev = b.createCustomEvent(
      title: 'Usta Gibi Gecesi',
      eventType: 'Topluluk Gecesi',
      scheduledAtLabel: 'Şimdi',
      poolType: 'show',
      poolKey: 'tr_003',
      poolTitle: 'Gibi',
      usesCustomQuestions: true,
      draftQuestions: sampleDraft,
    );

    expect(ev.usesCustomQuestions, isTrue);
    expect(ev.poolKey, 'tr_003');
    expect(ev.customQuestions.single.allCategoryKeys, contains('tr_003'));
  });

  test('Verified partner organization can author custom questions at 0 RP', () {
    b.signIn(username: 'KurumAdmin', email: '', action: 'guest');
    b.currentUser!.rankPoints = 0;
    b.currentUser!.isPartnerOrganizer = true;
    b.currentUser!.partnerName = 'Sinema Kulübü';

    expect(b.canAuthorCustomEventQuestions, isTrue);
    final ev = b.createCustomEvent(
      title: 'Kulüp Gecesi',
      eventType: 'Şirket Etkinliği',
      scheduledAtLabel: 'Şimdi',
      poolType: 'category',
      poolKey: 'turkish_tv_series',
      poolTitle: 'Türk Dizileri',
      usesCustomQuestions: true,
      draftQuestions: sampleDraft,
    );

    expect(ev.hostIsPartner, isTrue);
    expect(ev.hostName, 'Sinema Kulübü');
    expect(ev.usesCustomQuestions, isTrue);
  });

  test('Event creator can configure >15 questions (e.g. 25) from curated pool', () {
    b.signIn(username: 'EtkinlikSahibi', email: '', action: 'guest');
    final ev = b.createCustomEvent(
      title: 'Büyük Yeşilçam Gecesi',
      eventType: 'Şirket Etkinliği',
      scheduledAtLabel: 'Şimdi',
      poolType: 'category',
      poolKey: 'turkish_yesilcam_cinema',
      poolTitle: 'Yeşilçam',
      usesCustomQuestions: false,
      readyQuestionCount: 25,
      draftQuestions: const [],
    );

    expect(ev.customQuestions.length, 25);
  });
}
