"""Rebuild the local quiz bank from its reviewed baseline, archive and additional sources."""
import csv, hashlib, json, re, subprocess, wave
from collections import Counter, defaultdict
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'output/question_qa'
def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf-8-sig'))

pack = read(OUT / 'original.json')
shows = {s['id']: s for s in pack['shows']}
languages = ('tr','en')
def local(a,b):
    return dict(tr=a,en=b)

def candidates():
    for name, source in [('aktif',pack),('arşiv',read('output/sahne_turu/before.json'))]:
        answers = {s['questionId']:s['correctIndex'] for s in source['question_secrets']}
        assert len(answers)==len(source['questions'])==len(source['question_secrets'])
        for q in source['questions']:
            yield name,q.copy(),answers[q['id']]
    spec = read('scripts/swarm_critic_specs.json')
    for q in spec['visualClues']+spec['deepTrivia']:
        path = 'assets/images/clues/'+q['clueFileName'] if q.get('clueFileName') else None
        yield 'critic',dict(id=q['id'],showId=q['showId'],questionType=q['questionType'],
            text=local(q['textTr'],q['textEn']),options=list(map(local,q['optionsTr'],q['optionsEn'])),
            explanation=local(q['explanationTr'],q['explanationEn']),imageAsset=path),q['correctIndex']
    for f in sorted((ROOT/'scripts').glob('questions_*.js')):
        rows=json.loads(subprocess.check_output(['node','-e','process.stdout.write(JSON.stringify(require(process.argv[1])))',str(f)]))
        for i,q in enumerate(rows):
            yield f.stem,dict(id=f'{f.stem}_{i+1}',showId=q['showId'],questionType='quote' if q.get('isQuote') else 'text',
                text=local(q['tr'],q['en']),options=list(map(local,q['optsTr'],q['optsEn'])),
                explanation=local(q.get('expTr'),q.get('expEn'))),q['ans']
    for folder in ['assets/data/deep_questions','scripts/gemini_factory/swarm_out']:
        for f in sorted((ROOT/folder).glob('*.json')):
            for q in read(f):
                t=q['questionType']
                yield f.parent.name,dict(id=q['id'],showId=q['showId'],difficulty=q['difficulty'],
                    questionType='visual_clue' if t=='image_clue' else t,
                    text=local(q['question_tr'],q['question_en']),options=list(map(local,q['options_tr'],q['options_en'])),
                    explanation=local(q['explanation_tr'],q['explanation_en']),
                    imageAsset=q.get('imageAsset'),audioAsset=q.get('audioAsset')),q['correctIndex']

def norm(s):
    return ' '.join(re.findall(r'\w+',s.casefold().replace('\u0307','')))

def media(q):
    t=q['questionType']
    if t=='visual_clue':
        p=q.get('imageAsset') or ''
        if not p.startswith('assets/images/clues/') or not (ROOT/p).is_file(): return 'Görsel yok'
        with Image.open(ROOT/p) as img: img.verify()
    elif t=='audio_clue':
        p='assets/audio/questions/'+q['id']+'.wav'
        if not (ROOT/p).is_file(): return 'Ses yok'
        with wave.open(str(ROOT/p)) as w:
            if not w.getnframes() or not any(w.readframes(w.getnframes())): return 'Boş ses'
        q['audioAsset']=p
    elif t not in ('text','classic','quote'): return 'Bilinmeyen tür'

accepted,keys,seen,history,audit=[],{},set(),defaultdict(list),[]
def check(source,q,i):
    sid=q['showId']
    if sid not in shows: return 'Yapım yok'
    if type(i)!=int or i not in range(4) or len(q['options'])!=4: return 'Cevap anahtarı'
    if problem:=media(q): return problem
    for lang in languages:
        fields=[q['text'][lang],q['explanation'][lang],*[o[lang] for o in q['options']]]
        if not all(isinstance(v,str) and v.strip() and not re.search(r'�|\b(?:TODO|TBD|undefined)\b',v) for v in fields): return 'Eksik metin'
        if len(fields[0])>260 or max(map(len,fields[2:]))>85: return 'Uzun metin'
        opts=list(map(norm,fields[2:]))
        if len(set(opts))!=4 or not all(opts): return 'Şık tekrarı'
        stem=norm(fields[0])
        if (sid,lang,stem) in seen: return 'Tekrar'
        if not q['id'].startswith(('stage_','scene01_')):
            answer=opts[i]
            if len(answer)>=4 and ' '+answer+' ' in ' '+stem+' ' and not all(' '+x+' ' in ' '+stem+' ' for x in opts):
                return 'Cevap soruda'
            if re.search(r'\b(?:yukarıdaki|aşağıdaki) (?:şıkların|seçeneklerin) (?:hepsi|hiçbiri)|\b(?:all|none) of the above', ' '.join(opts)): return 'Sıraya bağlı şık'
            explanation=norm(fields[1])
            matches=[j for j,o in enumerate(opts) if len(o)>=4 and ' '+o+' ' in ' '+explanation+' ']
            if len(matches)==1 and i not in matches and len(answer)>=4 and answer not in explanation: return 'Açıklama kontrolü'
            words=set(stem.split())
            for prev in history[sid,lang,answer]:
                if len(prev & words)/max(1,len(prev | words))>=.62: return 'Benzer soru'
    if q['id'] in keys:
        if source!='swarm_out': return 'Kimlik çakışması'
        q['id']='swarm_'+q['id']
        assert q['id'] not in keys
    for lang in languages:
        stem=norm(q['text'][lang])
        seen.add((sid,lang,stem))
        history[sid,lang,norm(q['options'][i][lang])].append(set(stem.split()))
    s=shows[sid]
    q.update(categoryId=s['categoryId'],allCategoryKeys=s['allCategoryKeys'])
    q.setdefault('difficulty',2)
    assert 'correctIndex' not in q
    if q['id'].startswith(('vc_','ct_','questions_')) or source in ('deep_questions','swarm_out'):
        pos=int(hashlib.sha256(q['id'].encode()).hexdigest(),16)%4
        q['options'][pos],q['options'][i]=q['options'][i],q['options'][pos]
        i=pos
    accepted.append(q)
    keys[q['id']]=i
    return 'Yayında'

for source,q,i in candidates():
    status=check(source,q,i)
    audit.append([source,q['id'],q['showId'],status,q['text']['tr']])
counts=Counter(q['showId'] for q in accepted)
for src in dict.fromkeys(a[0] for a in audit):
    print(src,Counter(a[3] for a in audit if a[0]==src))
print(len(accepted),len(counts),Counter(counts.values()),Counter(keys.values()))
for filename,rows in [('kontrol',[['Kaynak','Kimlik','Yapım','Karar','Soru'],*audit]),
                      ('yapimlar',[['Yapım','Önce','Sonra'],*[[s['title']['tr'],sum(q['showId']==sid for q in pack['questions']),counts[sid]] for sid,s in shows.items()]])]:
    with (OUT/(filename+'.csv')).open('w',encoding='utf-8-sig',newline='') as file:
        csv.writer(file,delimiter=';').writerows(rows)
assert set(counts)==set(shows) and min(counts.values())>=3
assert all(q['id'] in keys for q in pack['questions'] if q['id'].startswith(('stage_','scene01_')))
pack.update(questions=accepted,question_secrets=[dict(questionId=k,correctIndex=v) for k,v in keys.items()])
(OUT/'quiz_pack.json').write_text(json.dumps(pack,ensure_ascii=False,indent=2),encoding='utf8')
