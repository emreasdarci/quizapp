from pathlib import Path
import json,csv,collections,html,urllib.parse
d=Path('output/question_qa')
read=lambda p:json.loads(p.read_text(encoding='utf8'))
p=read(d/'expanded.json');old=read(d/'quiz_pack.json')
assert p['questions'][:5219]==old['questions'] and p['question_secrets'][:5219]==old['question_secrets']
answers={a['questionId']:a['correctIndex'] for a in p['question_secrets']}
assert set(answers)=={q['id'] for q in p['questions']} and len(answers)==len(p['questions'])==28596
titles={q['id']:q['title']['tr'] for q in p['shows']}
counts=collections.Counter();seen=set()
for q in p['questions']:
 sid=q['showId'];counts[sid]+=1
 assert sid in titles and answers[q['id']] in range(4) and q['categoryId'] in q['allCategoryKeys']
 for lang in ['tr','en']:
  assert len(set(o[lang].casefold().strip() for o in q['options']))==4
  key=(sid,lang,q['text'][lang].casefold().strip())
  assert key not in seen,key
  seen.add(key)
 if q.get('imageAsset'):assert Path(q['imageAsset']).is_file()
assert min(counts.values())==60 and len(counts)==476
with (d/'sayilar.csv').open('w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f,delimiter=';');w.writerow(['Yapım','Önce','Sonra'])
 prev=collections.Counter(q['showId'] for q in old['questions'])
 for k,n in titles.items():w.writerow([n,prev[k],counts[k]])
refs=read(d/'sources.json')
lines=['<!doctype html><html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>QuiZapp · Soru kaynakları</title><style>body{max-width:800px;background:#111113;color:#eee;font:16px/1.5 system-ui;margin:auto;padding:22px}a{color:#fac252}li{margin:12px 0} h1{font-size:26px}</style><a href="./">QuiZapp</a><h1>Soru kaynakları</h1><p>Yapım yılları ve sahne soruları oyun kataloğundan alınmıştır. Oyuncu, rol ve ekip verileri soru ve seçeneklere dönüştürülmüştür. <a href="https://www.tvmaze.com/api">TVmaze</a> verileri ve bunlardan uyarlanan eşleşmeler <a href="https://creativecommons.org/licenses/by-sa/4.0/">CC BY-SA</a> kapsamında paylaşılır. Vikipedi katkıda bulunanlarına ait sayfalara aşağıdaki bağlantılardan erişebilirsiniz.</p><ul>']
for k,t in sorted(titles.items(),key=lambda z:z[1].casefold()):
 links=['<a href="'+html.escape(u,quote=True)+'">'+html.escape(urllib.parse.urlparse(u).netloc)+'</a>' for u in refs[k] if u.startswith('https://')]
 lines.append('<li>'+html.escape(t)+' · '+str(counts[k])+' soru<br>'+' · '.join(links)+'</li>')
Path('web/soru-kaynaklari.html').write_text('\n'.join(lines+['</ul></html>']),encoding='utf8')
print(len(counts),len(answers),min(counts.values()),sum('tvmaze' in str(r) for r in refs.values()))
target=Path('assets/data/quiz_pack.json')
assert read(target) in (old,p)
temp=target.with_suffix('.new')
temp.write_bytes((d/'expanded.json').read_bytes());temp.replace(target)
