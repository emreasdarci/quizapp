# QuiZapp yayın hazırlığı

Geliştirici Emre ASDARCI · info@quizapp.blog · https://quizapp.blog

## Bağlantılar

1. [QuiZapp Supabase projesi](https://supabase.com/dashboard/project/oeudnurtkhxxjivmmowj) Frankfurt bölgesinde çalışıyor. İki SQL geçişi uygulandı. Bunları tekrar çalıştırmayın. E-posta doğrulaması açık. Mobil doğrulama ve şifre yenileme bağlantıları `com.dizifilmquiz.quizapp://auth/callback` adresinden açılır. E-postayı isteğin başladığı cihazda açın. Özel e-posta şablonu gerekmez. Supabase’in varsayılan e-posta gönderimi yalnız ekip üyelerine açıktır. Genel kayıttan önce [SMTP sağlayıcısı bağlayın](https://supabase.com/docs/guides/auth/auth-smtp) (ör. Resend veya Brevo üzerinden `noreply@quizapp.blog` göndericisiyle), `quizapp.blog` için SPF/DKIM/DMARC DNS kayıtlarını doğrulayın ve gerçek teslimi sınayın.
2. Sunucuda `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` ve **yalnızca sunucuda** `SUPABASE_SECRET_KEY` değerlerini ortam değişkeni olarak ayarlayın. Gizli anahtar, sertifika özel anahtarı ve imza parolalarını uygulamaya, projeye veya paylaşılan arşive koymayın. Sunucu README dosyasındaki TLS ayarlarını yapın. Üretimde QUIZ_LOCAL_TEST tanımlamayın. WSS sunucusu ve e-posta sağlayıcısı, Supabase ücretsiz planından ayrı hizmetlerdir.
3. Uygulama varsayılan olarak QuiZapp hesabına ait genel proje adresini ve yayımlanabilir anahtarı kullanır. Canlı oda ve mesajlaşma sunucusu hazır olduğunda, proje dışında `../quiz-public.json` dosyasına aşağıdaki gibi kendi WSS adresinizi yazın. Gizli anahtar eklemeyin.

```json
{
  "QUIZ_SERVER": "wss://live.quizapp.blog:8443"
}
```

4. Android için `android/key.properties` dosyasına storeFile, storePassword, keyAlias ve keyPassword ekleyin. Güvenli yedeklediğiniz yükleme anahtarını kullanın. Windows yollarında düz eğik çizgi kullanabilirsiniz. İmzalama yapılandırması eksikse Gradle çıktısı imzasızdır. Gerçek çevrimiçi derleme için proje kökünde çalıştırın.

```sh
flutter pub get
flutter analyze
flutter test
dart server/check.dart
flutter build appbundle --release --dart-define-from-file=../quiz-public.json
flutter build ipa --release --dart-define-from-file=../quiz-public.json
```

IPA işlemi macOS, Xcode 26 veya daha güncel bir sürüm, iOS 26 SDK veya üstü ve Apple imza ekibi gerektirir. Android hedefi API 36. Uygulama kimlikleri Android ve iOS için `blog.quizapp.app` olarak ayarlandı. Mağazada ilk kayıttan önce sahipliğini ve kullanılabilirliğini doğrulayın. Her yüklemede yapı numarasını artırın. Android AAB imzasını ve Play Console cihaz başına indirme boyutunu denetleyin. WSS adresi verilmeden de hesap ve çevrimdışı oyun kullanılabilir.

## İnceleme öncesi

- `store/index.html`, `store/privacy.html`, `store/app-ads.txt`, `store/favicon.png` ve `store/assets/` klasörünü (`YAYIN.md` ve `google-play/` hariç) `https://quizapp.blog` üzerinde herkese açık, oturum gerektirmeyen HTTPS adresinde yayımlayın. Seçtiğiniz kesin e-posta/SMTP hizmet sağlayıcısını `lib/core/services/privacy_notice.dart` içinde kontrol edip gerekirse güncelleyin ve `dart tool/render_privacy.dart` ile `store/privacy.html` dosyasını yenileyin. Mağaza bağlantıları: web sitesi `https://quizapp.blog`, AdMob doğrulama dosyası `https://quizapp.blog/app-ads.txt`, gizlilik adresi `https://quizapp.blog/privacy.html`, Google Play harici hesap silme bağlantısı `https://quizapp.blog/privacy.html#sil`, destek adresi `https://quizapp.blog/privacy.html#support` ve destek e-postası `info@quizapp.blog`. Harici e-posta isteklerinde hesap sahipliğini doğrulayıp silme işlemini uygulayın.
- Apple App Privacy ve Play Data Safety beyanlarını gerçek sürümle eşleştirin. E-posta, takma ad, oyuncu ve mesaj adresleri, sosyal bağlantılar, bağlantı günlükleri, oyun içeriği, mesajlar ve bildirimleri inceleyin. Gizlilik dosyasını Xcode arşiv raporuyla karşılaştırın. Şifreleme ihracat sorularını uygulamadaki özel mesajlaşmayı dikkate alarak yanıtlayın.
- Destek adresini ve SQL Editor içindeki `select * from quiz_private.reports where not resolved order by created_at` kuyruğunu düzenli izleyin. Hedef oyuncuyu ve bağlamı doğrulayın. İhlal durumunda ilgili oyuncu için `quiz_private.players.suspended` alanını true yaparak yeni bağlantıları durdurun. Açık oturumlar için sunucuda ayrıca müdahale gerekir. Sonucu kaydedip raporu çözüldü olarak işaretleyin. Raporun hedef oyuncu ve içerik bilgisi kullanıcı beyanıdır. Şikâyetlerin insan tarafından incelenmesi gerekir.
- İki ayrı doğrulanmış hesapla Android ve iOS cihazlarda kayıt, doğrulama bağlantısı, şifre yenileme, çıkış, oda oluşturma, davet, sohbet doğrulaması, DM, geri alma, bildirim, engel ve hesap silme deneyin. DM açılınca o cihazın adresi sunucuya kaydolur. İlk eşitleme son 300 kayıtla sınırlıdır. İlerleme cihaza özeldir. Yerel lig botlarla oynanır.
- İnceleme için önceden doğrulanmış iki test hesabı ve kullanım adımlarını mağaza konsoluna girin. Sunucuları açık tutun. Yaş derecelendirmesi, kullanıcı içeriği, bölgesel gereksinimler ve test kanalı şartlarını hesap türüne göre tamamlayın. Görsel, ses, çıkartma, marka ve soru kaynaklarının ticari kullanım haklarını belgeleyin.
- Kullanıcı verilerini ve gerçek kimlik bilgilerini test dosyalarına koymayın. Yerel SQL testi için geçici bir Node projesinde @electric-sql/pglite yükleyin. scripts/check_store_db.mjs dosyasını oraya kopyalayıp proje kökünü çalışma dizini olarak kullanarak çalıştırın. Test geçici bir PostgreSQL ortamı kullanır.

## Kaynaklar

[Apple inceleme kuralları](https://developer.apple.com/app-store/review/guidelines/) · [Apple SDK koşulları](https://developer.apple.com/support/upcoming-requirements/) · [Google kullanıcı içeriği](https://support.google.com/googleplay/android-developer/answer/9876937) · [Google hesap silme](https://support.google.com/googleplay/android-developer/answer/13327111) · [Google hedef API](https://support.google.com/googleplay/android-developer/answer/11926878) · [Supabase posta ayarları](https://supabase.com/docs/guides/auth/auth-smtp) · [Supabase anahtarları](https://supabase.com/docs/guides/api/api-keys)
