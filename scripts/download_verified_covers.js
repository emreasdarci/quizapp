const fs = require('fs');
const path = require('path');

const AUDIT_PATH = path.join(__dirname, 'swarm_cover_audit.json');
const OUT_DIR = path.join(__dirname, '_tmp_verified_posters');
const CONCURRENCY = 16;
const MAX_RETRIES = 3;

function isValidImageBuffer(buf) {
  if (!buf || buf.length < 1024) return false;
  // JPEG: FF D8 FF
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return true;
  // PNG: 89 50 4E 47
  if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47) return true;
  // GIF: 47 49 46 38
  if (buf[0] === 0x47 && buf[1] === 0x49 && buf[2] === 0x46 && buf[3] === 0x38) return true;
  return false;
}

async function fetchImage(url) {
  let lastErr;
  for (let attempt = 1; attempt <= MAX_RETRIES; attempt++) {
    try {
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 20000);
      const res = await fetch(url, {
        signal: controller.signal,
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          'Accept': 'image/jpeg,image/png,image/*;q=0.8,*/*;q=0.5',
        },
      });
      clearTimeout(timeout);
      if (!res.ok) {
        throw new Error(`HTTP ${res.status}`);
      }
      const arr = await res.arrayBuffer();
      const buf = Buffer.from(arr);
      if (!isValidImageBuffer(buf)) {
        throw new Error(`Invalid image format or too small (${buf.length} bytes, head=${buf.slice(0, 4).toString('hex')})`);
      }
      return buf;
    } catch (err) {
      lastErr = err;
      if (attempt < MAX_RETRIES) {
        await new Promise((r) => setTimeout(r, 400 * attempt));
      }
    }
  }
  throw lastErr;
}

async function main() {
  const audit = JSON.parse(fs.readFileSync(AUDIT_PATH, 'utf8'));
  const items = audit.allCovers;
  if (!Array.isArray(items) || items.length === 0) {
    throw new Error('No items in allCovers');
  }

  fs.mkdirSync(OUT_DIR, { recursive: true });

  let ok = 0;
  let failed = [];
  let idx = 0;

  async function worker() {
    while (idx < items.length) {
      const i = idx++;
      const item = items[i];
      const outPath = path.join(OUT_DIR, `${item.id}.img`);
      try {
        const buf = await fetchImage(item.verifiedPosterUrl);
        fs.writeFileSync(outPath, buf);
        ok++;
      } catch (err) {
        failed.push({ id: item.id, title: item.titleTr || item.titleEn, url: item.verifiedPosterUrl, error: err.message });
      }
      if ((ok + failed.length) % 50 === 0 || ok + failed.length === items.length) {
        console.log(`Progress: ${ok + failed.length}/${items.length} (ok=${ok}, failed=${failed.length})`);
      }
    }
  }

  const workers = [];
  for (let w = 0; w < CONCURRENCY; w++) workers.push(worker());
  await Promise.all(workers);

  console.log(`Done downloading: ok=${ok}, failed=${failed.length}`);
  if (failed.length > 0) {
    console.log('Failures:', JSON.stringify(failed, null, 2));
    process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
