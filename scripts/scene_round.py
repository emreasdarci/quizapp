"""Build the bilingual scene set, check the entire archive and merge by ID."""
from array import array
from collections import Counter
from hashlib import sha256
import csv
import json
import math
from random import Random
import re
import sys
import wave

from gemini_factory.storage import _to_client_question
from scene_inventory import OUT, ROOT, inventory, read
from scene_sounds import CUES

PACK = ROOT / 'assets/data/quiz_pack.json'
PREFIX = 'scene01_'
RNG = Random(1368)


def norm(s):
    return ' '.join(re.findall(r'\w+', s.lower().replace('ı','i').replace('\u0307','')))


def kind(row):
    if row['prop']:
        return 'image_clue'
    return 'audio_clue' if row['showId'] in CUES else 'text'


def sequence(rows, shows):
    # Balance the reading load between clues. Do not cluster one collection.
    for attempt in range(2000):
        pool = list(rows)
        order = []
        for i in range(len(rows)):
            expected = ('text','image_clue','text','audio_clue')[(i%13)%4]
            candidates = [r for r in pool if kind(r)==expected
                          and (not order or shows[order[-1]['showId']]['categoryId'] != shows[r['showId']]['categoryId'])
                          and all(x['tag']!=r['tag'] for x in order[-4:])
                          and not (r['difficulty']==4 and any(x['difficulty']==4 for x in order[-3:]))
                          and (i or r['difficulty'] < 3)]
            if not candidates:
                break
            item = RNG.choice(candidates)
            order.append(item)
            pool.remove(item)
        if not pool:
            return order
    raise ValueError('Cannot make a balanced rotation')


def build(row, show, idx):
    sid = show['id']
    qid = PREFIX + sid
    options = row['options'][1:]
    RNG.shuffle(options)
    options.insert(idx,row['options'][0])
    q = dict(id=qid,showId=sid,scope='single_show',collections=show['collections'],
             genres=show['genres'],difficulty=row['difficulty'],questionType=kind(row),
             question_tr=row['tr'],question_en=row['en'],correctIndex=idx,
             explanation_tr=row['why'][0],explanation_en=row['why'][1],
             imageAsset=None,visualPrompt_en=None,audioAsset=None,audioType=None,
             maxDurationSec=None,audioProductionNote=None)
    for i,lang in enumerate(('tr','en')):
        q['options_'+lang] = [pair[i] for pair in options]
    if row['prop']:
        q.update(imageAsset=f'assets/images/clues/{qid}.png',
                 visualPrompt_en=row['prop']+'. Original cinematic still life, landscape 16:9, gouache on textured paper, warm amber light, deep teal shadows, one large legible central subject, uncluttered. No logos, people, lettering or numbers, clean studio illustration, no text')
    if sid in CUES:
        q.update(audioAsset=f'assets/audio/questions/{qid}.wav',maxDurationSec=3,
                 audioType='episode_score' if sid in ('show_100','trm_023') else 'sfx_clue',
                 audioProductionNote='Original royalty-free studio synthesis. '+CUES[sid]+'. No samples or copyrighted recordings.')
    return q


def verify_media(q, media):
    image = q['questionType']=='image_clue'
    sound = q['questionType']=='audio_clue'
    for field in ['imageAsset','visualPrompt_en']:
        assert (bool(q[field]) if image else q[field] is None), q['id']
    for field in ['audioAsset','audioType','maxDurationSec','audioProductionNote']:
        assert (bool(q[field]) if sound else q[field] is None), q['id']
    if not (image or sound):
        return
    path = ROOT / (q['imageAsset'] or q['audioAsset'])
    raw = path.read_bytes()
    digest = sha256(raw).digest()
    assert digest not in media
    media.add(digest)
    if image:
        assert raw.startswith(b'\x89PNG\r\n\x1a\n')
        assert q['visualPrompt_en'].endswith('clean studio illustration, no text')
        assert not re.search(r'[çğıöşü]',q['visualPrompt_en'])
        for opt in q['options_en']:
            assert not re.search(r'\b'+re.escape(norm(opt))+r'\b',norm(q['visualPrompt_en'])),q['id']
    else:
        assert q['audioType'] in {'sfx_clue','episode_score','character_voice'}
        with wave.open(str(path),'rb') as f:
            assert 1<=f.getnframes()/f.getframerate()<=q['maxDurationSec']<=4
            samples=array('h',f.readframes(f.getnframes()))
            assert max(map(abs,samples))<32767 and math.sqrt(sum(x*x for x in samples)/len(samples))>400


def run():
    pack = read(PACK)
    shows = {x['id']:x for x in pack['shows']}
    rows = sequence(read(ROOT/'scripts/scene_round.json'),shows)
    assert len(rows)==len(set(r['showId'] for r in rows))==52
    assert set(x['id'] for x in pack['categories']) <= {k for r in rows for k in shows[r['showId']]['allCategoryKeys']}
    history = inventory(pack)
    old = {lang:[(sid,set(norm(text).split()),frozenset(map(norm,opts))) for _,sid,tr,en,a,b,_ in history
                 for text,opts in [(tr,a) if lang=='tr' else (en,b)]] for lang in ('tr','en')}
    indexes = list(range(4))*13
    while True:
        RNG.shuffle(indexes)
        if all(len(set(indexes[i:i+3]))>1 for i in range(50)):
            break
    bank, checks, media = [],[],set()
    for r,index in zip(rows,indexes):
        show=shows[r['showId']]
        q=build(r,show,index)
        assert 1<=q['difficulty']<=4 and 0<=index<=3
        assert r['source'].startswith('https://') and len(r['scores'])==3 and min(r['scores'])>=4
        verify_media(q,media)
        similarities=[]
        for i,lang in enumerate(('tr','en')):
            opts=q['options_'+lang]
            assert len(opts)==len(set(map(norm,opts)))==4 and all(map(norm,opts))
            assert opts[q['correctIndex']]==r['options'][0][i]
            text=q['question_'+lang]
            assert text.endswith('?') and q['explanation_'+lang].strip()
            tokens=set(norm(text).split())
            choices=frozenset(map(norm,opts))
            assert all(choices!=o for _,_,o in old[lang]),(r['showId'],lang)
            score=max(len(tokens&t)/max(len(tokens),len(t)) for _,t,_ in old[lang])
            assert score<.8,(r['showId'],lang,score)
            similarities.append(round(score,3))
            old[lang].append((r['showId'],tokens,choices))
        bank.append(q)
        checks.append([q['id'],show['title']['tr'],q['questionType'],r['tag'],q['difficulty'],index,
                       q['question_tr'],q['options_tr'][index],q['question_en'],q['options_en'][index],
                       *r['scores'],*similarities,r['source']])
    assert len(media)==24 and Counter(indexes)=={k:13 for k in range(4)}
    clients=[_to_client_question(shows[q['showId']],q) for q in bank]
    assert all('correctIndex' not in c for c in clients)
    secrets=[dict(questionId=q['id'],correctIndex=q['correctIndex']) for q in bank]
    for field,key,new in [('questions','id',clients),('question_secrets','questionId',secrets)]:
        ids={x[key] for x in new}
        prev=[q for q in pack[field] if q[key] not in ids]
        pack[field]=prev+new
        assert len(pack[field])==len({q[key] for q in pack[field]}),field
    assert {q['id'] for q in pack['questions']}=={s['questionId'] for s in pack['question_secrets']}
    assert all(0<=s['correctIndex']<4 for s in pack['question_secrets'])
    with (OUT/'qa.csv').open('w',encoding='utf-8-sig',newline='') as fp:
        out=csv.writer(fp)
        out.writerow(['ID','Yapım','Tür','Odak','Zorluk','correctIndex','Soru TR','Cevap TR','Soru EN','Cevap EN',
                      'Kalıp çeşitliliği /5','Merak ve ritim /5','Çeldirici /5','En yakın TR','En yakın EN','Kaynak'])
        out.writerows(checks)
    (OUT/'questions.json').write_text(json.dumps(bank,ensure_ascii=False,indent=2),encoding='utf8')
    from zipfile import ZipFile, ZIP_STORED
    preview = [dict(q, title=shows[q['showId']]['title'], source=r['source'])
               for q,r in zip(bank,rows)]
    page = (ROOT/'scripts/scene_preview.html').read_text(encoding='utf8').replace(
        '__BANK__', json.dumps(preview,ensure_ascii=False))
    (OUT/'index.html').write_text(page, encoding='utf8')
    with ZipFile(OUT/'sahne-turu.zip','w',compression=ZIP_STORED) as archive:
        archive.writestr('index.html',page.replace('"../../"+','"./"+'))
        for q in bank:
            asset=q['imageAsset'] or q['audioAsset']
            if asset:
                archive.write(ROOT/asset,asset)
        for name in ['questions.json','qa.csv','preview.jpg']:
            if (OUT/name).exists():
                archive.write(OUT/name,name)
    print('old records' ,len(history),'total',len(pack['questions']),'media',len(media))
    for key in ['questionType','difficulty','correctIndex']:
        print(key,Counter(q[key] for q in bank))
    print('averages', [round(sum(row[i] for row in checks)/52,2) for i in range(10,13)])
    print('similarities', [max(row[i] for row in checks) for i in (13,14)])
    if '--install' in sys.argv:
        tmp = PACK.with_suffix('.scene.tmp')
        tmp.write_text(json.dumps(pack,ensure_ascii=False,separators=(',',':')),encoding='utf8')
        assert read(tmp)==pack
        tmp.replace(PACK)


if __name__=='__main__':
    run()
