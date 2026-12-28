# QuiZapp · Apple App Store Yayın Paketi ve Kontrol Rehberi

Bu klasör (`store/app-store/`), **QuiZapp: Dizi & Film Testi** iOS sürümünün (`blog.quizapp.app`, Apple ID `6852990466`, Team ID `TQW2VS4798`) App Store Connect'e eksiksiz gönderimi için hazırlanmıştır.

---

## 1. Tamamlanan Hesap & Teknik Yapılandırmalar

- **Apple Developer (`TQW2VS4798`):**
  - App ID: `blog.quizapp.app` (*Sign in with Apple* etkin)
  - Services ID: `blog.quizapp.app.signin` (Domain: `oeudnurtkhxxjivmmowj.supabase.co`, Return URL: `https://oeudnurtkhxxjivmmowj.supabase.co/auth/v1/callback`)
  - Sign in with Apple Key ID: `WSJJ42S4CD` (`AuthKey_WSJJ42S4CD.p8` dosyanızı güvenli yerde yedekleyin)
- **Google AdMob (iOS):**
  - iOS App ID (`ios/Runner/Info.plist` → `GADApplicationIdentifier`): `ca-app-pub-8829471655532898~4464373359`
  - iOS Rewarded Ad Unit (`lib/core/services/rewarded_ad_service.dart`): `ca-app-pub-8829471655532898/2086668204`
  - `SKAdNetworkItems`: `ios/Runner/Info.plist` içine eklendi.
- **App Store Connect (`https://appstoreconnect.apple.com/apps/6852990466/`):**
  - ✅ Uygulama kaydı, Alt başlık, Kategori (`Games → Trivia`), Ücretsiz fiyatlandırma
  - ✅ Yaş Derecelendirmesi (`4+`)
  - ✅ App Privacy (9 veri türü + Gizlilik Politikası URL'si — **Yayınlandı**)
  - ✅ Tanıtım metni, Açıklama, Anahtar kelimeler, Destek/Web URL'leri, Telif hakkı

---

## 2. Yüklemeye Hazır App Store Ekran Görüntüleri (`store/app-store/`)

| App Store Connect Alanı | Klasör | Boyut & Adet |
| :--- | :--- | :--- |
| **iPhone 6.9" Ekran (TR)** | `store/app-store/iphone-6.9-tr/` | 5 adet `1320 × 2868 px` (24-bit RGB PNG) |
| **iPhone 6.9" Ekran (EN)** | `store/app-store/iphone-6.9-en/` | 5 adet `1320 × 2868 px` (24-bit RGB PNG) |
| **iPad 13" Ekran (TR)** | `store/app-store/ipad-13-tr/` | 5 adet `2064 × 2752 px` (24-bit RGB PNG) |
| **iPad 13" Ekran (EN)** | `store/app-store/ipad-13-en/` | 5 adet `2064 × 2752 px` (24-bit RGB PNG) |

---

## 3. App Store Connect'te Kalan 3 Kısa İşlem

1. **İletişim Telefonu + Kaydet:**
   - `1.0 Prepare for Submission` → **App Review Information → Contact Information** alanına gerçek telefon numaranızı girip **Save**'e basın *(Ad, soyad, e-posta ve inceleme notları zaten dolduruldu)*.
2. **Ekran Görüntülerini Yükleyin:**
   - `1.0 Prepare for Submission` → **Previews and Screenshots** bölümüne:
     - **6.9" Display** sekmesine `store/app-store/iphone-6.9-tr/` içindeki 5 görseli,
     - **13" iPad Display** sekmesine `store/app-store/ipad-13-tr/` içindeki 5 görseli sürükleyip bırakın ve **Save** deyin.
3. **AB DSA (Digital Services Act) Beyanı:**
   - `https://appstoreconnect.apple.com/business` → **Compliance** altından Avrupa Birliği DSA tacirlik (*trader / non-trader*) beyanınızı tamamlayın.

---

## 4. Windows'tan Mac Olmadan İmzalı `.ipa` Derleme & TestFlight'a Gönderme (Codemagic)

Proje kök dizinine hazır **[`codemagic.yaml`](../../codemagic.yaml)** eklendi (ücretsiz katman ayda 500 dk macOS M2 build sunar):

1. Projeyi özel bir **GitHub** (veya GitLab/Bitbucket) deposuna gönderin *(dikkat: `android/key.properties` ve `.p8` dosyalarını asla git'e eklemeyin!)*.
2. **App Store Connect API Anahtarı (`QuiZapp Codemagic CI` · `App Manager`) — OLUŞTURULDU:**
   - **Issuer ID:** `ab8b5cc4-1464-4f47-be33-d403e564eb43`
   - **Key ID:** `G6N546FBFV`
   - **İndirilen Dosya:** `AuthKey_G6N546FBFV.p8` *(İndirilenler klasöründen güvenli bir yere yedekleyin, git'e eklemeyin!)*
3. [codemagic.io](https://codemagic.io) üzerinden ücretsiz hesap açıp GitHub deponuzu bağlayın → **Teams → Integrations → Developer Portal** altında `app_store_connect` adıyla bu API anahtarını tanımlayın.
4. **Start new build → `ios-release`** butonuna basın.
   - Codemagic otomatik olarak `flutter analyze`, `flutter test`, `pod install`, Apple kod imzalama ve `flutter build ipa --release` adımlarını çalıştırıp imzalı `.ipa` dosyasını doğrudan **App Store Connect → TestFlight** sekmesine yükler!
5. Build TestFlight'ta işlenince (genelde 10–15 dk) `1.0 Prepare for Submission` → **Build** bölümünden seçip **Add for Review → Submit to App Review** diyerek App Store incelemesine gönderebilirsiniz.
