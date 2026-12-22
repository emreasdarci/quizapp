import json, os, collections
os.chdir(os.path.join(os.path.dirname(__file__), '..', '..'))
pack = json.load(open('assets/data/quiz_pack.json', encoding='utf-8'))
shows = pack['shows']
B1 = ['tr_005', 'show_001', 'crt_023']
rest = [s for s in shows if s['id'] not in B1]
plan = {
 'totalProductions': len(shows), 'batchSize': 10,
 'note': 'Batch 1 = 3 shows + 1 category pool (deep pilot). Batches 2.. = remaining shows in quiz_pack order, 10 each.',
 'batches': [{'batch': 1, 'targets': [
   {'id': 'tr_005', 'kind': 'show'}, {'id': 'show_001', 'kind': 'show'},
   {'id': 'crt_023', 'kind': 'show'}, {'id': 'cat_nostalgic_cartoons', 'kind': 'category'}]}]}
for i in range(0, len(rest), 10):
    plan['batches'].append({'batch': i // 10 + 2, 'targets': [
        {'id': s['id'], 'kind': 'show', 'title': s['title']['tr']} for s in rest[i:i+10]]})
plan['batchCount'] = len(plan['batches'])
json.dump(plan, open('scripts/deep_factory/all_473_batch_plan.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=2)

OWNER = {'text': 'text-writer', 'image_clue': 'visual-director', 'audio_clue': 'audio-director'}
def mk(prefix, rows):
    out = []
    for n, (t, d, topic, fact, conf) in enumerate(rows, 1):
        out.append({'topicId': f'{prefix}_t{n:02d}', 'type': t, 'difficulty': d, 'assignedTo': OWNER[t],
                    'topic': topic, 'verifiedFact': fact, 'confidence': conf})
    c = collections.Counter((r['type'], r['difficulty']) for r in out)
    want = {('text',1):6,('text',2):7,('text',3):6,('text',4):5,('image_clue',1):2,('image_clue',2):3,
            ('image_clue',3):2,('image_clue',4):1,('audio_clue',1):2,('audio_clue',2):2,('audio_clue',3):2,('audio_clue',4):2}
    assert len(out) == 40 and dict(c) == want, (prefix, dict(c))
    return out
t, i, a = 'text', 'image_clue', 'audio_clue'
H, V = 'high', 'verify_before_writing'

bb = [
 (t,1,'Walter White hangi lisede ne öğretmenidir?','Walter White lise kimya öğretmenidir (pilot).',H),
 (t,1,'Walter White\'ın metamfetamin dünyasındaki takma adı','Takma ad: Heisenberg.',H),
 (t,1,'Walter\'ın pilot bölümde aldığı teşhis','Akciğer kanseri teşhisi.',H),
 (t,1,'Walt\'ın ürettiği ürünün ayırt edici rengi','Mavi renkli kristal; %99.1 saflık vurgusu.',H),
 (t,1,'Jesse Pinkman\'ın Walt\'ın ortağı olarak mesleği/rolü','Eski öğrencisi, ortağı ve dağıtımcı.',H),
 (t,1,'Walt\'ın kayınbiraderi Hank hangi kurumda çalışır?','Hank Schrader DEA ajanıdır.',H),
 (t,2,'Saul Goodman\'ın mesleği','Avukat (Jimmy McGill alias Saul Goodman).',H),
 (t,2,'Gus Fring\'in cephe işletmesi','Los Pollos Hermanos tavuk restoranı zinciri.',H),
 (t,2,'Walter Jr.\'ın sağlık durumu ve takma adı','Serebral palsi; kendini "Flynn" diye tanıtır.',H),
 (t,2,'Skyler White\'ın pilot sonrası işi/kara para aklama aracı','Skyler muhasebecidir; araba yıkama (A1A Car Wash) satın alınır.',H),
 (t,2,'Hank\'in hobisi','Mineral toplamak ve kendi bira yapımı.',H),
 (t,2,'Tuco Salamanca\'nın Walt\'ı götürdüğü yer','Tuco, Walt ve Jesse\'yi çölde sığınağına/Tuco\'nun amcası Hector\'a götürür.',V),
 (t,2,'Mike Ehrmantraut\'un görevi','Gus\'ın ve sonra Walt\'ın "fixer"ı; eski polis.',H),
 (t,3,'"Fly" bölümü (S3B10) tek mekan konsepti','Walt laboratuvarda bir sinek yüzünden saplantı yapar; bottle episode; Rian Johnson yönetti.',H),
 (t,3,'Gale Boetticher\'ın Walt\'a hediye kitabı','Walt Whitman "Leaves of Grass" (Çimen Yaprakları).',H),
 (t,3,'Hector Salamanca\'nın iletişim yolu','Zil (bell) ile Mors/evet-hayır iletişimi; tekerlekli sandalye.',H),
 (t,3,'S2 boyunca açılan "Seven Thirty-Seven" gibi bölüm başlıklarının bulmaca','S2 bölüm başlıkları (Seven Thirty-Seven, Down, Over, ABQ) bir cümle oluşturur: "737 Down Over ABQ".',H),
 (t,3,'"Face/Off" bölümünün sonu: Gus Fring\'in akıbeti','Gus, Hector\'un bombası patladığında ölür; yarı yüzü yok olur.',H),
 (t,3,'Walt\'ın pizzayı çatıya atması','Skyler ile ayrılık sürecinde Walt pizzayı çatıya fırlatır (Seven Thirty-Seven?/"Caballo sin Nombre" sonrası) — bölüm doğrulanmalı.',V),
 (t,4,'Todd Alquist\'in ilk kez göründüğü iş','Vamonos Pest ile çalışır; tren soygunu bölümünde ("Dead Freight") çocuğu vurur.',H),
 (t,4,'Lydia\'nın kahve/çay içeceğine konulan zehir','Walt, Lydia\'nın Stevia paketine hint hintyağı bitkisinden ricin koyar.',H),
 (t,4,'Brock\'ın zehirlenmesi','Jesse\'nin sandığı gibi ricin değil; Walt\'ın kullandığı Lily of the Valley (vadi zambağı) bitkisi.',H),
 (t,4,'Gale\'in Walt\'a kitapta yazdığı ithaf','"To the other W.W. It\'s an honor working with you. Yours, G.B."',H),
 (t,4,'Hank\'in son sözleri/son sahnesi','Hank, Jack ile pazarlıkta "My name is ASAC Schrader, and you can go f--- yourself" der.',H),
 (i,1,'Sarı koruyucu tulum ve gaz maskesi görseli','Walt ve Jesse\'nin laboratuvar kıyafeti.',H),
 (i,1,'Los Pollos Hermanos logosu/tavuk karakteri','Gus Fring\'in restoranı.',H),
 (i,2,'Walter\'ın siyah şapkası ve gözlüğü (Heisenberg)','Pork pie hat + gözlük.',H),
 (i,2,'Eski kamp karavanı (RV)','İlk laboratuvar karavanı.',H),
 (i,2,'Pontiac Aztek','Walt\'ın ilk arabası; ikonik Aztek.',H),
 (i,3,'Pembe oyuncak ayı gözü (yüzen)','S2 boyunca havuzda yüzen pembe ayı.',H),
 (i,3,'Saul\'ün ofisi: Anayasa bayrak dekoru','Saul\'ün ofisinde Özgürlük Heykeli/kolonlu dekor.',V),
 (i,4,'Walt\'ın ricin sigarası/ sigara paketi','Ricin saklanan sigara.',H),
 (a,1,'Ana jenerik müziği (Dave Porter)','Dizinin tema müziği.',H),
 (a,1,'"Say my name." — "Heisenberg." — "You\'re goddamn right."','Walt/Declan sahnesi (Gray Matter? "Say My Name" S5E7).',H),
 (a,2,'Badfinger — Baby Blue','Final bölümü (Felina) sonu şarkısı.',H),
 (a,2,'"I am the one who knocks" repliği','Walt\'ın Skyler\'a konuşması (S4E6 "Cornered").',H),
 (a,3,'Peter Schilling — Major Tom (Coming Home) karaoke','Gale\'in karaoke videosu.',H),
 (a,3,'Los Cuates de Sinaloa — Negro y Azul','Heisenberg hakkında narcocorrido; S5 finalinde.',H),
 (a,4,'Tommy James & the Shondells — Crystal Blue Persuasion','S5 montajında.',H),
 (a,4,'Hector\'un zil sesi','Zil sesi (Gus\'a karşı).',H),
]

ley = [
 (t,1,'Mecnun ile Leyla\'nın hikâyesinin başlangıcı','Aynı hastanede doğan iki bebek yan yana yatırılır ve beşik kertmesi yapılır.',H),
 (t,1,'Mecnun\'un soyadı ve oyuncu','Mecnun Çınar (Ali Atay).',H),
 (t,1,'Dizinin geçtiği mahalle','Kireçburnu.',H),
 (t,1,'İskender Çınar\'ın mesleği','Taksi şoförü (Ahmet Mümtaz Taylan).',H),
 (t,1,'İsmail Abi\'nin hayali','Babasının gemisinin gelmesini bekler (Serkan Keskin).',H),
 (t,1,'Mahallenin bakkalı','Erdal Bakkal (Cengiz Bozkurt).',H),
 (t,2,'Mecnun\'un rüyalarına giren karakter','Ak Sakallı Dede (Köksal Engür).',H),
 (t,2,'Yavuz Hırsız\'ın kendini tanıtışı','Kendini hırsız değil "performans sanatçısı" olarak görür (Osman Sonant).',V),
 (t,2,'Dizinin senaristi','Burak Aksak.',H),
 (t,2,'Dizinin ilk yayın kanalı ve yılı','TRT 1, 9 Şubat 2011.',H),
 (t,2,'Leyla Yılmaz\'ı oynayan oyuncu','Ezgi Asaroğlu.',H),
 (t,2,'Mecnun\'un üniversite sorunu','Matematik sınavlarında takılır.',V),
 (t,2,'Dizinin ana yönetmeni','Onur Ünlü (başlıca yönetmenlerden).',H),
 (t,3,'Exxen devam sezonları','2021-2023 arasında Exxen\'de yeni sezonlar yayınlandı.',H),
 (t,3,'Sedef karakteri','Zeynep Çamcı oyunculuğunda.',V),
 (t,3,'Şirin karakteri oyuncusu','Müge Boz.',V),
 (t,3,'Erdal Bakkal\'ın soyadı/replik','Şimbilli — repliği doğrulanmalı.',V),
 (t,3,'Pakize Çınar rolü','Mecnun\'un annesi.',V),
 (t,3,'Dizideki gerçeküstü/absürt unsurlar','Fantastik ve felsefi unsurlarla harmanlanan absürt komedi.',H),
 (t,4,'Nurten karakteri','Erdal Bakkal\'ın eşi (Nalan Kuruçim).',V),
 (t,4,'Kaan karakteri','Mahalleden çocuk (Ege Tanman).',V),
 (t,4,'Metin Yılmaz','Leyla Yılmaz\'ın babası (İştar Gökseven).',V),
 (t,4,'Sevim Yılmaz','Leyla\'nın annesi (Ayşe Selen).',V),
 (t,4,'Toplam bölüm sayısı','TRT 1\'de 104; Exxen ile 144 bölüme ulaşır.',V),
 (i,1,'Mahalle bakkalı dükkânı','Erdal Bakkal\'ın dükkânı.',H),
 (i,1,'Sarı taksi','İskender\'in taksisi.',V),
 (i,2,'İsmail Abi sahilde gemi bekliyor','İsmail\'in deniz kenarı bekleyişi.',H),
 (i,2,'Ak Sakallı Dede','Beyaz sakallı dede.',H),
 (i,2,'Yavuz Hırsız maskeli hırsız silüeti','Yavuz Hırsız.',V),
 (i,3,'Pizza kutusu ve kuryenin motosikleti','Sedef karakteri (pizza dağıtımcısı).',V),
 (i,3,'Mecnun\'un matematik defteri','Üniversite sorunu.',V),
 (i,4,'Kireçburnu sokak tabelası','Mahalle detayı.',V),
 (a,1,'Dizi jeneriği','Jenerik müziği.',V),
 (a,1,'İsmail Abi\'nin repliği','"Laappss" benzeri — doğrulanmalı.',V),
 (a,2,'Erdal Bakkal repliği','"Bakgalım ben, bakgal!"',V),
 (a,2,'Ak Sakallı Dede\'nin sesi','Dede sesi.',V),
 (a,3,'Mecnun\'un aşk itirafı repliği','Replik doğrulanmalı.',V),
 (a,3,'İskender\'in taksi radyosu','Sahne doğrulanmalı.',V),
 (a,4,'Final sezon müziği','Doğrulanmalı.',V),
 (a,4,'Mahalle ortam sesi','Doğrulanmalı.',V),
]

sb = [
 (t,1,'SüngerBob\'un yaşadığı yer','Ananas evi, Bikini Bottom.',H),
 (t,1,'SüngerBob\'un en iyi arkadaşı','Patrick Star.',H),
 (t,1,'SüngerBob\'un işi','Krusty Krab\'de aşçı (Krabby Patty).',H),
 (t,1,'Squidward\'ın çaldığı enstrüman','Klarnet.',H),
 (t,1,'SüngerBob\'un evcil hayvanı','Gary, miyavlayan salyangoz.',H),
 (t,1,'Krusty Krab\'in sahibi','Bay Krabs (Mr. Krabs).',H),
 (t,2,'Plankton\'ın restoranı ve bilgisayar eşi','Chum Bucket; eşi Karen.',H),
 (t,2,'Sandy Cheeks\'in memleketi','Teksas; su altında hava dolu kubbede yaşar.',H),
 (t,2,'SüngerBob\'un sürücü kursu hocası','Bayan Puff (Mrs. Puff).',H),
 (t,2,'Hayat kurtarıcı kahramanlar','Mermaid Man ve Barnacle Boy.',H),
 (t,2,'Krabby Patty gizli formülü','Bay Krabs\'in kasasında saklı gizli formül.',H),
 (t,2,'Pearl\'ün kimliği','Bay Krabs\'in kızı, bir balina.',H),
 (t,2,'Hayalet gemi','Flying Dutchman.',H),
 (t,3,'"Band Geeks" bölümünde Squidward\'ın grubu','Squidward ve Bikini Bottom grubu final performansı.',H),
 (t,3,'"Pizza Delivery"','Squidward ve SüngerBob pizza teslimatı.',H),
 (t,3,'"Pickles"','Bay Krabs\'ın salatalık turşusu bölümü.',H),
 (t,3,'"Rock Bottom"','SüngerBob otobüsle Rock Bottom\'a gider.',H),
 (t,3,'"Krusty Krab Training Video"','SüngerBob eğitim videosu bölümü.',H),
 (t,3,'Dizi yaratıcısı','Stephen Hillenburg.',H),
 (t,4,'İlk yayın tarihi','1 Mayıs 1999, Nickelodeon.',H),
 (t,4,'Dizinin ilk bölümü','"Help Wanted".',H),
 (t,4,'"Sweet Victory" şarkısı','Band Geeks\' bölümünde David Glen Eisley.',H),
 (t,4,'Painty the Pirate','Jenerik anlatıcısı Pat Pinney.',V),
 (t,4,'Bubble Bass','Bay Krabs\'ın şikayetçi müşterisi.',H),
 (i,1,'Ananas ev','SüngerBob\'un evi.',H),
 (i,1,'Krabby Patty burgeri','Hamburger.',H),
 (i,2,'Squidward\'ın klarneti','Klarnet.',H),
 (i,2,'Plankton\'ın Chum Bucket','Restoran.',H),
 (i,2,'Patrick\'in taşı','Taş evi.',H),
 (i,3,'Sandy\'nin kubbe evi','Treedome.',H),
 (i,3,'Gary\'nin kabuğu','Salyangoz.',H),
 (i,4,'Krusty Krab kasası','Gizli formül.',V),
 (a,1,'Jenerik şarkısı','"Who lives in a pineapple under the sea?"',H),
 (a,1,'SüngerBob\'un gülüşü','Sünger kahkaha.',H),
 (a,2,'Gary\'nin miyavlaması','Miyav.',H),
 (a,2,'Squidward\'ın klarnet çalması','Klarnet sesi.',H),
 (a,3,'Sweet Victory','Band Geeks\'ten.',H),
 (a,3,'F.U.N. Song','Plankton şarkısı.',H),
 (a,4,'Campfire Song Song','Kamp şarkısı.',H),
 (a,4,'Goofy Goober Rock','Şarkı.',H),
]

cat = [
 (t,1,'Tom ve Jerry','Kedi-fare ikilisi.',H),
 (t,1,'Pokémon: başlangıç Pokémon\'u','Ash\'in Pikachu\'su.',H),
 (t,1,'Şirinler\'in kötü büyücüsü','Gargamel.',H),
 (t,1,'Garfield sevdiği yemek','Lazanya.',H),
 (t,1,'Scooby-Doo\'nun yemeği','Scooby Snacks.',H),
 (t,1,'Pembe Panter','Pembe panter.',H),
 (t,2,'Dexter\'ın Laboratuvarı','Dexter ve kız kardeşi Dee Dee.',H),
 (t,2,'Powerpuff Girls','Çiçek, Kabarcık, Cıvıl.',V),
 (t,2,'Johnny Bravo','Johnny Bravo kıyafeti.',H),
 (t,2,'Kaptan Tsubasa','Futbol çizgi filmi.',H),
 (t,2,'Ninja Kaplumbağalar','Leonardo, Donatello, Michelangelo, Raphael.',H),
 (t,2,'Pinky ve Brain','Dünyayı ele geçirme planı.',H),
 (t,2,'Rugrats','Tommy Pickles.',H),
 (t,3,'Cow and Chicken','İnek ve Tavuk.',H),
 (t,3,'Ed, Edd n Eddy','Üç çocuk, jawbreaker.',H),
 (t,3,'Courage the Cowardly Dog','Cesur Köpek.',H),
 (t,3,'Hey Arnold!','Arnold.',H),
 (t,3,'Animaniacs','Warner kardeşler.',H),
 (t,3,'Captain Planet','Gezegenin kahramanı.',H),
 (t,4,'Johnny Test benzeri doğrulanmalı','Doğrulama gerekir.',V),
 (t,4,'Ren & Stimpy','Çizgi film.',H),
 (t,4,'Rocko\'s Modern Life','Rocko.',H),
 (t,4,'Dragon Ball Z','Goku.',H),
 (t,4,'Sailor Moon','Usagi.',H),
 (i,1,'Pikachu silueti','Pokémon.',H),
 (i,1,'Tom ve Jerry eşyası','Peynir ve fare deliği.',H),
 (i,2,'Scooby-Doo Mystery Machine','Minibüs.',H),
 (i,2,'Garfield','Turuncu kedi.',H),
 (i,2,'Dexter laboratuvarı','Lab.',H),
 (i,3,'Cow and Chicken','Silüet.',H),
 (i,3,'Ed Edd n Eddy','Jawbreaker.',H),
 (i,4,'Courage\'ın pembe başı','Köpek.',H),
 (a,1,'Pokémon jeneriği','"Gotta catch \'em all".',H),
 (a,1,'Tom ve Jerry','Müzik.',H),
 (a,2,'Scooby-Doo havlaması','Ses.',H),
 (a,2,'Pembe Panter teması','Henry Mancini.',H),
 (a,3,'Dexter\'ın Laboratuvarı','Replik/ses.',H),
 (a,3,'Powerpuff Girls jeneriği','Ses.',H),
 (a,4,'Cow and Chicken sesi','Ses.',V),
 (a,4,'Captain Planet jeneriği','Ses.',H),
]

targets = [
 dict(targetId='tr_005', scope='single_show', showId='tr_005', title='Leyla ile Mecnun', collections=['turkish_tv_series'], genres=['comedy','fantasy','drama'],
      rules='single_show: asla hangi dizi/film diye sorma.', topics=mk('tr_005', ley)),
 dict(targetId='show_001', scope='single_show', showId='show_001', title='Breaking Bad', collections=['imdb_top_100_shows'], genres=['crime_thriller','drama'],
      rules='single_show: asla hangi dizi/film diye sorma.', topics=mk('show_001', bb)),
 dict(targetId='crt_023', scope='single_show', showId='crt_023', title='SüngerBob KareŞort / SpongeBob SquarePants', collections=['nostalgic_cartoons'], genres=['comedy'],
      rules='single_show: asla hangi dizi/film diye sorma.', topics=mk('crt_023', sb)),
 dict(targetId='cat_nostalgic_cartoons', scope='category_pool', showId='cat_nostalgic_cartoons', title='90ler & Nostaljik Çizgi Filmler', collections=['nostalgic_cartoons'], genres=['comedy','fantasy'],
      rules='category_pool: 3-4 sn jenerik/karakter sesi/obje ile hangi çizgi film sorularını öne çıkar.', topics=mk('cat_nostalgic', cat)),
]
json.dump({'quotas': {'perTarget': 40, 'difficulty': {'1': 10, '2': 12, '3': 10, '4': 8}, 'type': {'text': 24, 'image_clue': 8, 'audio_clue': 8}},
           'confidenceLegend': {'high': 'doğrulanmış genel bilgi', 'verify_before_writing': 'yazmadan önce kaynakla doğrula; emin olunamazsa soruyu üretme'},
           'targets': targets}, open('scripts/deep_factory/batch1_lore_briefs.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print(plan['batchCount'])
