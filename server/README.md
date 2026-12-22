# QuiZapp canlı odaları

Canlı düello, etkinlik ve mesajlar için Supabase hesabı gerekir. Sunucu kabul sırasında Supabase üzerinden oturumu ve engelleri kontrol eder. Özel mesajlarda cihazın imzalı doğrulamasını da denetler. Tek bir sunucu süreci çalıştırın. Kurulum adımları için paketteki YAYIN.md dosyasına bakın.

## Hazır Windows paketi

ZIP arşivini klasör yapısını koruyarak açın. PowerShell üzerinde bu klasörde aşağıdaki ortam değişkenlerini ayarlayın ve kaynak kodla çalıştırmak için gösterilen son satırın yerine `.\quiz-live.exe` çalıştırın. Klasörün içindeki `assets/data/quiz_pack.json` dosyası sunucunun soru havuzudur. ZIP bir alan adı, sertifika veya anahtar içermez.

## Çalıştırma

Projede Flutter paketlerini yükledikten sonra kök dizinde çalıştırın. Örnekteki yolları sunucuya ait geçerli TLS sertifika zincirine, özel anahtara ve servis hesabının erişebildiği özel kayıt klasörüne göre ayarlayın. Kayıt dizinini web kökünün, uygulama paketinin ve sürüm kontrolünün dışında tutun.

```powershell
# SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY ve SUPABASE_SECRET_KEY sunucu ortamından okunur.
$env:QUIZ_CERT = 'D:\certs\fullchain.pem'
$env:QUIZ_KEY = 'D:\certs\privkey.pem'
$env:QUIZ_PRIVATE_DIR = 'D:\private\quiz-audit'
$env:QUIZ_PORT = '8443'
dart server/live.dart
```

Mobil uygulamanın QUIZ_SERVER ayarı sunucunun tam WSS kök adresi olmalıdır. Üretimde bu adres uygulamadan değiştirilemez. Tarayıcı istemcileri varsayılan olarak kabul edilmez.

## Oyun ve paylaşım

- Sunucu hazır oyunculara aynı metin sorularını gönderir. En az iki oyuncu gerekir. Kapasite düelloda 2, grupta 12 kişidir. Yeterli soru bulunmadığında tur mevcut soru sayısıyla sınırlandırılır.
- Her doğru 100 puan getirir. Soru süresi 15 saniye ve cevap gösterimi 3 saniyedir. Bu turlar yerel jeton veya lig puanı kazandırmaz.
- Etkinliğin başlangıç saati ve soruları cihazda tutulur. Organizatör başlangıçtan sonra canlı oda açar. Diğer cihazlara canlı odanın altı karakterli kodunu iletin. Yerel prova kodu o cihazda geçerlidir.
- Oyuncunun adına dokunarak paylaştığı profil bağlantılarını kopyalayabilir, mesajlarını gizleyebilir ve özel mesaj gönderebilirsiniz. Oda sohbetinde doğrulama kodunu diğer katılımcılarla karşılaştırın. Sunucu şifreli oda mesajlarını ilgili katılımcılara iletir ve diske kaydetmez.
- Herkes ayrıldığında oda silinir. İki saat sonra bağlantılar kesilir. Sunucu yeniden başlatıldığında canlı odalar sona erer. Otomatik yeniden bağlanma yoktur.

## Mesajlar

İki hesapla Mesajlar bölümünü açın. DM kodunu güvenilir bir kanalda paylaşın. Anahtar cihazda kalır. İlk eşitleme son 300 mesajı getirir. Başka cihaz veya yeniden kurulum yeni bir adres üretebilir. Sunucu Supabase içinde şifreli içerik, mesaj adresleri, teslim ve okunma bilgilerini tutar. Hesabın silinmesi ilişkili kayıtları siler. Bağlantı günlüklerinin süre sınırı mesajlara uygulanmaz.

## Bağlantı kaydı

Sunucu kabul edilen katılımcının TCP bağlantısından IP adresini ve kaynak portunu okur. Saatlik JSONL dosyalarında UTC zaman ve sunucunun ürettiği oturum kimliği de bulunur. İstemci IP veya port bildiremez. Oyuncu profilindeki oturum kimliğiyle yönetici kaydı eşleştirilebilir. NAT arkasında görülen dış uç ile cihazın yerel portu farklı olabilir. Ters vekil varsa kayıtta vekilin IP ve portu görülür. İstemci uç bilgisi gerekiyorsa TLS bağlantısını doğrudan bu sunucuda sonlandırın.

Dosyalar sunucu başlatıldığında ve çalışırken dakika başına denetlenir. 168 saatlik saat diliminden eski dosyalar silinir. Sunucu duruyken otomatik silme çalışmaz. Yedekler ve harici günlükler bu işlemin dışında kalır.

## Yerel test

`dart server/check.dart` sadece geri döngü adresinde geçici bir sunucuyla çalışır. TLS testi için `QUIZ_TEST_CERT` ve `QUIZ_TEST_KEY` ortam değişkenleri 127.0.0.1 alanını kapsayan geçici sertifika ve anahtar dosyalarını göstermelidir. Test sertifikası yalnızca test sürecine yüklenir.
