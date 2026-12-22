"""Bundle the exact Flutter JPEGs for offline review and verify APK integrity."""
from base64 import b64encode
from hashlib import sha256
from html import escape
import json
from pathlib import Path
import sys
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
data = root / 'assets/data'
output = root / 'output/artwork'
avatars = json.loads((data / 'avatars.json').read_text(encoding='utf8'))
categories = json.loads((data / 'quiz_pack.json').read_text(encoding='utf8'))['categories']
items = [(c['coverAsset'], c['name']['tr'], 'Koleksiyon') for c in categories if c['kind'] == 'collection']
assert len(items) == 9 and len(avatars) == 100
items.extend((a['assetPath'], a['name'], a['show']) for a in avatars)
assert len({item[0] for item in items}) == len(items)
hashes = {}
cards = []
for path, name, caption in items:
    content = (root / path).read_bytes()
    assert content.startswith(b'\xff\xd8') and content.endswith(b'\xff\xd9')
    assert content == (output / 'export' / Path(path).name).read_bytes()
    hashes[path] = sha256(content).hexdigest()
    if len(cards) == 9:
        cards.append('</section><h2>Karakterler</h2><section class="avatars">')
    encoded = b64encode(content).decode()
    cards.append(f'<button><img alt="" loading="lazy" src="data:image/jpeg;base64,{encoded}"><b>{escape(name)}</b><span>{escape(caption)}</span></button>')
assert len(set(hashes.values())) == len(items)
(output / 'sha256.json').write_text(json.dumps(hashes, indent=2))
if len(sys.argv) > 1:
    with ZipFile(sys.argv[1]) as apk:
        for path, digest in hashes.items():
            assert sha256(apk.read('assets/flutter_assets/' + path)).hexdigest() == digest, path
    print('Verified all 109 bundled images.')
page = """<!doctype html><html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Koleksiyonlar ve portreler</title><style>
body{background:#151412;color:#fcebd4;font:16px system-ui;margin:4vw auto;padding:0 4vw;max-width:1050px}
h2{font:36px Georgia}section{display:grid;gap:20px 12px;grid-template-columns:repeat(3,1fr)}
.avatars{grid-template-columns:repeat(auto-fit,minmax(126px,1fr))}
img{width:100%;aspect-ratio:1;border-radius:12px;display:block;margin-bottom:9px}
.avatars img{border-radius:50%}button{background:none;cursor:pointer;padding:0;color:inherit;font:inherit;border:0;min-width:0;align-self:start}
span{display:block;color:#e3b681;font-size:.8em;margin-top:4px}dialog{background:#28231f;border:0;color:inherit;border-radius:16px;width:min(80vw,60vh);text-align:center}dialog::backdrop{background:#000d}
input{position:sticky;top:8px;padding:14px;border-radius:12px;border:1px solid #786148;background:#28231f;color:inherit;width:100%;font:inherit;box-sizing:border-box}
@media(max-width:540px){section{grid-template-columns:1fr 1fr}}
</style><input type=search placeholder="Karakter, yapım veya koleksiyon ara" aria-label="Ara">
<h2>Koleksiyonlar</h2><section>""" + ''.join(cards) + """</section>
<dialog><img alt=""><b></b><span></span><button>Kapat</button></dialog>
<script>
const preview=document.querySelector('dialog'), buttons=document.querySelectorAll('section button');
for(const card of buttons)card.onclick=()=>{
preview.querySelector('img').src=card.firstChild.src;
for(const tag of ['b','span'])preview.querySelector(tag).textContent=card.querySelector(tag).textContent;
preview.showModal()};
preview.onclick=()=>preview.close();
const norm=x=>x.toLocaleLowerCase('tr').normalize('NFD').replace(/[\\u0300-\\u036f]/g,'').replaceAll('ı','i');
document.querySelector('input').oninput=e=>{for(const b of buttons)b.hidden=!norm(b.textContent).includes(norm(e.target.value.trim()))};
</script></html>"""
(output / 'index.html').write_text(page, encoding='utf8')
print(len(hashes), 'unique assets')
