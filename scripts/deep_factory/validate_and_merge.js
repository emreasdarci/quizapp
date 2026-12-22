const fs = require('fs');
const path = require('path');
const dir = __dirname;
const out = path.join(dir, '..', '..', 'assets', 'data', 'deep_questions');
const FIELDS = ['id','showId','scope','collections','genres','difficulty','questionType','question_tr','question_en','options_tr','options_en','correctIndex','explanation_tr','explanation_en','imageAsset','visualPrompt_en','audioAsset','audioType','maxDurationSec','audioProductionNote'];
const TARGETS = ['tr_005','show_001','crt_023','cat_nostalgic_cartoons'];
const QUOTA = {1:10,2:12,3:10,4:8};
const AUDIO_TYPES = ['character_voice','theme_jenerik','episode_score','sfx_clue'];
const BAD = ['hangi dizi','hangi film','hangi çizgi film','hangi cizgi film','which show','which series','which movie','which cartoon'];
const errs = [];
const err = (q, m) => errs.push(`${q && q.id}: ${m}`);
const filled = v => typeof v === 'string' && v.trim().length > 0;

let all = [];
for (const f of ['part_text.json','part_visual.json','part_audio.json']) {
  try { all = all.concat(JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'))); }
  catch (e) { errs.push(`${f}: ${e.message}`); }
}
const ids = new Set();
for (const q of all) {
  for (const k of FIELDS) if (!(k in q)) err(q, `missing field ${k}`);
  if (ids.has(q.id)) err(q, 'duplicate id'); ids.add(q.id);
  if (!TARGETS.includes(q.showId)) err(q, `bad showId ${q.showId}`);
  if (!Array.isArray(q.options_tr) || q.options_tr.length !== 4) err(q, 'options_tr != 4');
  if (!Array.isArray(q.options_en) || q.options_en.length !== 4) err(q, 'options_en != 4');
  if (![0,1,2,3].includes(q.correctIndex)) err(q, 'bad correctIndex');
  if (!filled(q.explanation_tr) || !filled(q.explanation_en)) err(q, 'empty explanation');
  else if (Array.isArray(q.options_tr) && [0,1,2,3].includes(q.correctIndex)) {
    // consistency: explanation should mention the correct option (tr or en)
    const norm = s => String(s).toLowerCase();
    const okTr = norm(q.explanation_tr).includes(norm(q.options_tr[q.correctIndex]));
    const okEn = norm(q.explanation_en).includes(norm(q.options_en[q.correctIndex]));
    if (!okTr && !okEn) err(q, 'WARN-consistency: explanation does not mention correct option');
  }
  if (Array.isArray(q.options_tr) && new Set(q.options_tr).size !== q.options_tr.length) err(q, 'duplicate options_tr');
  if (q.scope === 'single_show') {
    const t = norm2(q.question_tr) + ' | ' + norm2(q.question_en);
    for (const b of BAD) if (t.includes(b)) err(q, `forbidden pattern "${b}"`);
  }
  if (q.questionType === 'audio_clue') {
    if (typeof q.maxDurationSec !== 'number' || q.maxDurationSec > 4) err(q, 'maxDurationSec');
    if (!AUDIO_TYPES.includes(q.audioType)) err(q, 'audioType');
    if (!filled(q.audioAsset) || !filled(q.audioProductionNote)) err(q, 'audio asset/note');
  } else if (q.questionType === 'image_clue') {
    if (!filled(q.imageAsset) || !filled(q.visualPrompt_en)) err(q, 'image asset/prompt');
  } else if (q.questionType !== 'text') err(q, 'bad questionType');
}
function norm2(s) { return String(s || '').toLocaleLowerCase('tr').replace(/İ/g,'i'); }
const types = {};
for (const t of TARGETS) {
  const qs = all.filter(q => q.showId === t);
  if (qs.length !== 40) errs.push(`${t}: ${qs.length} questions (need 40)`);
  for (const d of [1,2,3,4]) {
    const n = qs.filter(q => q.difficulty === d).length;
    if (n !== QUOTA[d]) errs.push(`${t}: difficulty ${d} has ${n} (need ${QUOTA[d]})`);
  }
  types[t] = ['text','image_clue','audio_clue'].map(k => qs.filter(q => q.questionType === k).length).join('/');
}
if (all.length !== 160) errs.push(`total ${all.length} != 160`);
if (errs.length) { console.error('FAIL\n' + errs.join('\n')); process.exit(1); }
fs.mkdirSync(out, { recursive: true });
for (const t of TARGETS) fs.writeFileSync(path.join(out, t + '.json'), JSON.stringify(all.filter(q => q.showId === t), null, 2));
const ordered = TARGETS.flatMap(t => all.filter(q => q.showId === t));
fs.writeFileSync(path.join(out, 'batch1_seed.json'), JSON.stringify(ordered, null, 2));
console.log('OK 160 questions; text/image/audio per target:', types);
