import 'dart:convert';
import 'dart:io';
import 'package:dizi_film_quiz/core/services/privacy_notice.dart';

String renderPrivacy() {
  const escape = HtmlEscape();
  String notice(bool en) => privacySections(en)
      .map(
        (s) =>
            '<h3>${escape.convert(s.$1)}</h3>\n<p>${escape.convert(s.$2)}</p>',
      )
      .join('\n');
  return '''<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>QuiZapp · KVKK, gizlilik, destek ve hesap silme</title>
<link rel="canonical" href="$privacyUrl">
<style>
body{font:17px/1.65 system-ui,sans-serif;margin:auto;padding:28px 6vw 80px;max-width:720px;background:#10101c;color:#eae8fa}
header{font-size:24px;font-weight:800;color:#ffca62}h1,h2,h3{line-height:1.2;letter-spacing:-.02em}h1{font-size:clamp(32px,6vw,50px)}h2{margin-top:1.65em}h3{margin-top:1.7em;color:#ffda94}
nav{display:flex;flex-wrap:wrap;gap:18px}a{color:#c9bfff;text-underline-offset:4px;overflow-wrap:anywhere}
section{background:#212135;padding:8px 24px 18px;border-radius:20px;margin:28px 0}section h2{margin-top:16px}
</style></head><body>
<header><a href="$websiteUrl" style="color:inherit;text-decoration:none">QuiZapp</a></header>
<main><h1>Gizlilik ve destek</h1>
<p>$operatorName · <a href="$websiteUrl">$websiteDomain</a> · $noticeVersion</p>
<nav><a href="#kvkk">KVKK</a><a href="#sil">Hesap silme</a><a href="#kurallar">Topluluk kuralları</a><a href="#support">Destek</a><a href="#english">English</a></nav>
<h2 id="kvkk">${noticeTitle(false)}</h2>
${notice(false)}
<section id="sil"><h2>QuiZapp hesabını sil</h2>
<p>Profil → Hesabı Kalıcı Olarak Sil seçeneğini aç ve onayla. Uygulamaya erişemiyorsan hesabına bağlı e-postadan <a href="mailto:$supportEmail?subject=QuiZapp%20hesap%20silme">hesap silme isteği gönder</a>. Şifreni veya doğrulama kodunu gönderme.</p>
<p>Hesap, engeller, şikâyetler, mesaj adresleri ve ilişkili özel mesajlar kaldırılır. Bağlantı günlükleri yukarıda belirtilen yedi günlük temizleme düzenine tabidir. Cihazdaki tercihler, diğer cihazlardaki veriler ve yedekler kalabilir. Çevrimdışı kaydı Profil → Yerel profili sil ile kaldırabilirsin.</p></section>
<h2 id="kurallar">Topluluk kuralları</h2>
<p>Taciz, tehdit, nefret söylemi, cinsel içerik, çocuk istismarı, spam ve izinsiz kişisel veri paylaşımı yasaktır. Oda içindeki oyuncu adına veya özel sohbet menüsüne dokunarak içerik bildir ya da oyuncuyu engelle. İhlal halinde erişim askıya alınabilir.</p>
<h2 id="support">Destek ve veri talepleri</h2>
<p>$operatorName · <a href="mailto:$supportEmail">$supportEmail</a> · <a href="$websiteUrl">$websiteDomain</a></p>
<article lang="en" id="english"><h2>${noticeTitle(true)}</h2>
${notice(true)}
<section><h2>Delete your QuiZapp account</h2>
<p>Use Profile → Delete Account Permanently or <a href="mailto:$supportEmail?subject=QuiZapp%20account%20deletion">request deletion by email</a> from your registered address.</p></section>
<h2>Community rules</h2><p>Harassment, hate, sexual content, child exploitation, spam and unauthorized sharing of personal information are prohibited. Tap a player or the conversation menu to block or report. Access may be suspended for violations.</p>
</article></main></body></html>
''';
}

void main() => File('store/privacy.html').writeAsStringSync(renderPrivacy());
