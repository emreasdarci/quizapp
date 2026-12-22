# QuiZapp · Supabase

[Proje paneli](https://supabase.com/dashboard/project/oeudnurtkhxxjivmmowj) · Frankfurt · eu-central-1

Supabase CLI 3.7.0 ile `config.jsonc` doğrulandı. Hesaplar, oyuncu kimlikleri, şikâyetler, engeller, cihazlar ve mesajlar için iki geçiş uygulandı. `quiz_private` şemasını dışarı açmayın. Kullanıcı yetkilendirmesi doğrulanmış oturumla, mesaj dağıtımı ise yalnız sunucudan yapılır.

## Kontrol

```sh
npx --yes supabase@3.7.0 config validate
npx --yes supabase@3.7.0 config diff --remote=oeudnurtkhxxjivmmowj
npx --yes supabase@3.7.0 migration list --remote=oeudnurtkhxxjivmmowj
npx --yes supabase@3.7.0 db push --remote=oeudnurtkhxxjivmmowj --dry-run --skip-vault
```

E-posta ayarları ve imzalı mağaza derlemeleri için [yayın rehberine](../store/YAYIN.md) bakın. Flutter'da yalnız proje adresi ve yayımlanabilir anahtar bulunur. Başka bir projeyi hedeflemek için hem SUPABASE_URL hem de SUPABASE_PUBLISHABLE_KEY değerlerini birlikte değiştirin.

## Bu bilgisayardaki sunucu

Windows hesabına bağlı korumalı dosyalar `%LOCALAPPDATA%\QuiZapp\Supabase` dizinindedir. Veritabanı parolası database.dpapi, sunucu anahtarı server.dpapi dosyasındadır. Üretim ortamında ayrı bir sunucu anahtarı oluşturun ve yerel dosyaları taşımayın. TLS ortam ayarlarını yaptıktan sonra bu kullanıcı hesabında `scripts/start_quiz_server.ps1` dosyasını çalıştırabilirsiniz.
