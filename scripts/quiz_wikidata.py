"""Cache production facts for the quiz, keyed by verified IMDb titles."""
import json
import time
import sys
from pathlib import Path
import requests

root = Path(__file__).resolve().parents[1]
out = root / "output/question_qa/wikidata"
out.mkdir(exist_ok=True)
audit = json.loads((root / "scripts/swarm_cover_audit.json").read_text("utf8"))
ids = {x["verifiedImdbId"]: x["id"] for x in audit["allCovers"]
       if not x["categoryId"].startswith("turkish") and x.get("verifiedImdbId")}
ids.update(dict(zip("tt5753856 tt31510819 tt9619824 tt3496992 tt2709692 tt31806037 tt0241527 tt0304141 tt31938062 tt4406178 tt15239678 tt10466872 tt27403986 tt13406094 tt11198330 tt15435876 tt17490712 tt10802170".split(),
    ["show_101","mobland","nf_005","nf_006","nf_007","nf_010"]+[f"hbo_{i:03}" for i in range(1,13)])))
detail = "--detail" in sys.argv
if detail:
    out=out.parent/"details"
    out.mkdir(exist_ok=True)
properties = "915 840 2515 86 1040 344 162 58 57 1431 144 272 750 495 364 2554 2142 2130 166 1411 2408 674 175 136 921 793 180 527 361 179 462 155 156 1657 2555 170 161"
props = " ".join("wdt:P"+p for p in dict.fromkeys(properties.split()))
for start in range(0,len(ids),12):
    keys = [k for k in list(ids)[start:start+12] if not (path:=out/(ids[k]+".json")).exists()
            or json.loads(path.read_bytes())[0]["imdb"]!=k]
    if not keys:
        continue
    query = """
    SELECT DISTINCT ?imdb ?item ?itemLabel ?p ?v ?vLabel ?tr WHERE {
        VALUES ?imdb { %s }
        ?item wdt:P345 ?imdb .
        VALUES ?p { %s }
        ?item ?p ?v .
        OPTIONAL { ?v rdfs:label ?tr . FILTER (lang(?tr)="tr") }
        SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
    }""" % (" ".join(map(json.dumps, keys)),props)
    if detail:
        query = """
        SELECT DISTINCT ?imdb ?item ?itemLabel ?actorLabel ?name ?roleLabel WHERE {
          VALUES ?imdb { %s }
          ?item wdt:P345 ?imdb .
          { ?item p:P161 ?st . ?st ps:P161 ?actor .
            { ?st pq:P4633 ?name } UNION { ?st pq:P453 ?role }
          }
          SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
        }""" % " ".join(map(json.dumps, keys))
    resp = requests.get("https://query.wikidata.org/sparql",
        headers={"User-Agent":"DiziFilmQuiz/1.0 (educational trivia metadata research; Python requests)"},
        params={"query":query,"format":"json"},timeout=65)
    if not resp.ok:
        print(resp.status_code,resp.text[:200])
        break
    rows = [{k:v["value"] for k,v in r.items()} for r in resp.json()["results"]["bindings"]]
    for k in keys:
        records = [r for r in rows if r["imdb"]==k]
        if records:
            (out / (ids[k]+".json")).write_text(json.dumps(records,ensure_ascii=False),"utf8")
    print(start,len(rows),flush=True)
    time.sleep(2)
