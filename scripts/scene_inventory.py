"""Index shipped questions and source banks, including unpublished drafts."""
import csv
import json
import re
import subprocess
from pathlib import Path
from collections import Counter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'output/scene_round'
OUT.mkdir(parents=True, exist_ok=True)


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def inventory(pack):
    rows = []
    answers = {r['questionId']: r['correctIndex'] for r in pack['question_secrets']}
    for q in pack["questions"]:
        if q['id'].startswith('scene01_'):
            continue
        rows.append(('quiz_pack', q['showId'], q['text']['tr'], q['text']['en'],
                     [o['tr'] for o in q['options']], [o['en'] for o in q['options']], answers[q['id']]))
    for folder in ('assets/data/deep_questions', 'scripts/gemini_factory/swarm_out'):
        for path in sorted((ROOT / folder).glob('*.json')):
            for q in read(path):
                rows.append((folder, q['showId'], q['question_tr'], q['question_en'],
                             q['options_tr'], q['options_en'], q['correctIndex']))
    spec = read(ROOT / 'scripts/swarm_critic_specs.json')
    for q in spec['visualClues'] + spec['deepTrivia']:
        rows.append(('critic', q['showId'], q['textTr'], q['textEn'],
                     q['optionsTr'], q['optionsEn'], q['correctIndex']))
    for path in sorted((ROOT / 'scripts').glob('questions_*.js')):
        bank = subprocess.check_output(['node', '-e', 'process.stdout.write(JSON.stringify(require(process.argv[1])))', str(path)])
        for q in json.loads(bank):
            rows.append((path.stem, q['showId'], q['tr'], q['en'], q['optsTr'], q['optsEn'], q['ans']))
    return rows


def pattern(text):
    return next((k for k, regex in [('replik',r'replik|söz[üu]|derken|haykır'), ('yıl',r'hangi yıl|kaç yılında'),
                 ('kişi',r'kimdir|hangi karakter|kim |kim\?'), ('yer',r'nerede|hangi şehir|hangi mek'),
                 ('nesne',r'eşya|nesne|ne ile'), ('seçim',r'hangi'),('neden',r'neden|niçin')]
                 if re.search(regex,text.lower())), 'diğer')


if __name__ == '__main__':
    data = read(ROOT / 'assets/data/quiz_pack.json')
    rows = inventory(data)
    with (OUT / 'onceki_sorular.csv').open('w', encoding='utf-8-sig', newline='') as handle:
        out = csv.writer(handle)
        out.writerow(['Kaynak','Yapım','Kalıp','Soru TR','Yanıt TR','Şıklar TR','Soru EN','Yanıt EN','Şıklar EN'])
        for source, sid, tr, en, a, b, i in rows:
            out.writerow([source,sid,pattern(tr),tr,a[i],' | '.join(a),en,b[i],' | '.join(b)])
    print(Counter(r[0] for r in rows),Counter(pattern(r[2]) for r in rows if r[0]=='quiz_pack'))
