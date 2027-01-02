"""Build a source-linked bilingual batch. Preview first, then pass --apply."""
from collections import defaultdict,Counter
from pathlib import Path
from functools import cache
import json,random,re,sys,unicodedata

root=Path(__file__).resolve().parents[1]
out=root/'output/question_qa'
pack=root/'assets/data/quiz_pack.json'
read=lambda p: json.loads(p.read_bytes())
def encode(data):
    return json.dumps(data,ensure_ascii=False,separators=(',',':')).encode()
data=read(pack)
shows={s['id']:s for s in data['shows'] if not s['categoryId'].startswith('turkish')}
old=defaultdict(list)
ans={a['questionId']:a['correctIndex'] for a in data['question_secrets']}
for q in data['questions']:old[q['showId']].append(q)
@cache
def norm(x):
    return re.sub('[^a-z0-9]','',unicodedata.normalize('NFKD',x.lower().replace('ı','i')))
def named(n):
    return n not in {'A.S.C.','A.C.E.','Various','Various artists','Netflix','BBC','Hanna-Barbera','Fresh Fish Con','N/A','HBO','Others','ABC','NBC','CBS','Disney','Pixar','Anonymous','Unknown'} and 3<=len(n)<=38 and n[0].isupper() and re.fullmatch(r"[^0-9()[\]|;:=/]+",n) and len(norm(n))>=3
def same(x):return (x,x)
def loc(x):return dict(zip(('tr','en'),x))
def title(i):return tuple(shows[i]['title'][l] for l in ['tr','en'])
def join(x,y):return tuple(a+' → '+b for a,b in zip(x,y))
roles={
2515:('kostüm tasarımı','costume design'),2554:('yapım tasarımı','production design'),
86:('müzik','music'),58:('senaryo','writing'),162:('yapımcılık','producing'),
1431:('yürütücü yapımcılık','executive production'),57:('yönetmenlik','directing'),
344:('görüntü yönetmenliği','cinematography'),1040:('kurgu','editing'),
170:('yaratıcılık','series creation'),161:('oyuncu kadrosu','cast')}
credit={86:'music',58:'script',162:'producer',1431:'executive',57:'direct',344:'camera',1040:'edit',170:'create',161:'cast'}
cf=read(out/'credits_checked.json')
rf=read(out/'roles_checked.json')
refs=read(out/'sources.json')
facts=defaultdict(lambda:defaultdict(set))
parts=defaultdict(dict)
sources=defaultdict(list)
pool=defaultdict(set)
skip={'nf_010':'tt31806037','hbo_011':'tt17490712','nf_005':'tt9619824','nf_006':'tt3496992'}
for i,s in shows.items():
    f=facts[i]
    sources[i].extend(refs.get(i,[]))
    path=out/'wikidata'/f'{i}.json'
    rows=read(path) if path.exists() else []
    if rows and (rows[0]['imdb']!=skip.get(i,rows[0]['imdb']) or len({r['item'] for r in rows})>1):rows=[]
    if rows:
        sources[i].append(rows[0]['item'].replace('http:','https:'))
    for r in rows:
        p=int(r['p'].split('/P')[-1])
        n=r['vLabel']
        if not n or re.match('Q[0-9]',n) or len(n)>75:continue
        if p in roles and p!=170 and not (p in [86,58] and i in cf) and named(n):f[p].add(same(n))
        if p in (915,840,2408,364,1657,166,1411,495,144,921,179,462):
            tr=r.get('tr',n)
            if not r.get('tr') and not (n.isdigit() or p in (1657,144,179) or p in (840,915) and named(n)):continue
            if p in (915,840) and (not named(n) or n in ('Earth','United States','Europe','Asia','World','United Kingdom','North America')):continue
            if p in (166,1411) and not n.startswith('Academy Award for Best '):continue
            if p==2408 and not (n.isdigit() or re.fullmatch('[0-9]{4}s',n)):continue
            if p==364 and n=='American English':n,tr='English','İngilizce'
            if p==495 and n in ['West Germany','Weimar Republic']:continue
            if p in (166,1411) and 'Akademi' not in tr:continue
            if p==1657 and n not in ['PG','G','R','PG-13','NC-17']:continue
            f[p].add((tr,n))
    for p,h in credit.items():
        for n in cf.get(i,{}).get(h,[]):
            if named(n):f[p].add(same(n))
    detail=out/'details'/f'{i}.json'
    if rows and detail.exists():
        for r in read(detail):
            if r['item']!=rows[0]['item']:continue
            actor=r.get('actorLabel','')
            name=r.get('roleLabel') or r.get('name','')
            if named(actor) and named(name) and same(actor) in f[161]:
                parts[i].setdefault(actor,name)
    parts[i].update(rf.get(i,{}))
    for actor,name in list(parts[i].items()):
        if not named(name) or not named(actor) or name==actor or re.search(r'\b(Self|Businessman|Sheriff|Magistrate|Doorgunner|Councillor|Interviewer|Shaman|Lieutenant|Defender|Pickpocket|Nazi|Wächter|Tagesschausprecher|Conductor|Bibelforscher|Zeremonienmeister|Elevator|Reader|Teenage|Doctor|Nanny|Prostitute|Sergeant|Runner|Operator|Duke|Attendant|Lawyer|Reporter|Orderly|Masked|Referee|Youngest|Bodyguard|Major|Himself|Herself|Extra|Man|Woman|Boy|Girl|Guard|Officer|Driver|Narrator|Voice|Young|Old|Child|Doctor|Father|Mother|Cop|Judge|Waiter|Student|Nurse|Soldier|Dancer|Uncredited|Reporter|Customer|Guest|Priest|Detective|Worker|Policeman|Police|Lady|Gangster|Member|Announcer|Singer|Clerk|Kid|Son|Daughter|Owner|Captain|Player|Prisoner|Chief|Bandit|Friend|Bouncer|Henchman|Fan|Bar|Secretary|Assistant|Pilot|Taxi|Agent|Teacher|Passenger|Mayor|The|Hotel|Lawyer|King|Security|Bureau|Party|Girl|Chief|Manager|Director|Boss|Waitress|Receptionist|Clown|Street|Employee|Guy|Wife|Husband|Sailor|Barman|Butler|Coach|Barber|Gentleman|Neighbor|Bully|Patron|Bank|Shop|Fat|Scientist|Thug|Biker|Jailer|Sergeant|Prosecutor|Warden|Alien|Radio|Doctor|Clown|Prison|Masked|Journalist|Ticket|Doorman|Screen|Military|General|Arresting|Jury|Head|Announcer|Producer|Extra|Juror|Taxi|Defendant)\b',name,re.I):
            del parts[i][actor]
        else:f[161].add(same(actor))
    for p,v in f.items():pool[p].update(v)
def clean(v):
    return all(x.strip() and len(x)<=75 and '�' not in x and not re.search(r'\bQ\d+\b|https:|[{}]',x) for x in v)
new=[]
logs={}
used=set()
def ask(kind,stem,correct,others,why,diff=3,extra=None):
    if len(old[k])>=100 or not clean(correct):return False
    opts=[correct]
    def intersects(o):
        return any(norm(x)==norm(y) for z in opts for x,y in zip(o,z))
    for o in others:
        if clean(o) and not intersects(o):
            opts.append(o)
            if len(opts)==4:break
    if len(opts)<4 or any(norm(x) in seen for x in stem):return False
    if any(len(x)>190 for x in stem):return False
    rng.shuffle(opts)
    idx=opts.index(correct)
    qid=f'world_{k}_{len(old[k])+1:03}'
    q=dict(id=qid,showId=k,categoryId=s['categoryId'],allCategoryKeys=s['allCategoryKeys'],difficulty=diff,questionType='text',text=loc(stem),options=list(map(loc,opts)),explanation=loc(why),imageAsset=None,audioAsset=None)
    old[k].append(q)
    seen.update(map(norm,stem))
    new.append((q,dict(questionId=qid,correctIndex=idx)))
    logs[qid]=[kind,sources[k]+(sources[extra] if extra else [])]
    return True
def mix(vals):
    v=sorted(vals)
    rng.shuffle(v)
    return v
def other(p):
    return mix(pool[p]-allvals)
def label(p):
    return roles[p]
for k,s in shows.items():
    if len(old[k])>=100 or any(q['id'].startswith('world_') for q in old[k]):continue
    rng=random.Random('quiz-world-1'+k)
    t,u=title(k)
    f=facts[k]
    allvals=set().union(*f.values())
    seen={norm(x) for q in old[k] for x in q['text'].values()}
    previous={norm(x) for q in old[k] for x in q['options'][ans[q['id']]].values()}
    prompts=' '.join(norm(x) for q in old[k] for x in q['text'].values())
    def fresh(x):return norm(x) not in previous and norm(x) not in prompts
    def one(p,stem,reason,diff=3,wrong=None):
        for v in mix(f[p]):
            if not fresh(v[1]) or p==915 and v[1] in ('Paramount Pictures Corporation','United States'):continue
            if ask(str(p),stem,v,other(p) if wrong is None else wrong,(reason[0].format(v[0]),reason[1].format(v[1])),diff):break
    one(2515,(f'“{t}” karakterlerinin kostümlerini kim tasarladı?',f'Who designed the costumes for {u}?'),('Karakterlerin giyim tarzını belirleyen kostüm tasarımında {} imzası var.','{} is credited with the costume design.'),3)
    one(2554,(f'“{t}” için setlerin görsel dünyasını kuran yapım tasarımcısı kim?',f'Who helped shape the sets of {u} as production designer?'),('Yapım tasarımını üstlenen isimlerden biri {}.','{} worked on the visual world of the sets as production designer.'),4)
    if f[915] and "filminglocation" not in prompts:
        spots=mix(f[915])
        geo=[same(x) for x in ['Helsinki','Montevideo','Reykjavík','Kyoto','Rotterdam','Brisbane','Riga','Brugge','Hobart','Valparaíso','Winnipeg','Salzburg','Bergen','Dakar','Porto','Lima','Bristol','Kobe','Auckland','Antalya','Cusco','Gent','Belfast','Cork','Bordeaux','Nantes','Faro']]
        geo=mix(set(geo)-f[915]-f[840])
        one(915,(f'“{t}” ekibi çekimler için hangi mekânı kullandı?',f'Which location was used to shoot {u}?'),('Çekim yerlerinden biri {}.','The crew filmed on location in {}.'),3,geo)
    one(840,(f'“{t}” hikâyesinin bir kısmı nerede geçer?',f'Where is part of the story of {u} set?'),('Öykünün geçtiği yerler arasında {} var.','The narrative takes place in part in {}.'),2,mix({same(x) for x in ['Oslo','Brugge','Montevideo','Nantes','Faro','Kobe','Kigali','Riga','Helsinki','Bergen','Zagreb','Linz','Dakar','Lima','Gent','Salzburg','Hobart','Dresden','Ankara','Bristol','Bordeaux','Brisbane']}-allvals))
    if len(f[364])==1 and not f[364]&{('Amerikan İngilizcesi','American English')}:
        one(364,(f'“{t}” yapımının özgün dili hangisi?',f'What is the original language of {u}?'),('Yapımın özgün dili {}.','The original language is {}.'),1,mix({('Fransızca','French'),('İtalyanca','Italian'),('İngilizce','English'),('Japonca','Japanese'),('Korece','Korean'),('Almanca','German'),('İspanyolca','Spanish'),('Hintçe','Hindi'),('İsveççe','Swedish')}-f[364]))
    if len(f[495])==1 and k not in ['show_004','show_006','show_008']:
        one(495,(f'“{t}” hangi ülkenin yapımıdır?',f'What is the country of origin of {u}?'),('Yapımın çıkış ülkesi {}.','The production originated in {}.'),1,mix(pool[495]-f[495]-{x for x in pool[495] if x[1] in ['West Germany','Weimar Republic']}))
    if len(f[1657])==1 and s['type']=='movie':
        one(1657,(f'“{t}” ABD’de hangi MPA yaş sınıflandırmasını aldı?',f'What was the US MPA rating for {u}?'),('ABD’de verilen sınıflandırma {}.','The US rating was {}.'),3,[same(x) for x in ['PG','PG-13','R','G','NC-17']])
    if f[166]:
        one(166,(f'“{t}” hangi dalda Oscar kazandı?',f'Which Oscar did {u} win?'),('Yapımın kazandığı ödüller arasında {} yer alıyor.','The production won the {}.'),3,mix(pool[166]-f[166]-f[1411]))
    elif f[1411]:
        one(1411,(f'“{t}” hangi Oscar kategorisinde aday gösterildi?',f'Which Oscar nomination did {u} receive?'),('Yapımın adaylıklarından biri {} içindi.','The production received a nomination for the {}.'),3,mix(pool[1411]-f[1411]-f[166]))
    positions={86:('müzik ekibinde','music team'),58:('senaryo ekibinde','writing team'),162:('yapımcıları arasında','producers'),1431:('yürütücü yapımcıları arasında','executive producers'),57:('yönetmenleri arasında','directors'),344:('görüntü yönetmenleri arasında','cinematographers'),1040:('kurgu ekibinde','editing team'),170:('yaratıcıları arasında','creators')}
    for p in [86,58,162,1431,57,344,1040,170]:
        trpos,enpos=positions[p]
        r,e=label(p)
        names=[n for n in mix(f[p]) if fresh(n[1]) and not any(norm(n[1])==norm(m[1]) and m!=n for m in f[p])]
        if not names:continue
        for n in names[:2 if p in [86,58,162] else 1]:
            peers=[m for m in f[p] if m!=n]
            if n!=names[0]:continue
            if peers:
                hint=mix(peers)[0][0]
                stem=(f'“{t}” yapımının {trpos} {hint} dışında kim yer aldı?',f'Besides {hint}, who was among the credited {enpos} for {u}?')
                why=(f'{hint} ve {n[0]}, {r} alanında görev aldı.',f'{hint} and {n[1]} both received credits for {e}.')
            else:
                stem=(f'“{t}” yapımının {trpos} kim yer aldı?',f'Who was among the credited {enpos} for {u}?')
                why=(f'{n[0]}, “{t}” yapımının {trpos} yer aldı.',f'{n[1]} is credited for {e} on {u}.')
            if ask('crew',stem,n,other(p),why):previous.add(norm(n[1]))
    cast=parts[k]
    names=Counter(cast.values())
    links=[]
    for i in shows:
        if i==k or title(i)==title(k):continue
        for p in roles:
            common=f[p]&facts[i][p]
            for n in sorted(common):
                if p==161 and n[1] not in cast and n[1] not in parts[i]:continue
                links.append((i,p,n))
    selected=set()
    for i,p,n in sorted(mix(links),key=lambda x: x[1]==161 and (x[2][1] not in cast or x[2][1] not in parts[x[0]])):
        if p==170 or i in selected or n in selected or len(selected)>=24:continue
        pair=(*sorted([k,i]),p,n)
        if pair in used:continue
        x,y=title(i)
        r,e=label(p)
        if p==161:
            c=cast.get(n[1])
            b=parts[i].get(n[1])
            if not c or not b:
                tx,ty,px,py,part=(t,u,x,y,c) if c else (x,y,t,u,b)
                stem=(f'“{tx}” yapımında {part} rolünü üstlenen hangi isim “{px}” kadrosunda da yer aldı?',f'Who played {part} in {ty} and also appeared in {py}?')
                why=(f'{n[0]}, “{tx}” yapımında {part} rolünü üstlendi. “{px}” kadrosunda da yer aldı.',f'{n[1]} played {part} in {ty} and was also in the cast of {py}.')
                if ask('linked_cast',stem,n,mix(facts[i if c else k][161]-facts[k if c else i][161])+mix(pool[p]-allvals-facts[i][p]),why,3,i):
                    selected.update([i,n]);used.add(pair)
                continue
            if norm(b)==norm(c) or norm(c) in norm(b) or norm(b) in norm(c):continue
            stem=(f'“{t}” kadrosunda {c}, “{x}” kadrosunda {b} rolünü üstlenen isim kim?',f'Who played {c} in {u} and {b} in {y}?')
            why=(f'{n[0]}, {c} ve {b} karakterlerine hayat verdi.',f'{n[1]} played both {c} and {b}.')
        else:
            stem=(f'“{t}” ile “{x}” için {r} alanında çalışan ortak isim kim?',f'Who worked on both {u} and {y} in the field of {e}?')
            why=(f'{n[0]} her iki yapımın da künyesinde {r} alanında yer alır.',f'{n[1]} received credits for {e} on both productions.')
        if ask('shared',stem,n,mix(pool[p]-allvals-facts[i][p]),why,3,i):
            selected.update([i,n]);used.add(pair)
    candidates=[(a,c) for a,c in cast.items() if fresh(a) and fresh(c) and names[c]==1 and same(a) not in selected]
    candidates=mix(candidates)
    for j,(actor,char) in enumerate(candidates[:8]):
        wrong=[same(a) for a,c in mix(cast.items()) if c!=char and norm(c) not in norm(char) and norm(char) not in norm(c)]
        if len(wrong)<3:wrong+=other(161)
        if j%2 and len(cast)>4:
            stem=(f'“{t}” kadrosunda {actor} hangi karaktere hayat verdi?',f'Which character did {actor} play in {u}?')
            correct=same(char)
            wrong=[same(c) for a,c in mix(cast.items()) if a!=actor and norm(c) not in norm(char) and norm(char) not in norm(c)]
        else:
            stem=(f'“{t}” yapımında {char} rolünü kim üstlendi?',f'Who played {char} in {u}?')
            correct=same(actor)
        ask('character',stem,correct,wrong,(f'{t} kadrosunda {char} rolünde {actor} yer alır.',f'{actor} plays {char} in {u}.'),2)
    # Test distinct actor-character matches, keeping all four options within this production.
    for j in range(8,min(len(candidates)-3,20),4):
        four=candidates[j:j+4]
        if len({norm(c) for _,c in four})!=4:continue
        actor,char=four[0]
        others=four[1:]
        wrong=[same(a+' → '+others[(b+1)%3][1]) for b,(a,c) in enumerate(others)]
        hint=others[0][0]
        ask('pairs',(f'“{t}” kadrosundan {hint} ve diğer oyuncular için hangi rol eşleşmesi doğru?',f'Which cast pairing is correct among these options featuring {hint} and other actors from {u}?'),same(actor+' → '+char),wrong,(f'{actor}, {char} rolünü üstlendi. {hint} ise {others[0][1]} karakterini canlandırdı.',f'{actor} played {char}, while {hint} played {others[0][1]}.'),3)
    if f[2408] and k not in ['show_087','movie_004']:
        years=sorted({int(n) for tr,n in f[2408] if re.fullmatch('[12][0-9]{3}',n)})
        if years and max(years)-min(years)<10 and len({y//10 for y in years})==1:
            year=years[0]//10*10
            if str(year) not in prompts:
                ask('period',(f'“{t}” öyküsünde hangi döneme ait olaylar yer alır?',f'Which period is depicted in {u}?'),same(f'{year}–{year+9}'),[same(f'{year+j}–{year+j+9}') for j in mix([-110,80,-70,120])],(f'Öyküde {years[0]} yılına ait olaylar var.',f'The story includes events set in {years[0]}.'))
print(len(new),Counter(x[0] for x in logs.values()),Counter(min(100,len(old[k]))//10 for k in shows))
assert len(logs)==len(new)
assert not set(logs).intersection(ans)
for q,a in new:
    assert a['questionId']==q['id'] and 0<=a['correctIndex']<4
    for l in ['tr','en']:
        assert len({o[l] for o in q['options']})==len(q['options'])==4
        assert all(o[l] for o in q['options']) and q['text'][l] and q['explanation'][l]
    assert '�' not in str(q)
if new:
    (out/'world-preview.json').write_bytes(encode(new))
    (out/'world-sources.json').write_bytes(encode(logs))
if '--apply' in sys.argv and new:
    assert pack.read_bytes()==encode(data)
    for q,a in new:
        data['questions'].append(q)
        data['question_secrets'].append(a)
    tmp=pack.with_suffix('.tmp')
    tmp.write_bytes(encode(data))
    assert read(tmp)==data
    tmp.replace(pack)

