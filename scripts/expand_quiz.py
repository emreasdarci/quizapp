"""Expand the reviewed quiz pack offline from the project's scene and credit records."""
from pathlib import Path
from collections import defaultdict,Counter
import re,json,random,csv,hashlib
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'output/question_qa'
def read(f):return json.loads(f.read_text(encoding='utf-8-sig'))
from functools import cache
@cache
def norm(x):return re.sub(r'[^\w]','',x.casefold().replace('ı','i'))
def uniq(seq):return list(dict.fromkeys(seq))
def both(x):return (str(x),str(x))
def loc(t):return dict(zip(('tr','en'),t))
def bi(t):return (t['tr'],t['en'])
def pair(x,y,sep=' · '):return tuple(a+sep+b for a,b in zip(x,y))
def valid(n):
 return 2<=len(n)<=39 and n[0].isupper() and not re.search(r'[\d|;:/()\[\]{}=<>]|https|uncredited|himself|herself|themselves|Unknown|^Self$',n,re.I)
def trim(x):return re.split(r'\s*\(|\[|\s+–\s+|\s+as\s+',x)[0].strip()
def save(path,obj):path.write_text(json.dumps(obj,ensure_ascii=False,separators=(',',':')),encoding='utf8')
pack=read(OUT/'quiz_pack.json')
S={s['id']:s for s in pack['shows']}
T={k:bi(s['title']) for k,s in S.items()}
Y={k:int(s['year'][:4]) for k,s in S.items()}
A={q['questionId']:q['correctIndex'] for q in pack['question_secrets']}
base=defaultdict(list)
for q in pack['questions']:base[q['showId']].append(q)
credits=read(ROOT/'scripts/sahne_credits.json')
audit={q['id']:q for q in read(ROOT/'scripts/swarm_cover_audit.json')['allCovers']}
labels={
 'direct':('Yönetmen','Director','Directed by|Yönetmen|Yönetmenler'),
 'script':('Senaryo','Screenplay','Screenplay by|Written by|Senarist|Senaristler'),
 'story':('Öykü','Story','Story by|Öykü'),
 'create':('Yaratıcı','Creator','Created by'),
 'develop':('Geliştirme','Development','Developed by'),
 'music':('Müzik','Music','Music by|Besteci|Besteciler|Composer|Composers'),
 'theme':('Jenerik müziği','Theme music','Theme music composer'),
 'producer':('Yapımcı','Producer','Produced by|Producers|Producer|Yapımcı|Yapımcılar'),
 'executive':('Yürütücü yapımcı','Executive producer','Executive producer|Executive producers'),
 'edit':('Kurgu','Editing','Edited by|Editor|Editors|Kurgucu|Kurgucular'),
 'camera':('Görüntü yönetmeni','Cinematography','Cinematography|Görüntü yönetmeni'),
 'narrate':('Anlatıcı','Narrator','Narrated by'),
 'host':('Sunucu','Presenter','Presented by'),
 'studio':('Yapım şirketi','Production company','Productioncompany|Productioncompanies|Production company|Production companies|Yapım şirketi|Yapım şirketleri'),
 'network':('Yayıncı','Network','Network|Kanal|Platform'),
 'dist':('Dağıtım','Distribution','Distributed by|Dağıtım şirketi'),
 'cast':('Oyuncu kadrosu','Cast','Starring|Voices of|Başroller|Başrol'),
 'source':('Kaynak eser','Source material',''),
 'game':('Oyunun yaratıcısı','Game creator','')}
lookup={h:r for r,(_,_,cols) in labels.items() for h in cols.split('|') if h}
aliases=dict(w='script',d='direct',m='music',b='source',c='create',a='develop',p='producer',n='narrate',t='theme',g='game')
orgs={'studio','network','dist'}
P={};C={};sources={};pool=defaultdict(list);numeric=defaultdict(dict)
for k,s in S.items():
 p=defaultdict(list);pairs=[];role,person,link=credits[k];refs=[link]
 path=OUT/'facts'/(k+'.json')
 d=read(path) if path.exists() and k not in ('trm_007','trm_087','ind_008','ind_009','ind_019','crt_018','crt_019','crt_017') else {}
 if k.startswith('ani_') and any(r[0]=='Published by' for r in d.get('rows',[])):d={}
 if d:refs.append(d['url'])
 for h,values,links in d.get('rows',[]):
  if h in ('Running time','Süre') and s['type']=='movie':
   m=re.fullmatch(r'(\d{2,3})\s*(?:minutes|mins?|dakika|dk\.?)',values[0].strip(),re.I)
   if m and len(values)==1:numeric[k]['runtime']=int(m[1])
  if h not in lookup:continue
  r=lookup[h]
  for v in values:
   for a in re.split(r', (?!Jr\.|Sr\.)|\s+and\s+|\s+ve\s+',v):
    n=trim(a)
    if valid(n) and not n.startswith(('Orchestrated by','Conducted by','Music by')) and (r in orgs or len(n.split())<6):p[r].append(n)
 if k in audit:
  item=audit[k];refs.append('https://www.imdb.com/title/'+item['verifiedImdbId']+'/')
  if not p['cast']:
   p['cast']=[v.strip() for v in trim(item['verifiedCast']).split(',') if valid(v.strip())]
 if valid(person):p[aliases[role]].append(person)
 tv=OUT/'tv'/(k+'.json')
 if tv.exists():
  z=read(tv);refs.append(z['url']);pairs.extend(z['pairs'])
 for line in d.get('cast',[]):
  a=re.split(' as | – | - ',line,maxsplit=1)
  if len(a)!=2:continue
  actor,char=map(lambda x:trim(re.split(r'[:,;]| — | who |\s+is a ',x)[0]),a)
  if char in p['cast']:actor,char=char,actor
  if actor in p['cast']:pairs.append((actor,char))
 for head,rows in d.get('pairs',[]):
  if len(head)<2:continue
  for ix,iy in [(0,1),(1,0)]:
   if head[ix].lower() not in ['oyuncu','actor','cast'] or head[iy].lower() not in ['karakter','character','rol','rolü','role']:continue
   for row in rows:
    if len(row)>=2 and trim(row[ix]) in p['cast']:pairs.append((trim(row[ix]),trim(row[iy])))
 filtered={}
 for a,b in pairs:
  a,b=trim(a),trim(b)
  if k.startswith('movie_') and len(b.split())>3:continue
  if not valid(a) or not valid(b) or len(b.split())>5 or a==b or b in p['cast'] or b in filtered.values() or a in filtered:continue
  if re.search(r' as |\b(?:and|or|aka|the voice of|ve|ses)\b|\.{2}|,',b,re.I):continue
  filtered[a]=b
  if a not in p['cast']:p['cast'].append(a)
 C[k]=filtered;P[k]={r:uniq(v) for r,v in p.items() if v}
 for r,ns in P[k].items():pool[r].extend(ns)
 sources[k]=uniq(refs)
for r in pool:pool[r]=sorted(set(pool[r]))
save(OUT/'sources.json',sources)
save(OUT/'credits_checked.json',P)
save(OUT/'roles_checked.json',C)
print('roles',sum(map(len,C.values())),sum(bool(c) for c in C.values()),'credits',sum(len(x) for x in P.values()))
# Build questions with aligned bilingual options. The unshuffled first option is correct.
new=[];stats=Counter();review=[]
def pick(items,n=1):
 items=uniq(items)
 return rng.sample(items,min(n,len(items)))
def emit(kind,stem,opts,why,diff=2,img=None):
 if len(opts)!=4 or any(len(set(norm(o[i]) for o in opts))!=4 for i in (0,1)):return
 if any(not x.strip() or len(x)>220 for x in stem) or any(not x.strip() or len(x)>86 for o in opts for x in o):return
 if any(norm(stem[i]) in used[i] for i in (0,1)):return
 if kind in ('actor','character','cast','crew','job','link','common','castpair') and any(norm(opts[0][i]) in norm(stem[i]) for i in (0,1)):return
 for i in (0,1):used[i].add(norm(stem[i]))
 drafts[kind].append((stem,opts,why,diff,img))

def year_options(y,minval=1888,maxval=2026):
 return [both(y)]+[both(x) for x in pick([y+i for i in [-7,-5,-3,-2,-1,1,2,3,5,7] if minval<=y+i<=maxval],3)]
def line(t,x):return pair(T[t],x,' — ')
def rolelabel(r):return labels[r][:2]
def staff(r):return [n for n in P[k].get(r,[]) if len(n)>1]
def wrong(r):
 return rng.sample(neg[r],min(3,len(neg[r])))
def labelled(t,r,n):return line(t,pair(rolelabel(r),both(n)))
def cast_label(t):
 return ('Seslendirme kadrosu','Voice cast') if t.startswith(('ani_','crt_')) else ('Oyuncu kadrosu','Cast')
def scene(t):
 return [q for q in base[t] if q['id'].startswith(('stage_s_','stage_v_'))]
def quizpart(q):
 i=A[q['id']];op=q['options']
 return (bi(q['text']),bi(op[i]),bi(rng.choice([x for j,x in enumerate(op) if j!=i])))
def combo(x,y):
 a,b=x;c,d=y
 return [pair(a,c),pair(a,d),pair(b,c),pair(b,d)]
def multichoice(t,r):
 good=rng.choice(P[t][r]);bad=rng.choice(pool[r])
 while bad in P[t][r]:bad=rng.choice(pool[r])
 return both(good),both(bad)
def prefix(t,stem):
 return tuple(x if norm(n) in norm(x) else f'{n} — {x}' for n,x in zip(T[t],stem))
def timeline(t):return line(t,both(Y[t]))
def order(items):return tuple(' → '.join(T[u][i] for u in items) for i in (0,1))
def chronology(t,peers):
 y=Y[t];tr,en=T[t]
 emit('year',(f'“{tr}” ilk kez hangi yıl izleyiciyle buluştu?',f'In which year did “{en}” debut?'),year_options(y),timeline(t),1)
 if t in numeric:
  z=numeric[t]['runtime']
  emit('runtime',(f'“{tr}” filminin süresi kaç dakikadır?',f'How many minutes long is “{en}”?'),year_options(z,1,500),line(t,(f'{z} dakika',f'{z} minutes')))
 for sign in [-1,1]:
  candidates=[u for u in peers if (Y[u]-y)*sign>0]
  others=[u for u in peers if (Y[u]-y)*sign<0]
  if candidates and len(others)>=3:
   a=candidates[0]
   text=('önce','before') if sign<0 else ('sonra','after')
   emit('era',(f'Hangi yapım “{tr}” ile karşılaştırıldığında daha {text[0]} çıktı?',f'Which title debuted {text[1]} “{en}”?'),[T[x] for x in [a]+others[:3]],pair(timeline(t),timeline(a)))
  for a in candidates[:2]:
   delta=abs(y-Y[a])
   emit('gap',(f'“{tr}” ile “{T[a][0]}” arasında çıkış yıllarına göre kaç yıl var?',f'How many years apart were the debuts of “{en}” and “{T[a][1]}”?'),year_options(delta,1,130),pair(timeline(t),timeline(a)))
   alt=[u for u in peers if Y[u]!=Y[a] and (Y[u]-y)*sign>0][:3]
   when=('önce','before') if sign<0 else ('sonra','after')
   emit('offset',(f'“{tr}” ile kıyaslandığında tam {delta} yıl {when[0]} çıkan yapım hangisi?',f'Which title debuted exactly {delta} years {when[1]} “{en}”?'),[T[x] for x in [a]+alt],pair(timeline(t),timeline(a)))
 same=[u for u in peers if Y[u]==y]
 if same:emit('same',(f'Hangisi “{tr}” ile aynı yıl çıktı?',f'Which title came out in the same year as “{en}”?'),[T[same[0]]]+[T[x] for x in peers if Y[x]!=y][:3],pair(timeline(t),timeline(same[0])))
 import itertools
 for j in range(3):
  a,b=peers[8+j*2:10+j*2]
  if len({y,Y[a],Y[b]})<3:continue
  seq=tuple(sorted([t,a,b],key=Y.get))
  choices=[seq]+pick([x for x in itertools.permutations(seq) if x!=seq],3)
  emit('order',(f'“{tr}”, “{T[a][0]}” ve “{T[b][0]}” hangi sırayla çıktı?',f'In what order did “{en}”, “{T[a][1]}” and “{T[b][1]}” debut?'),list(map(order,choices)),pair(order(seq),both(' → '.join(str(Y[x]) for x in seq))),3)
 for j in range(2):
  four=peers[16+4*j:20+4*j];dist=[abs(Y[u]-y) for u in four]
  target=(min,max)[j](dist)
  if dist.count(target)!=1:continue
  a=four[dist.index(target)]
  label=[('yakın','closest to'),('uzak','furthest from')][j]
  emit('distance',(f'Çıkış yılı “{tr}” ile karşılaştırıldığında en {label[0]} olan yapım hangisi?',f'Which debut year is {label[1]} that of “{en}”?'),[T[a]]+[T[x] for x in four if x!=a],pair(timeline(t),timeline(a)),3)
def cast_questions():
 actors=staff('cast');roles=list(C[k].items());rng.shuffle(roles)
 voice=k.startswith(('ani_','crt_'))
 for j,(actor,character) in enumerate(roles[:18]):
  alt=[a for a in actors if a!=actor and C[k].get(a)!=character]
  opt=pick(alt,3)
  if len(opt)<3:opt=wrong('cast')
  why=line(k,both(actor+' — '+character))
  if j%2==0 or len(roles)<4:
   emit('actor',(f'“{tr}” · {character} rolü hangi oyuncuya ait?',f'Who plays {character} in “{en}”?'),list(map(both,[actor]+opt)),why)
  else:
   emit('character',(f'“{tr}” · {actor} hangi karaktere hayat verdi?',f'Which character does {actor} play in “{en}”?'),[both(character)]+list(map(both,pick([b for a,b in roles if a!=actor],3))),why)
  if len(roles)>=4 and j<8:
   other=pick([r for r in roles if r[0]!=actor],3)
   xx=[actor]+[r[0] for r in other];yy=[character]+[r[1] for r in other]
   if j%2==0:
    emit('duo',(f'“{tr}” · {character} ve {yy[1]} rollerini sırasıyla kimler üstleniyor?',f'Who plays {character} and {yy[1]} respectively in “{en}”?'),combo((both(actor),both(xx[2])),(both(xx[1]),both(xx[3]))),pair(why,both(xx[1]+' — '+yy[1])),3)
   else:
    emit('duo',(f'“{tr}” · {actor} ve {xx[1]} sırasıyla hangi rollerde?',f'Which roles do {actor} and {xx[1]} play respectively in “{en}”?'),combo((both(character),both(yy[2])),(both(yy[1]),both(yy[3]))),pair(why,both(xx[1]+' — '+yy[1])),3)
 for j,n in enumerate(actors[:9]):
  if j==0:
   emit('cast',(f'“{tr}” kadrosunda bu isimlerden hangisi yer alıyor?',f'Which of these performers is in the cast of “{en}”?'),list(map(both,[n]+wrong('cast'))),labelled(k,'cast',n),1)
  elif len(actors)>1:
   other=actors[j-1]
   emit('cast',(f'“{tr}” kadrosunda {other} ile birlikte kim var?',f'Who joins {other} in the cast of “{en}”?'),list(map(both,[n]+wrong('cast'))),line(k,both(other+' · '+n)),2)
 if len(actors)>1:
  x,y=actors[:2];w=wrong('cast')
  emit('castpair',(f'Hangi ikili “{tr}” kadrosunda birlikte yer alıyor?',f'Which pair are both in the cast of “{en}”?'),combo((both(x),both(w[0])),(both(y),both(w[1]))),line(k,both(x+' · '+y)))
def crew_questions():
 fields=[r for r in P[k] if r!='cast' and len(pool[r])>6]
 for r in fields:
  lab=rolelabel(r);n=staff(r)[0];why=labelled(k,r,n)
  if r!=aliases[credits[k][0]]:
   emit('crew',(f'“{tr}” · {lab[0]} bilgisini hangi seçenek tamamlar?',f'Which name belongs under “{lab[1]}” in the credits for “{en}”?'),list(map(both,[n]+wrong(r))),why)
  if r in orgs:continue
  others=[m for m in fields+['cast'] if m!=r and m not in orgs and n not in staff(m) and m not in ('story','executive','theme','develop','source')]
  if len(others)>=3 and r not in ('story','executive','theme','develop','source'):
   emit('job',(f'“{tr}” yapımında {n} hangi görevle anılır?',f'What is {n} credited for in “{en}”?'),list(map(rolelabel,[r]+pick(others,3))),why)
 for i,r in enumerate(fields):
  u=fields[(i+1)%len(fields)]
  if r==u or set(staff(r)) & set(staff(u)):continue
  x,y=multichoice(k,r),multichoice(k,u)
  emit('staffpair',(f'“{tr}” · Sırasıyla {rolelabel(r)[0].lower()} ve {rolelabel(u)[0].lower()} bilgileri hangi şıkta doğru?',f'Which pair gives the {rolelabel(r)[1].lower()} and {rolelabel(u)[1].lower()} credits for “{en}”, in that order?'),combo(x,y),pair(labelled(k,r,x[0][0]),labelled(k,u,y[0][0])),3)
def double_bill(peers):
 fields=[r for r in P[k] if len(pool[r])>6]
 for j,u in enumerate(peers[:88]):
  v,w=T[u]; kind=j%8
  other=[r for r in P[u] if len(pool[r])>6]
  if not fields or not other or len(pool['cast'])<=len(P[u]['cast']):continue
  r=fields[(j//8+kind)%len(fields)];b=rng.choice(other)
  x,y=multichoice(k,r),multichoice(u,b)
  if x[0]==y[0]:continue
  a1,a2=rolelabel(r);b1,b2=rolelabel(b)
  label=(f'{tr} ({a1}) · {v} ({b1})',f'{en} ({a2}) · {w} ({b2})')
  why=pair(labelled(k,r,x[0][0]),labelled(u,b,y[0][0]))
  if kind==0:
   emit('credits2',pair(label,('İki boşluğu sırayla hangi ikili doldurur?', 'Which pair fits in this order?'),' — '),combo(x,y),why,3)
  if kind==1:
   emit('match',(f'“{tr}” için {a1.lower()} bilgisi ile “{v}” yapımının çıkış yılı hangi şıkta birlikte doğru?',f'Which pair matches the {a2.lower()} credit for “{en}” and the debut year of “{w}”?'),combo(x,year_options(Y[u])[:2]),pair(labelled(k,r,x[0][0]),timeline(u)),3)
  if kind==2:
   q1=scene(k)[j//8%2];q2=rng.choice(scene(u))
   st,ax,bx=quizpart(q1);st2,ay,by=quizpart(q2)
   stem=pair(prefix(k,st),prefix(u,st2),' / ')
   emit('scenes2',stem,combo((ax,bx),(ay,by)),pair(line(k,ax),line(u,ay)),4)
  if kind==3:
   if Y[u]==Y[k]:continue
   first,second=sorted([k,u],key=Y.get)
   f,g=multichoice(first,'cast'),multichoice(second,'cast')
   if f[0][0] in P[second]['cast'] or g[0][0] in P[first]['cast']:continue
   emit('castorder',(f'“{tr}” ve “{v}” için önce eski, sonra yeni yapımın kadrosundan birer kişi seç. Hangi sıra doğru?',f'“{en}” and “{w}” — which pair lists a cast member of the earlier title first and the later one second?'),combo(f,g),pair(pair(timeline(first),f[0]),pair(timeline(second),g[0])),4)
  if kind==4:
   if not (ROOT/S[u]['coverAsset']).exists():continue
   emit('poster',(f'“{tr}” ve görseldeki yapımın çıkış yılları sırasıyla hangileri?',f'What are the debut years of “{en}” and the pictured title, respectively?'),combo(year_options(Y[k])[:2],year_options(Y[u])[:2]),pair(timeline(k),timeline(u)),3,S[u]['coverAsset'])
  if kind==5:
   q=rng.choice(scene(u));st,a,z=quizpart(q)
   emit('scenecrew',pair((f'“{tr}” · {a1} kim?',f'“{en}” · Which {a2.lower()} credit?'),prefix(u,st),' / '),combo(x,(a,z)),pair(labelled(k,r,x[0][0]),line(u,a)),3)
  if kind==6:
   q=scene(k)[j//8%2];st,a,z=quizpart(q)
   emit('sceneyear',pair(prefix(k,st),(f'“{v}” hangi yıl çıktı?',f'When did “{w}” debut?'),' / '),combo((a,z),year_options(Y[u])[:2]),pair(line(k,a),timeline(u)),3)
  if kind==7:
   if not (ROOT/S[u]['coverAsset']).exists():continue
   if x[0][0] in P[u]['cast']:continue
   y=multichoice(u,'cast')
   emit('postercast',(f'“{tr}” için {a1.lower()} ve görseldeki yapımın kadrosundan bir isim sırasıyla hangileri?',f'Which pair gives the {a2.lower()} credit for “{en}” followed by a cast member of the pictured title?'),combo(x,y),pair(labelled(k,r,x[0][0]),line(u,y[0])),4,S[u]['coverAsset'])
def connections(peers):
 for r,names in P[k].items():
  for n in names:
   same=[u for u in peers if n in P[u].get(r,[])]
   if not same:continue
   choices=[u for u in peers if r in P[u] and n not in P[u][r] and n not in C[u]]
   if len(choices)<3:continue
   a=same[0];lab=rolelabel(r)
   emit('link',(f'“{tr}” · {lab[0]} olarak adı geçen {n}, hangi yapımda da aynı görevi üstlendi?',f'Which other production also credits {n} for {lab[1].lower()}, as in “{en}”?'),[T[x] for x in [a]+choices[:3]],pair(labelled(k,r,n),T[a]),3)
   emit('common',(f'“{tr}” ve “{T[a][0]}” için ortak {lab[0].lower()} bilgisi hangisi?',f'Which {lab[1].lower()} credit do “{en}” and “{T[a][1]}” share?'),[both(n)]+list(map(both,wrong(r))),pair(pair(T[k],T[a]),both(n)),3)
for k,s in S.items():
 need=60-len(base[k])
 if need<=0:continue
 tr,en=T[k];rng=random.Random('catalog-60-v1:'+k)
 used=[{norm(bi(q['text'])[i]) for q in base[k]} for i in [0,1]]
 people=set(n for l in P[k].values() for n in l)
 excluded={norm(n) for n in people}
 neg={r:[a for a in pool[r] if norm(a) not in excluded] for r in P[k]}
 drafts=defaultdict(list)
 peers=[u for u in S if u!=k and all(norm(T[k][i])!=norm(T[u][i]) for i in (0,1))]
 rng.shuffle(peers)
 peers.sort(key=lambda u:(S[u]['categoryId']!=s['categoryId'],not set(s['genres']).intersection(S[u]['genres'])))
 cast_questions();crew_questions();connections(peers);chronology(k,peers);double_bill(peers)
 for l in drafts.values():rng.shuffle(l)
 chosen=[]
 def take(kind):
  if drafts[kind] and len(chosen)<need:chosen.append((kind,drafts[kind].pop()))
 for name,limit in [('year',1),('runtime',1),('actor',8),('character',8),('crew',10),('job',6),('cast',3),('link',4),('common',2),('duo',4),('castpair',1),('same',1),('era',2),('order',1),('staffpair',4),('gap',1),('distance',1)]:
  for _ in range(limit):take(name)
 while len(chosen)<need:
  before=len(chosen)
  for name in list(drafts):take(name)
  if before==len(chosen):raise ValueError((k,need,len(chosen)))
 rng.shuffle(chosen)
 shift=rng.randrange(4);slots=[(i+shift)%4 for i in range(need)];rng.shuffle(slots)
 for j,(kind,(stem,opts,why,diff,img)) in enumerate(chosen):
  idx=slots[j];correct=opts[0];opts=opts[1:];rng.shuffle(opts);opts.insert(idx,correct)
  uid='bank_'+kind+'_'+k+'_'+hashlib.sha256(stem[0].encode()).hexdigest()[:12]
  assert uid not in A
  A[uid]=idx;stats[kind]+=1
  q=dict(id=uid,showId=k,categoryId=s['categoryId'],allCategoryKeys=s['allCategoryKeys'],difficulty=diff,questionType='visual_clue' if img else 'text',text=loc(stem),options=list(map(loc,opts)),explanation=loc(why))
  if img:q['imageAsset']=img
  new.append(q)
  review.append([k,kind,stem[0],*[a[0] for a in opts],'ABCD'[idx],why[0]])
pack['questions'].extend(new)
pack['question_secrets']=[dict(questionId=k,correctIndex=i) for k,i in A.items()]
counts=Counter(q['showId'] for q in pack['questions'])
assert len(counts)==476 and min(counts.values())>=60 and len(A)==len(pack['questions'])
print(len(new),len(A),Counter(counts.values()),stats)
with (OUT/'new_questions.csv').open('w',encoding='utf-8-sig',newline='') as f:csv.writer(f,delimiter=';').writerows([['Yapım','Tür','Soru','A','B','C','D','Cevap','Açıklama']]+review)
save(OUT/'expanded.json',pack)
