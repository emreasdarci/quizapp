const fs = require("fs");
const path = require("path");

const packPath = path.resolve(__dirname, "../assets/data/quiz_pack.json");
const rawDir = path.resolve(__dirname, "_raw_posters");
fs.mkdirSync(rawDir, { recursive: true });

const pack = JSON.parse(fs.readFileSync(packPath, "utf-8"));
const UA = "DiziFilmQuizPrototype/1.0 (local dev test)";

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
    const ct = res.headers.get("content-type") || "";
    if (!ct.startsWith("image/")) return false;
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

async function findImageUrl(show) {
  const enClean = show.title.en.replace(/\s*\([^)]*\)\s*/g, "").trim();
  const trClean = show.title.tr.replace(/\s*\([^)]*\)\s*/g, "").trim();

  // 1) For TV series, try TVmaze first (fast, high-res official show posters)
  if (show.type === "series") {
    const tv = await fetchJson(`https://api.tvmaze.com/singlesearch/shows?q=${encodeURIComponent(enClean)}`);
    if (tv?.image?.medium) return tv.image.medium;
    if (tv?.image?.original) return tv.image.original;
  }

  // 2) Try Wikipedia REST summary (EN with film/TV hint, then plain EN, then TR)
  const candidates = [
    ["en", `${enClean} (${show.type === "movie" ? "film" : "TV series"})`],
    ["en", enClean],
    ["tr", trClean],
    ["tr", `${trClean} (${show.type === "movie" ? "film" : "dizi"})`],
  ];

  for (const [lang, title] of candidates) {
    const data = await fetchJson(
      `https://${lang}.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(title.replace(/ /g, "_"))}`
    );
    const img = data?.thumbnail?.source || data?.originalimage?.source;
    if (img && !img.toLowerCase().endsWith(".svg") && !img.toLowerCase().includes("flag_of")) {
      return img;
    }
  }

  return null;
}

async function run() {
  const shows = pack.shows;
  let ok = 0;
  let skipped = 0;
  let failed = 0;
  const CONCURRENCY = 16;

  let cursor = 0;
  async function worker() {
    while (cursor < shows.length) {
      const idx = cursor++;
      const show = shows[idx];
      const outPath = path.join(rawDir, `${show.id}.img`);
      if (fs.existsSync(outPath) && fs.statSync(outPath).size > 4000) {
        skipped++;
        continue;
      }
      const url = await findImageUrl(show);
      if (url && (await downloadImage(url, outPath))) {
        ok++;
      } else {
        failed++;
      }
      if ((ok + skipped + failed) % 50 === 0) {
        console.log(`Progress: ${ok + skipped + failed}/${shows.length} (downloaded=${ok}, cached=${skipped}, fallback=${failed})`);
      }
    }
  }

  await Promise.all(Array.from({ length: CONCURRENCY }, () => worker()));
  console.log(`Done fetching raw posters: downloaded=${ok}, cached=${skipped}, fallback=${failed} / ${shows.length}`);
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
