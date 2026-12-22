from pathlib import Path
import json,sys,re,requests,concurrent.futures,time,urllib.parse
root=Path(__file__).resolve().parents[1]
out=root/'output/question_qa'
sys.path.insert(0,str(out/'tools'))
from lxml import html,etree
cache=out/'facts'
cache.mkdir(exist_ok=True)
def load(f):return json.loads(f.read_text(encoding='utf8'))
shows={s['id']:s for s in load(root/'assets/data/quiz_pack.json')['shows']}
urls={k:[v[2]] for k,v in load(root/'scripts/sahne_credits.json').items()}
for f in (root/'scripts').glob('sahne_*.json'):
 if 'credits' not in f.name:
  for r in load(f):urls[r[0]].append(r[8])
def clean(x):return ' '.join(x.text_content().split())
def get(sid):
 dest=cache/(sid+'.json')
 if dest.exists():return
 s=shows[sid]
 tr=sid.startswith(('tr_','trs_','trm_'))
 lang='tr' if tr else 'en'
 name=s['title'][lang].split(' (')[0].replace(' ','_')
 base='https://'+lang+'.wikipedia.org/wiki/'+name
 suffix='_(dizi)' if tr and s['type']=='series' else '_(film)' if s['type']=='movie' else '_(TV_series)'
 candidates=[u.split('#')[0] for u in urls[sid] if re.match(r'https://(tr|en).wikipedia.org/wiki/',u)][:1]+[base,base+suffix]
 for url in dict.fromkeys(candidates):
  try:
   time.sleep(.35)
   r=requests.get(url,timeout=9,headers={'User-Agent':'QuizCatalog/1.0 (educational film trivia; metadata only)'})
   if r.status_code!=200:continue
   doc=html.fromstring(r.content.decode('utf8'))
   etree.strip_elements(doc,'sup','style','script',with_tail=False)
   tables=doc.xpath('//table[contains(@class,"infobox") or contains(@class,"bilgi kutusu")]')
   if not tables:continue
   rows=[]
   for row in tables[0].xpath('.//tr'):
    th=row.xpath('./th');td=row.xpath('./td')
    if not th or not td:continue
    cell=td[0]
    for br in cell.xpath('.//br'):br.tail='|'+(br.tail or '')
    values=[clean(li) for li in cell.xpath('.//li')] or clean(cell).split('|')
    rows.append([clean(th[0]),values,[clean(a) for a in cell.xpath('.//a') if clean(a)]])
   if len(rows)<3:continue
   cast=[]
   for item in doc.xpath('//li[not(ancestor::table)]'):
    txt=clean(item)
    if len(txt)<260 and re.search(r' as | – | - ',txt):cast.append(txt)
   pairs=[]
   for table in doc.xpath('//table[contains(@class,"wikitable")]'):
    heads=[clean(c) for c in table.xpath('.//tr[1]/th')][:6]
    if re.search('actor|cast|oyuncu|karakter|character',str(heads),re.I):
     pairs.append([heads,[[clean(c)[:75] for c in row.xpath('./td|./th')[:4]] for row in table.xpath('.//tr')[1:80]]])
   data=dict(url=r.url,title=doc.findtext('.//title'),rows=rows,cast=cast[:90],pairs=pairs[:3])
   dest.write_text(json.dumps(data,ensure_ascii=False),encoding='utf8')
   return
  except Exception:continue
 print(sid,flush=True)
with concurrent.futures.ThreadPoolExecutor(5) as pool:list(pool.map(get,shows))
