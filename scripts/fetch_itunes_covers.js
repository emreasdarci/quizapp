const fs = require("fs");
const path = require("path");

const packPath = path.resolve(__dirname, "../assets/data/quiz_pack.json");
const rawDir = path.resolve(__dirname, "_raw_posters");
fs.mkdirSync(rawDir, { recursive: true });

const pack = JSON.parse(fs.readFileSync(packPath, "utf-8"));
const UA = "DiziFilmQuizPrototype/1.0";

async function fetchJson(url) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 7000);
  try {
    const res = await fetch(url, { headers: { "User-Agent": UA }, signal: ctrl.signal });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  } finally {
    clearTimeout(t);
  }
}

async function downloadImage(url, outPath) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 10000);
  try {
    const res = await fetch(url, { headers: { "User-Agent": UA }, signal: ctrl.signal });
    if (!res.ok) return false;
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 4000) return false;
    fs.writeFileSync(outPath, buf);
    return true;
  } catch {
    return false;
  } finally {
    clearTimeout(t);
  }
}

async function findItunesArtwork(show) {
  const enClean = show.title.en.replace(/\s*\([^)]*\)\s*/g, "").trim();
  const trClean = show.title.tr.replace(/\s*\([^)]*\)\s*/g, "").trim();
  const media = show.type === "movie" ? "movie" : "tvShow";

  const queries = [
    `https://itunes.apple.com/search?term=${encodeURIComponent(enClean)}&media=${media}&limit=1`,
    `https://itunes.apple.com/search?term=${encodeURIComponent(trClean)}&media=${media}&country=TR&limit=1`,
    `https://itunes.apple.com/search?term=${encodeURIComponent(trClean)}&country=TR&limit=1`,
  ];

  for (const q of queries) {
    const data = await fetchJson(q);
    const art = data?.results?.[0]?.artworkUrl100;
    if (art) {
      return art.replace("100x100bb", "600x600bb");
    }
  }
  return null;
}

async function run() {
  const missing = pack.shows.filter((s) => {
    const p = path.join(rawDir, `${s.id}.img`);
    return !fs.existsSync(p) || fs.statSync(p).size <= 4000;
  });

  console.log(`iTunes fallback pass for ${missing.length} remaining titles...`);
  let ok = 0;
  let failed = 0;
  let cursor = 0;

  async function worker() {
    while (cursor < missing.length) {
      const idx = cursor++;
      const show = missing[idx];
      const outPath = path.join(rawDir, `${show.id}.img`);
      const url = await findItunesArtwork(show);
      if (url && (await downloadImage(url, outPath))) {
        ok++;
      } else {
        failed++;
      }
      if ((ok + failed) % 50 === 0) {
        console.log(`iTunes progress: ${ok + failed}/${missing.length} (downloaded=${ok}, fallback=${failed})`);
      }
    }
  }

  await Promise.all(Array.from({ length: 10 }, () => worker()));
  console.log(`iTunes pass done: downloaded=${ok}, fallback=${failed}`);
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
