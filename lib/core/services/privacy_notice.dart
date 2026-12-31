// Bump when the notice or room disclosure changes. Never use this as an auth claim.
const noticeVersion = '2026-12-31.1';
const roomConsentVersion = 'social-room-v1';
const websiteDomain = 'quizapp.blog';
const websiteUrl = 'https://quizapp.blog';
const privacyUrl = 'https://quizapp.blog/privacy.html';
const supportEmail = 'info@quizapp.blog';
const operatorName = 'Emre ASDARCI';

String noticeTitle(bool en) =>
    en ? 'KVKK privacy notice' : 'KVKK aydınlatma metni';

List<(String, String)> privacySections(bool en) => en
    ? [
        (
          'Who handles your data?',
          '$operatorName operates QuiZapp ($websiteDomain) as data controller. Data comes from your entries, other players’ messages and reports, automatic app and server events, optional rewarded ad requests and email correspondence.',
        ),
        (
          'Playing on this device',
          'Your nickname, avatar, favorites, progress, coins, events, settings and saved social handles stay on this device for the features you request. Others using this device can access the offline profile. You can clear handles in Profile.',
        ),
        (
          'Optional rewarded ads (Google AdMob)',
          'We show no forced pop-up ads. Only when you choose to watch an optional rewarded ad for bonus or doubled coins may Google AdMob (Google Ireland Limited / Google LLC) process your device and advertising ID, IP address, approximate location, ad interaction and diagnostic data on servers abroad for ad delivery, frequency capping, reward verification and fraud prevention. Where required, personalization choices are collected via Google’s consent form (UMP) and can be updated in the Privacy sheet or your Android ad settings.',
        ),
        (
          'Accounts and transfers abroad',
          'To register, sign in and reset your password, Supabase processes your email, nickname, password, IDs, notice version and session data. If you choose Sign in with Google (Google LLC / Google Ireland Limited) or Sign in with Apple (Apple Inc.), those providers authenticate your account and share your provider ID, email address (or Apple Private Relay address) and display name with Supabase. The project is in Frankfurt, Germany. Account records, blocks, reports and private messaging data described below are transferred there. Resend processes your email address and verification or reset link/code to deliver account emails.',
        ),
        (
          'Live rooms',
          'Supabase or the configured game server checks your session and processes your answers. Participants see your nickname, player ID, score and shared questions. Room chat is relayed encrypted and is not written to permanent room tables. A room lasts up to two hours.',
        ),
        (
          'Optional social profiles',
          'Only with your separate consent under Article 5(1) will the server show selected handles to current and new participants in this room so they can find you. Use the unlink icon to withdraw or leave the room. This stops further display. Copies and submitted reports may remain. You can play without sharing.',
        ),
        (
          'Private messages',
          'Supabase or the configured messaging server relays encrypted messages to recipients. Supabase stores device public keys, message addresses, encrypted content, timestamps and delivery and read receipts until either account is deleted. The decryption key stays on your device. Undo replaces the stored message with a withdrawal record.',
        ),
        (
          'Safety and reports',
          'To prevent abuse we process blocks, reports, account IDs and connection logs. A report sends selected evidence in plain text to $operatorName for review. Linked blocks and reports are removed on account deletion. For sharing choices it records version, networks and time without handles for up to seven days; when using a custom game server, connection logs expire after seven days while running, or on restart.',
        ),
        (
          'Legal grounds under Law 6698',
          'Article 5(2)(c) covers providing requested game, account, rewarded coin, messaging and technical support services. Article 5(2)(f) covers preventing abuse and fraud and protecting players subject to their fundamental rights. Article 5(1) covers optional ad personalization where consent is requested. Article 5(2)(e) covers documenting sharing choices to protect rights. Article 5(2)(ç) covers documenting notice delivery and handling statutory requests. Support correspondence at $supportEmail is handled via Apple iCloud+.',
        ),
        (
          'Deletion',
          'Use Profile → Delete Account Permanently or Delete local profile. Online deletion also removes linked message addresses and private messages. Clear offline data and other devices separately. Preferences, existing copies, provider logs and backups can persist beyond deletion. If locked out, request deletion from your registered email. Ownership is verified.',
        ),
        (
          'Your rights under Article 11',
          'Ask whether data is processed, obtain information about purposes, appropriate use and recipients in Türkiye and abroad. Request correction, deletion or destruction where applicable and notification to recipients. Object to adverse results based solely on automated analysis and seek compensation for unlawful processing.',
        ),
        (
          'Contact and requests',
          'Send a request in Turkish from the email previously registered with us to $supportEmail or use another channel allowed under the application rules. The current privacy and support page is published at $privacyUrl. Include the required identification, notification address and request. Ask for a secure way to provide identification. Never send passwords or codes. Requests are answered as soon as possible and within 30 days.',
        ),
      ]
    : [
        (
          'Veri sorumlusu ve toplama yöntemi',
          'QuiZapp’in ($websiteDomain) veri sorumlusu $operatorName’dır. Verilerini uygulamadaki formlardan, diğer oyuncuların mesaj ve bildirimlerinden, otomatik oluşan oyun ve sunucu kayıtlarından, isteğe bağlı ödüllü reklam isteklerinden ve e-posta yazışmalarından elektronik ortamda toplarız.',
        ),
        (
          'Bu cihazda oyun',
          'Takma adın, avatarın, favorilerin, oyun ilerlemen, jetonların, etkinliklerin, ayarların ve kaydettiğin sosyal hesaplar istediğin özellikleri sunmak için cihazında tutulur. Aynı cihazı kullananlar çevrimdışı profile erişebilir. Sosyal hesaplarını Profil bölümünden kaldırabilirsin.',
        ),
        (
          'İsteğe bağlı ödüllü reklamlar (Google AdMob)',
          'Oyun akışını bölen zorunlu reklam gösterilmez. Yalnızca jeton kazanmak veya tur kazancını ikiye katlamak için kendi isteğinle ödüllü reklam izlemeyi seçtiğinde Google AdMob (Google Ireland Limited / Google LLC) reklam sunumu, sıklık sınırı, ödül doğrulaması ve dolandırıcılık önleme amacıyla cihaz ve reklam kimliğini (Advertising ID), IP adresini, yaklaşık konumu, reklam etkileşimini ve tanılama verilerini yurt dışındaki sunucularında işleyebilir. Zorunlu bölgelerde kişiselleştirme tercihi Google izin ekranı (UMP) ile sorulur; tercihini Gizlilik bölümünden veya Android reklam ayarlarından değiştirebilirsin.',
        ),
        (
          'Hesap ve yurt dışına aktarım',
          'Kayıt, giriş ve şifre yenileme için Supabase e-posta adresini, takma adını, şifreni, hesap ve oyuncu kodlarını, metin sürümünü ve oturum bilgilerini işler. Google ile Giriş (Google LLC / Google Ireland Limited) veya Apple ile Giriş (Apple Inc.) seçeneklerini tercih edersen kimlik doğrulama ilgili sağlayıcı üzerinden yapılır ve sağlayıcı kimliğin, e-posta adresin (veya Apple gizli aktarım adresin) ile görünen adın Supabase’e aktarılır. Proje Almanya’nın Frankfurt şehrindedir. Hesap, engel, şikâyet ve aşağıda açıklanan özel mesaj verileri buraya aktarılır. Hesap doğrulama ve şifre yenileme e-postaları Resend e-posta gönderim hizmeti üzerinden iletilir; bu kapsamda e-posta adresin ve doğrulama veya yenileme iletisi işlenir.',
        ),
        (
          'Canlı oda',
          'Supabase veya yapılandırılmış oyun sunucusu oturumunu doğrular ve cevaplarını işler. Odadakiler takma adını, oyuncu kodunu, puanını ve paylaştığın soruları görür. Oda sohbeti şifreli iletilir ve kalıcı oda tablolarına yazılmaz. Oda en fazla iki saat sürer.',
        ),
        (
          'İsteğe bağlı sosyal hesap paylaşımı',
          'Yalnızca ayrıca açık rıza verirsen seçtiğin kullanıcı adları, sana ulaşabilmeleri için bu odadaki mevcut ve sonradan katılan oyunculara sunucu üzerinden gösterilir (KVKK m. 5/1). Bağlantıyı kes simgesiyle rızanı geri alabilir veya odadan çıkabilirsin. Yeni gösterimler durur. Alınmış kopyalar ve iletilmiş şikâyetler kalabilir. Paylaşmadan da oynayabilirsin.',
        ),
        (
          'Özel mesajlar',
          'Supabase veya yapılandırılmış mesajlaşma sunucusu şifreli mesajı alıcıya iletir. Supabase cihazın açık anahtarını, mesaj adreslerini, şifreli içeriği, zaman, teslim ve okundu bilgilerini taraflardan biri hesabını silene kadar tutar. Şifre çözme anahtarı cihazındadır. Geri aldığın mesajın yerine geri alma kaydı geçer.',
        ),
        (
          'Güvenlik ve şikâyetler',
          'Kötüye kullanımı önlemek için engelleri, şikâyetleri, hesap kodlarını ve bağlantı kayıtlarını işleriz. Şikâyette seçilen kanıt inceleme için $operatorName’a açık metin olarak iletilir. İlişkili engel ve şikâyetler hesap silindiğinde kaldırılır. Paylaşım ve geri alma işlemlerinde kullanıcı adları yazılmadan sürüm, platform ve zaman bilgisi en fazla yedi gün tutulur; özel oyun sunucusu kullanıldığında sunucu IP, port, oturum ve zaman günlükleri çalışırken yedi gün sonunda temizlenir.',
        ),
        (
          '6698 sayılı Kanun kapsamındaki hukuki sebepler',
          'İstediğin oyun, hesap, ödüllü jeton, mesajlaşma ve teknik destek hizmetlerini sunmak için sözleşmenin kurulması veya ifasına (m. 5/2-c) dayanırız. İhlalleri ve reklam suistimalini önlemek ve oyuncuları korumak için temel haklarına zarar vermemek kaydıyla meşru menfaat (m. 5/2-f), kişiselleştirilmiş reklam izni sorulan hallerde açık rıza (m. 5/1), paylaşım tercihlerini belgelemek için bir hakkın korunması (m. 5/2-e), aydınlatmayı belgelemek ve yasal başvuruları yanıtlamak için hukuki yükümlülük (m. 5/2-ç) esas alınır. $supportEmail adresine iletilen destek ve başvuru yazışmalarını Apple iCloud+ e-posta hizmeti üzerinden alırız.',
        ),
        (
          'Verilerini silme',
          'Profil → Hesabı Kalıcı Olarak Sil veya Yerel profili sil seçeneğini kullan. Çevrimiçi hesabınla birlikte bağlı mesaj adresleri ve özel mesajlar da silinir. Çevrimdışı kayıtları ve diğer cihazları ayrıca temizle. Tercihler, önceden alınmış kopyalar, hizmet sağlayıcı günlükleri ve yedekler kalabilir. Giriş yapamıyorsan kayıtlı e-postandan silme isteği gönder. Hesap sahipliği doğrulanır.',
        ),
        (
          'KVKK m. 11 kapsamındaki hakların',
          'Verilerinin işlenip işlenmediğini öğrenebilir, işleme hakkında bilgi alabilir, amacını ve amacına uygun kullanılıp kullanılmadığını sorabilir, yurt içi ve dışındaki alıcıları öğrenebilirsin. Eksik veya yanlış verilerin düzeltilmesini, şartları oluştuğunda silinmesini veya yok edilmesini ve bu işlemlerin alıcılara bildirilmesini isteyebilirsin. Yalnızca otomatik analizle aleyhine çıkan sonuca itiraz edebilir, hukuka aykırı işlemden doğan zararının giderilmesini talep edebilirsin.',
        ),
        (
          'Başvuru yolu',
          'Daha önce bildirip sistemimize kaydettirdiğin e-posta adresinden $supportEmail adresine Türkçe yazabilir veya Başvuru Tebliği’ndeki diğer yolları kullanabilirsin. Güncel gizlilik ve destek sayfasına $privacyUrl adresinden de ulaşabilirsin. Talebini, tebligat adresini ve Tebliğ’deki zorunlu kimlik bilgilerini belirt. Kimlik bilgilerini iletmeden önce güvenli kanal iste. Şifreni veya doğrulama kodunu gönderme. Başvurular en kısa sürede ve en geç 30 gün içinde yanıtlanır.',
        ),
      ];
