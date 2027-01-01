/**
 * Publishes `assets/data/quiz_pack.json` (gzipped) + cover images to Supabase
 * Storage (`quiz-content`) and inserts/updates the latest manifest row in
 * `public.quiz_content_releases` so all existing Android/iOS users receive new
 * shows and questions automatically Over-The-Air WITHOUT an app store update.
 *
 * Usage:
 *   node scripts/publish_quiz_pack.mjs [--version N] [--notes-tr "..."] [--notes-en "..."] [--upload-all-covers]
 *
 * Uses Supabase CLI / service role key from:
 *   - env SUPABASE_SECRET_KEY (or SUPABASE_SERVICE_ROLE_KEY), OR
 *   - Windows DPAPI credential in %LOCALAPPDATA%\QuiZapp\Supabase\server.dpapi
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';

const SUPABASE_URL = process.env.SUPABASE_URL || 'https://oeudnurtkhxxjivmmowj.supabase.co';
const BUCKET = 'quiz-content';
const PACK_PATH = path.resolve('assets/data/quiz_pack.json');
const COVERS_DIR = path.resolve('assets/images/covers');

function parseArgs() {
  const args = process.argv.slice(2);
  const out = { version: null, notesTr: '', notesEn: '', uploadAllCovers: false, coversOnly: [] };
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--version') out.version = parseInt(args[++i], 10);
    else if (args[i] === '--notes-tr') out.notesTr = args[++i] || '';
    else if (args[i] === '--notes-en') out.notesEn = args[++i] || '';
    else if (args[i] === '--upload-all-covers') out.uploadAllCovers = true;
    else if (args[i] === '--covers') out.coversOnly = (args[++i] || '').split(',').filter(Boolean);
  }
  return out;
}

function resolveSecretKey() {
  if (process.env.SUPABASE_SECRET_KEY) return process.env.SUPABASE_SECRET_KEY.trim();
  if (process.env.SUPABASE_SERVICE_ROLE_KEY) return process.env.SUPABASE_SERVICE_ROLE_KEY.trim();
  // Try Windows DPAPI store documented in supabase/README.md
  if (process.platform === 'win32') {
    const dpapi = path.join(process.env.LOCALAPPDATA || '', 'QuiZapp', 'Supabase', 'server.dpapi');
    if (fs.existsSync(dpapi)) {
      const ps = `
        $s = Get-Content -LiteralPath '${dpapi.replace(/'/g, "''")}' | ConvertTo-SecureString;
        ([pscredential]::new('relay', $s)).GetNetworkCredential().Password
      `;
      try {
        const raw = execFileSync('powershell', ['-NoProfile', '-Command', ps], { encoding: 'utf8' }).trim();
        if (raw) {
          try {
            const obj = JSON.parse(raw);
            const k = obj.SUPABASE_SECRET_KEY || obj.service_role || obj.secret || obj.key;
            if (k) return String(k).trim();
          } catch {
            if (raw.startsWith('sb_secret_') || raw.startsWith('eyJ')) return raw;
          }
        }
      } catch {
        // Fall through to Supabase CLI lookup
      }
    }
  }
  // Fallback: query Supabase CLI api-keys if logged in
  const raw = execFileSync('cmd', ['/c', 'npx --yes supabase projects api-keys --project-ref oeudnurtkhxxjivmmowj --output json'], { encoding: 'utf8' });
  const keys = JSON.parse(raw);
  const found = keys.find((k) => k.name === 'service_role' || (k.api_key && k.api_key.startsWith('sb_secret_')));
  if (found?.api_key) return found.api_key.trim();
  throw new Error('Could not resolve Supabase secret/service_role key. Set SUPABASE_SECRET_KEY.');
}

async function uploadObject(secretKey, objectPath, buffer, contentType) {
  const url = `${SUPABASE_URL}/storage/v1/object/${BUCKET}/${objectPath}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      apikey: secretKey,
      Authorization: `Bearer ${secretKey}`,
      'Content-Type': contentType,
      'x-upsert': 'true',
      'cache-control': '31536000',
    },
    body: buffer,
  });
  if (!res.ok) {
    const body = await res.text();
    throw new Error(`Upload failed (${res.status}) for ${objectPath}: ${body}`);
  }
}

async function main() {
  const opts = parseArgs();
  const secretKey = resolveSecretKey();
  const rawJson = fs.readFileSync(PACK_PATH, 'utf8');
  const pack = JSON.parse(rawJson);

  if (!Array.isArray(pack.shows) || !Array.isArray(pack.questions) || !Array.isArray(pack.question_secrets)) {
    throw new Error('quiz_pack.json is malformed.');
  }

  // Determine next version from Supabase if not explicitly passed
  let version = opts.version;
  if (!version) {
    const qRes = await fetch(
      `${SUPABASE_URL}/rest/v1/quiz_content_releases?select=version&order=version.desc&limit=1`,
      { headers: { apikey: secretKey, Authorization: `Bearer ${secretKey}` } }
    );
    const rows = qRes.ok ? await qRes.json() : [];
    const latest = rows.length ? Number(rows[0].version) : 1;
    version = Math.max(latest + 1, Number(pack.packVersion || 1) + 1);
  }

  pack.packVersion = version;
  const finalJson = JSON.stringify(pack);
  fs.writeFileSync(PACK_PATH, finalJson, 'utf8');

  const gz = zlib.gzipSync(Buffer.from(finalJson, 'utf8'), { level: 9 });
  const sha256 = crypto.createHash('sha256').update(gz).digest('hex');
  const packObjectPath = `packs/quiz_pack_v${version}.json.gz`;

  console.log(
    `Publishing v${version}: ${pack.shows.length} shows, ${pack.questions.length} questions, ${(gz.length / 1024 / 1024).toFixed(2)} MB gz (sha256=${sha256.slice(0, 12)}...)`
  );

  await uploadObject(secretKey, packObjectPath, gz, 'application/gzip');
  console.log(`Uploaded ${packObjectPath}`);

  // Upload covers
  const coverFiles = opts.uploadAllCovers
    ? fs.readdirSync(COVERS_DIR).filter((f) => /\.(jpg|jpeg|png|webp)$/i.test(f))
    : opts.coversOnly.length > 0
      ? opts.coversOnly
      : fs.readdirSync(COVERS_DIR).filter((f) => /^(mobland|trs_055|nf_|hbo_)/.test(f));

  for (const file of coverFiles) {
    const full = path.join(COVERS_DIR, file);
    if (!fs.existsSync(full)) continue;
    const ext = path.extname(file).toLowerCase();
    const mime = ext === '.png' ? 'image/png' : ext === '.webp' ? 'image/webp' : 'image/jpeg';
    await uploadObject(secretKey, `covers/${file}`, fs.readFileSync(full), mime);
  }
  console.log(`Uploaded ${coverFiles.length} cover(s) to ${BUCKET}/covers/`);

  // Upsert release row
  const row = {
    version,
    pack_path: packObjectPath,
    covers_prefix: 'covers',
    sha256,
    show_count: pack.shows.length,
    question_count: pack.questions.length,
    notes_tr: opts.notesTr || `Soru paketi v${version} (${pack.shows.length} yapım, ${pack.questions.length} soru)`,
    notes_en: opts.notesEn || `Question pack v${version} (${pack.shows.length} titles, ${pack.questions.length} questions)`,
    published: true,
  };

  const rRes = await fetch(`${SUPABASE_URL}/rest/v1/quiz_content_releases`, {
    method: 'POST',
    headers: {
      apikey: secretKey,
      Authorization: `Bearer ${secretKey}`,
      'Content-Type': 'application/json',
      Prefer: 'resolution=merge-duplicates,return=representation',
    },
    body: JSON.stringify(row),
  });
  if (!rRes.ok) {
    throw new Error(`Release row publish failed (${rRes.status}): ${await rRes.text()}`);
  }
  const saved = await rRes.json();
  console.log('Published release:', JSON.stringify(saved, null, 2));
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
