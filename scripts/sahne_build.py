"""Assemble the bilingual text bank and export a local review copy."""
import csv
import json
import random
import re
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
PACK = HERE.parent / 'assets/data/quiz_pack.json'
OUT = HERE.parent / 'output/sahne_turu'
OUT.mkdir(exist_ok=True, parents=True)


def read(path):
    return json.loads(path.read_text('utf-8-sig'))


def write_csv(name, rows):
    with (OUT / name).open('w', newline='', encoding='utf-8-sig') as file:
        csv.writer(file, delimiter=';').writerows(rows)


def check(ok, detail):
    if not ok:
        raise ValueError(detail)


def local(tr, en):
    return dict(tr=tr, en=en)


def group(sid):
    return sid.split('_')[0].replace('trs', 'tr')


roles = {
    'w': ('Senaryo ekibinde hangi isim var?', 'Who has a writing credit?', 'Senaryo', 'Writing'),
    'b': ('Uyarlandığı eserin yaratıcıları arasında kim var?', 'Who helped create the source material?', 'Kaynak eser', 'Source material'),
    'd': ('Yönetmen koltuğuna kim oturdu?', 'Who has a directing credit?', 'Yönetmenlik', 'Direction'),
    'm': ('Müziklerin bestelenmesinde kimin imzası var?', 'Who composed music for this production?', 'Beste', 'Music'),
    'c': ('Yapımın yaratıcıları arasında kim var?', 'Who is credited as a creator?', 'Yaratıcı', 'Creator'),
    'a': ('Diziyi televizyon için geliştiren ekipte kim var?', 'Who helped develop the series for television?', 'Geliştirme', 'Development'),
    'n': ('Orijinal İngiliz yapımında anlatıcının sesi kime ait?', 'Who narrates the original British version?', 'Anlatıcı', 'Narration'),
    'g': ('Diziye ilham veren oyun serisini kim yarattı?', 'Who created the game franchise that inspired the series?', 'Oyun fikri', 'Game creator'),
    't': ('Açılışta duyduğun ana temayı kim besteledi?', 'Who composed the opening theme?', 'Jenerik müziği', 'Opening theme'),
    'p': ('Yapımcılar arasında hangi isim var?', 'Who worked as a producer?', 'Yapım', 'Production'),
}
special = {
    'n': ['Brian Cox', 'David Attenborough', 'Morgan Freeman', 'Stephen Fry', 'Carl Sagan', 'Neil deGrasse Tyson'],
    'g': ['Shigeru Miyamoto', 'Hideo Kojima', 'Yuji Naka'],
    'trm_013': ['Cahit Berkay', 'Zülfü Livaneli', 'Fahir Atakoğlu'],
    'ani_018': ['Yoko Kanno', 'Kenji Kawai', 'Yuki Kajiura'],
    'crt_005': ['Alan Menken', 'Randy Newman', 'Danny Elfman'],
    'crt_029': ['Hanna-Barbera', 'The Duffer Brothers', 'The Brothers Chaps'],
    'ind_m': ['Pritam', 'R. D. Burman', 'Amit Trivedi', 'Vishal Bhardwaj'],
}
pairs = [
    {'William Hanna', 'Joseph Barbera'}, {'Craig McCracken', 'Genndy Tartakovsky'},
    {'Yavuz Turgul', 'Sulhi Dölek'}, {'Yılmaz Güney', 'Şerif Gören'},
    {'Christopher Nolan', 'Jonathan Nolan'}, {'Lana Wachowski', 'Lilly Wachowski'},
]
credits = read(HERE / 'sahne_credits.json')


def credit(sid, title):
    rng = random.Random(sid)
    role, name, source = credits[sid]
    tr, en, label, eng = roles[role]
    if sid in ('show_010', 'show_011'):
        tr, en = 'Kozmik yolculukta bize hangi bilim insanı rehberlik ediyor?', 'Which scientist hosts this journey through the cosmos?'
    if sid == 'crt_029':
        tr, en = 'Seriyi hangi yaratıcı ekip geliştirdi?', 'Which creative team created the series?'
    if role == 'w':
        tr, en = rng.choice([(tr, en), ('Senaryoya kim katkı verdi?', 'Who contributed to the script?'),
                             ('Senaryo kredilerinde kimin adı geçer?', 'Who is listed among the writers?')])
    if role == 'b' and rng.randrange(2):
        tr, en = 'Hikâyeye kaynaklık eden eserde kimin imzası var?', 'Whose work is this adapted from?'
    if role == 'd' and rng.randrange(2):
        tr, en = 'Kamera arkasında yönetmen olarak kim görev aldı?', 'Who worked behind the camera as a director?'
    avoid = {name, 'Man of Action'}
    for pair in pairs:
        if name in pair:
            avoid.update(pair)
    others = []
    for key in [sid, role, group(sid) + '_' + role]:
        others.extend(special.get(key, []))
    for same in [True, False]:
        pool = sorted({v[1] for k, v in credits.items()
                       if group(k) == group(sid) and (not same or v[0] == role)})
        rng.shuffle(pool)
        others.extend(pool)
    wrong = [o for o in dict.fromkeys(others) if o not in avoid][:3]
    opt = '|'.join([name] + wrong)
    return [sid, f'“{title["tr"]}” · {tr}', f'“{title["en"]}” · {en}', opt, opt,
            f'{title["tr"]} · {label} — {name}', f'{title["en"]} · {eng} — {name}', 3, source, False]


pack = read(PACK)
shows = {s['id']: s for s in pack['shows']}
check(set(credits) == set(shows), 'Credit coverage')
scenes = defaultdict(list)
for name in ['anime', 'world', 'movies', 'shows', 'yerli', 'anime_extra', 'world_extra', 'trm_extra']:
    for row in read(HERE / f'sahne_{name}.json'):
        check(len(row) == 10 and row[0] in shows, row)
        scenes[row[0]].append(row)
missing = [sid for sid in shows if len(scenes[sid]) != 2]
check(not missing, missing[:10])
rows = []
answers = {}
notes = {}
stems = set()
rng = random.Random(476)
ids = sorted(shows)
rng.shuffle(ids)
for n, sid in enumerate(ids):
    show = shows[sid]
    slots = [i for i in range(4) if i != n % 4]
    rng.shuffle(slots)
    for j, r in enumerate(scenes[sid] + [credit(sid, show['title'])]):
        _, tr, en, a, b, et, ee, level, url, viral = r
        kind = 'k' if j == 2 else 'v' if viral else 's'
        qid = f'stage_{kind}_{sid}_{j + 1}'
        check(level in range(1, 5) and type(viral) is bool, qid)
        aa, bb = a.split('|'), b.split('|')
        for opts, stem, exp in [(aa, tr, et), (bb, en, ee)]:
            check(len(opts) == len({o.strip().casefold() for o in opts}) == 4, (qid, opts))
            check(all(o.strip() for o in opts + [stem, exp]), qid)
            check(stem.casefold() not in stems, (qid, stem))
            stems.add(stem.casefold())
        order = [1, 2, 3]
        rng.shuffle(order)
        order.insert(slots[j], 0)
        answers[qid] = slots[j]
        notes[qid] = ('Künye' if j == 2 else 'Viral / ikonik' if viral else 'Sahne', url)
        rows.append(dict(id=qid, categoryId=show['categoryId'], showId=sid,
                         allCategoryKeys=show['allCategoryKeys'], difficulty=level,
                         questionType='text', text=local(tr, en), explanation=local(et, ee),
                         options=[local(aa[i], bb[i]) for i in order],
                         imageAsset=None, visualPrompt_en=None, audioAsset=None,
                         audioType=None, maxDurationSec=None, audioProductionNote=None))
check(len(set(Counter(answers.values()).values())) == 1, 'Unbalanced answer key')

backup = OUT / 'before.json'
if not backup.exists():
    check(not any(q['id'].startswith('stage_') for q in pack['questions']), 'Missing original archive')
    backup.write_bytes(PACK.read_bytes())
original = read(backup)
old_key = {s['questionId']: s['correctIndex'] for s in original['question_secrets']}
old = []
audit = [['Kimlik', 'Yapım', 'Karar', 'Soru', 'A', 'B', 'C', 'D', 'Doğru']]
scene_words = re.compile('sahne|final|açılış|ınca|ince|unca|ünce|ken |dığında|diğinde|duğunda|düğünde')
dry = re.compile('oyuncu|yönetmen|yılında|dakika|senarist|canlandır|çekim|kamera arkası|ödül|efsane|viral|internet|neden bu kadar|sosyal medya|yapımcı')
facts = defaultdict(set)


def tokens(text):
    return {w[:5] for w in re.findall(r'\w+', text.lower()) if len(w) >= 4} - {'which', 'does', 'what', 'when', 'where', 'from', 'that', 'with', 'after', 'this', 'scene', 'into', 'their', 'have', 'first'}


def fact(q, key):
    return tokens(q['text']['en'] + ' ' + q['options'][key]['en'])


for q in rows:
    facts[q['showId']].add(frozenset(fact(q, answers[q['id']])))
for q in original['questions']:
    sid, uid = q['showId'], q['id']
    i = old_key[uid]
    if q['questionType'] in ('text', 'classic'):
        t = q['text']['tr']
        words = fact(q, i)
        if uid.startswith('scene01_') or sid == 'show_101':
            reason = 'Korundu · özel tur'
        elif dry.search(t.lower()) or not scene_words.search(t.lower()):
            reason = 'Arşiv · sahne seçkisi dışında'
        elif len(t) > 110 or len(q['text']['en']) > 130 or any(
                len({o[lang].strip().lower() for o in q['options']}) != 4 or
                any(len(o[lang]) > 44 for o in q['options']) for lang in ('tr', 'en')):
            reason = 'Arşiv · uzunluk veya şıklar'
        elif any(len(words & w) >= 2 or words == w for w in facts[sid]) or t.casefold() in stems:
            reason = 'Arşiv · benzerlik riski'
        elif uid not in {
            'movie_036_q27', 'movie_036_q37', 'movie_043_q50', 'show_073_q37',
            'movie_003_q04', 'movie_016_q24', 'movie_030_q30', 'movie_034_q15',
            'show_022_quote_q03', 'show_039_q17', 'show_007_quote_q07',
            'movie_005_q32', 'movie_029_q19', 'movie_029_q49', 'show_002_quote_q06'
        }:
            reason = 'Arşiv · editoryal eleme'
        else:
            reason = 'Korundu · kısa sahne'
            facts[sid].add(frozenset(words))
            stems.add(t.casefold())
        audit.append([uid, shows[sid]['title']['tr'], reason, t, *[o['tr'] for o in q['options']], 'ABCD'[i]])
        if reason.startswith('Arşiv'):
            continue
    old.append(q)
    answers[uid] = i

write_csv('eski_havuz.csv', audit)
pack['questions'] = old + rows
pack['question_secrets'] = [dict(questionId=q['id'], correctIndex=answers[q['id']]) for q in pack['questions']]
check(len(answers) == len(pack['questions']), 'Duplicate IDs')
media = lambda data: [q for q in data['questions'] if q['questionType'] in ('visual_clue', 'audio_clue')]
check(media(pack) == media(original), 'Media changed')
review = [['Kimlik', 'Yapım', 'Tür', 'Zorluk', 'TR', 'A', 'B', 'C', 'D', 'Doğru', 'Cevap', 'Açıklama',
           'EN', 'A EN', 'B EN', 'C EN', 'D EN', 'Answer', 'Explanation', 'Önceki kaynak bağlantısı', 'Kontrol notu']]
bank = []
for q in sorted(pack['questions'], key=lambda x: (shows[x['showId']]['title']['tr'].casefold(), x['id'])):
    if q['questionType'] not in ('text', 'classic'):
        continue
    uid = q['id']
    idx = answers[uid]
    title = shows[q['showId']]['title']
    label, url = notes.get(uid, ('Önceki tur', ''))
    data = dict(id=uid, title=title, difficulty=q['difficulty'], correctIndex=idx,
                source=url or '', showId=q['showId'], kind=label)
    fields = [uid, title['tr'], label, q['difficulty']]
    for lang in ('tr', 'en'):
        opts = [o[lang] for o in q['options']]
        check(len(opts) == len(set(opts)) == 4 and idx in range(4), uid)
        data['question_' + lang] = q['text'][lang]
        data['options_' + lang] = opts
        data['explanation_' + lang] = q['explanation'][lang]
        fields.extend([q['text'][lang], *opts])
        if lang == 'tr':
            fields.append('ABCD'[idx])
        fields.extend([opts[idx], q['explanation'][lang]])
    review.append(fields + [url, ''])
    bank.append(data)
write_csv('kontrol.csv', review)
print(Counter(x[2] for x in audit[1:]))
print(Counter(q['kind'] for q in bank), len(pack['questions']))

template = (HERE / 'scene_preview.html').read_text('utf8')
template = template.replace('52</title>', str(len(bank)) + '</title>')
template = template.replace('<progress max="52"', """<p><select aria-label="Yapım" id="show" style="width:100%;font:inherit;padding:10px;border-radius:8px">
<option value="">Tüm yapımlar / All titles</option></select></p>
<progress max="1" """)
template = template.replace('const bank=__BANK__;', """const all=__BANK__;
let bank=all;""")
template = template.replace('idx===51', 'idx===bank.length-1').replace('idx===52', 'idx===bank.length')
template = template.replace('idx+1,52', 'idx+1,bank.length').replace('+" / 52"', '+" / "+bank.length')
template = template.replace('  document.documentElement.lang=lang;', '''  document.documentElement.lang=lang;
  document.querySelector("progress").max=bank.length;''')
template = template.replace('byId("source").hidden=pick===null;', 'byId("source").hidden=pick===null || !q?.source;')
template = template.replace('byId("lang").onclick=', """const select=byId("show");
const titles=new Map(all.map(q=>[q.showId,q.title.tr]));
for(const [id,title] of titles)select.add(new Option(title,id));
select.onchange=()=>{
  bank=select.value?all.filter(q=>q.showId===select.value):all;
  idx=points=0;
  pick=null;
  render();
};
byId("lang").onclick=""")
template = template.replace('__BANK__', json.dumps(bank, ensure_ascii=False).replace('</', '<\\/'))
(OUT / 'index.html').write_text(template, encoding='utf8')
review_html = (HERE / 'sahne_review.html').read_text('utf8')
review_html = review_html.replace('__BANK__', json.dumps(bank, ensure_ascii=False).replace('</', '<\\/'))
(OUT / 'incele.html').write_text(review_html, encoding='utf8')
tmp = PACK.with_suffix('.tmp')
tmp.write_text(json.dumps(pack, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
check(read(tmp) == pack, 'Serialization mismatch')
tmp.replace(PACK)
