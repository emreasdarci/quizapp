"""Pack unmodified Flutter preview frames in a standalone gallery."""
from pathlib import Path
from base64 import b64encode

out = Path(__file__).resolve().parents[1] / "output"
pages = [
    ("welcome", "Giriş"), ("explore", "Keşfet"), ("quiz", "Soru"),
    ("duel", "Düello"), ("rank", "Liderlik"), ("profile", "Profil"),
    ("light", "Açık tema"), ("collections", "Koleksiyonlar"), ("catalog", "Yapımlar"),
]
buttons = ""
frames = ""
for index, (name, label) in enumerate(pages):
    image = b64encode((out / (name + ".png")).read_bytes()).decode()
    buttons += f'<button data-id="{index}">{label}</button>'
    frames += f'<img alt="{label}" src="data:image/png;base64,{image}" hidden>'
html = """<!doctype html>
<html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>QuiZapp · Ekranlar</title>
<style>
*{box-sizing:border-box}body{background:#111113;color:#f4f4f7;font:15px system-ui;margin:0}
main{min-height:100dvh;display:flex;align-items:center;justify-content:center;gap:6vw;padding:18px}
nav{max-width:240px}h1{font:900 34px system-ui;margin:0}p{color:#b5b5c3;margin:8px 0 18px}
button{display:block;width:100%;margin:4px 0;text-align:left;color:inherit;border:0;border-radius:12px;font:inherit;font-weight:600;padding:10px 15px;cursor:pointer;background:#222228}
button[aria-current=true]{background:#f5a623;color:#111113}
img{max-height:90dvh;max-width:95vw;vertical-align:top;border-radius:24px;outline:1px solid #33333b}
figure{margin:0;touch-action:pan-y}footer{color:#b5b5c3;margin-top:10px;font-size:13px}
@media(max-width:700px){main{flex-direction:column;gap:12px;padding:12px}nav{max-width:96vw}h1,p{display:none}section{display:flex;gap:6px;overflow:auto}button{width:auto;white-space:nowrap}img{max-height:80dvh}footer{text-align:center}}
</style><main><nav><h1>QuiZapp</h1><p>Uygulama önizlemesi</p><section>BUTTONS</section><footer>Kaydır veya ok tuşlarını kullan</footer></nav>
<figure>FRAMES</figure></main>
<script>
const frames=document.querySelectorAll("img"),buttons=document.querySelectorAll("button");
let current=0,start=0;
function show(n){
current=(n+frames.length)%frames.length;
frames.forEach((img,i)=>{img.hidden=i!==current;buttons[i].setAttribute("aria-current",String(i===current))});
buttons[current].scrollIntoView({block:"nearest",inline:"nearest"});
}
buttons.forEach((b,i)=>b.onclick=()=>show(i));
onkeydown=e=>{if(e.key==="ArrowRight")show(current+1);if(e.key==="ArrowLeft")show(current-1)};
const page=document.querySelector("figure");
page.ontouchstart=e=>start=e.touches[0].clientX;
page.ontouchend=e=>{const dx=e.changedTouches[0].clientX-start;if(Math.abs(dx)>40)show(current-Math.sign(dx))};
show(0);
</script></html>"""
(out / "arayuz.html").write_text(html.replace("BUTTONS",buttons).replace("FRAMES",frames), encoding="utf8")
