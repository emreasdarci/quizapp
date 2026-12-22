from pathlib import Path
import requests,json,time,re
out=Path('output/question_qa/tv')
out.mkdir(exist_ok=True)
def get(url):
 time.sleep(.6)
 r=requests.get('https://api.tvmaze.com/'+url,timeout=6)
 if r.status_code==200:return r.json()
 if r.status_code==429:time.sleep(18)
 if r.status_code==403:raise SystemExit
shows=json.load(open('scripts/swarm_cover_audit.json',encoding='utf8'))['allCovers']
def norm(x):return re.sub(r'\W','',x.lower().replace('ı','i'))
for s in sorted(shows,key=lambda s:Path("output/question_qa/facts",s['id']+'.json').exists()):
 if s['type']!='series':continue
 dest=out/(s['id']+'.json')
 if dest.exists():continue
 try:
  d=get('lookup/shows?imdb='+s['verifiedImdbId'])
  if not d or not d['premiered'] or d['premiered'][:4]!=str(s['year'])[:4]:continue
  if not any(norm(d['name']) in norm(s[k]) or norm(s[k]) in norm(d['name']) for k in ['titleTr','titleEn','verifiedTitle']):continue
  cast=get('shows/'+str(d['id'])+'/cast')
  if not cast:continue
  pairs=[[c['person']['name'],c['character']['name']] for c in cast if not c['person']['name']==c['character']['name']]
  dest.write_text(json.dumps(dict(url=d['url'],pairs=pairs),ensure_ascii=False),encoding='utf8')
 except (ValueError,KeyError,TypeError,requests.RequestException):continue
