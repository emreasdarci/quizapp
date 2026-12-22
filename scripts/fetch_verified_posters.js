const fs = require("fs");
const path = require("path");

const packPath = path.resolve(__dirname, "../assets/data/quiz_pack.json");
const rawDir = path.resolve(__dirname, "_verified_posters");
const reportPath = path.resolve(__dirname, "cover_audit_report.json");
fs.mkdirSync(rawDir, { recursive: true });

const pack = JSON.parse(fs.readFileSync(packPath, "utf-8"));
const UA = "DiziFilmQuizVerifier/2.0 (https://localhost)";

function norm(s) {
  return String(s || "")
    .toLowerCase()
    .replace(/ğ/g, "g").replace(/ü/g, "u").replace(/ş/g, "s")
    .replace(/ı/g, "i").replace(/İ/g, "i").replace(/ö/g, "o").replace(/ç/g, "c")
    .replace(/\([^)]*\)/g, " ")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
}

function titleMatches(candidateTitle, expectedEn, expectedTr) {
  const c = norm(candidateTitle);
  const e = norm(expectedEn);
  const t = norm(expectedTr);
  if (!c) return false;
  if (c === e || c === t) return true;
  if (e.length >= 4 && (c.includes(e) || e.includes(c))) return true;
  if (t.length >= 4 && (c.includes(t) || t.includes(c))) return true;
  // Token overlap >= 65%
  const cTokens = new Set(c.split(" ").filter((w) => w.length > 1));
  for (const target of [e, t]) {
    const tTokens = target.split(" ").filter((w) => w.length > 1);
    if (tTokens.length === 0) continue;
    const hit = tTokens.filter((w) => cTokens.has(w)).length;
    if (hit / tTokens.length >= 0.65) return true;
  }
  return false;
}

function isBadImageUrl(url) {
  const u = String(url || "").toLowerCase();
  return (
    !u ||
    u.endsWith(".svg") ||
    u.includes(".svg/") ||
    u.includes("flag_of") ||
    u.includes("commons-logo") ||
    u.includes("question_book") ||
    u.includes("wikidata") ||
    u.includes("disambig")
  );
}

async function fetchJson(url) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 8000);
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
  const t = setTimeout(() => ctrl.abort(), 12000);
  try {
    const res = await fetch(url, { headers: { "User-Agent": UA }, signal: ctrl.signal });
    if (!res.ok) return false;
    const ct = res.headers.get("content-type") || "";
    if (!ct.startsWith("image/")) return false;
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 3500) return false;
    fs.writeFileSync(outPath, buf);
    return true;
  } catch {
    return false;
  } finally {
    clearTimeout(t);
  }
}

async function searchWikipediaImage(lang, query, expectedEn, expectedTr) {
  const url =
    `https://${lang}.wikipedia.org/w/api.php?action=query&generator=search` +
    `&gsrsearch=${encodeURIComponent(query)}&gsrlimit=4` +
    `&prop=pageimages&piprop=thumbnail&pithumbsize=500&pilicense=any&format=json`;
  const data = await fetchJson(url);
  const pages = data?.query?.pages ? Object.values(data.query.pages) : [];
  pages.sort((a, b) => (a.index || 99) - (b.index || 99));
  for (const p of pages) {
    if (!titleMatches(p.title, expectedEn, expectedTr)) continue;
    const src = p.thumbnail?.source;
    if (src && !isBadImageUrl(src)) return { url: src, source: `wiki_${lang}`, matchedTitle: p.title };
  }
  return null;
}

async function findVerifiedPoster(show) {
  const enClean = show.title.en.replace(/\s*\([^)]*\)\s*/g, "").trim();
  const trClean = show.title.tr.replace(/\s*\([^)]*\)\s*/g, "").trim();
  const startYear = (show.year || "").split("-")[0];
  const isTurkish = show.categoryId === "turkish_yesilcam_cinema" || show.categoryId === "turkish_tv_series";

  // 1) TVmaze verified search for TV series
  if (show.type === "series" && !isTurkish) {
    const list = await fetchJson(`https://api.tvmaze.com/search/shows?q=${encodeURIComponent(enClean)}`);
    if (Array.isArray(list)) {
      for (const item of list.slice(0, 4)) {
        const s = item?.show;
        if (!s) continue;
        if (!titleMatches(s.name, enClean, trClean)) continue;
        const img = s.image?.medium || s.image?.original;
        if (img) return { url: img, source: "tvmaze", matchedTitle: s.name };
      }
    }
  }

  // 2) Turkish Wikipedia first for Turkish titles
  if (isTurkish) {
    const hint = show.type === "movie" ? "film" : "dizi";
    const trHit =
      (await searchWikipediaImage("tr", `${trClean} ${startYear} ${hint}`, enClean, trClean)) ||
      (await searchWikipediaImage("tr", `${trClean} ${hint}`, enClean, trClean)) ||
      (await searchWikipediaImage("tr", trClean, enClean, trClean));
    if (trHit) return trHit;
  }

  // 3) English Wikipedia Search + PageImages (works great for movies, anime, cartoons, art house, bollywood, k-drama)
  const enHint = show.type === "movie" ? "film" : "TV series";
  const enHit =
    (await searchWikipediaImage("en", `${enClean} ${startYear} ${enHint}`, enClean, trClean)) ||
    (await searchWikipediaImage("en", `${enClean} ${enHint}`, enClean, trClean)) ||
    (await searchWikipediaImage("en", enClean, enClean, trClean));
  if (enHit) return enHit;

  // 4) Turkish Wikipedia fallback for international titles
  if (!isTurkish) {
    const trFallback = await searchWikipediaImage("tr", trClean, enClean, trClean);
    if (trFallback) return trFallback;
  }

  // 5) iTunes verified fallback
  const media = show.type === "movie" ? "movie" : "tvShow";
  const it = await fetchJson(
    `https://itunes.apple.com/search?term=${encodeURIComponent(enClean)}&media=${media}&limit=3`
  );
  if (Array.isArray(it?.results)) {
    for (const r of it.results) {
      const name = r.trackName || r.collectionName || "";
      if (!titleMatches(name, enClean, trClean)) continue;
      if (r.artworkUrl100) {
        return {
          url: r.artworkUrl100.replace("100x100bb", "600x600bb"),
          source: "itunes",
          matchedTitle: name,
        };
      }
    }
  }

  return null;
}

async function run() {
  const shows = pack.shows;
  let prevVerified = new Set();
  if (fs.existsSync(reportPath)) {
    try {
      const prev = JSON.parse(fs.readFileSync(reportPath, "utf-8"));
      prevVerified = new Set((prev.verified || []).map((x) => x.id));
    } catch {}
  }

  const report = { verified: [], fallbackIconic: [] };
  const toFetch = [];
  for (const s of shows) {
    if (prevVerified.has(s.id)) {
      report.verified.push({ id: s.id, title: s.title.tr, source: "previous_verified", matched: s.title.en });
    } else {
      toFetch.push(s);
    }
  }

  console.log(`Fetching missing verified posters for ${toFetch.length} titles (keeping ${prevVerified.size} already verified)...`);
  let cursor = 0;
  const CONCURRENCY = 6;

  async function worker() {
    while (cursor < toFetch.length) {
      const idx = cursor++;
      const show = toFetch[idx];
      const outPath = path.join(rawDir, `${show.id}.img`);

      const found = await findVerifiedPoster(show);
      if (found && (await downloadImage(found.url, outPath))) {
        report.verified.push({ id: show.id, title: show.title.tr, source: found.source, matched: found.matchedTitle });
      } else {
        report.fallbackIconic.push({ id: show.id, title: show.title.tr });
      }

      const done = report.verified.length + report.fallbackIconic.length;
      if (done % 40 === 0 || done === shows.length) {
        console.log(`Audit progress: ${done}/${shows.length} (verified=${report.verified.length}, iconic_fallback=${report.fallbackIconic.length})`);
      }
    }
  }

  await Promise.all(Array.from({ length: CONCURRENCY }, () => worker()));
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2), "utf-8");
  console.log(`Audit complete! Verified real posters: ${report.verified.length}/${shows.length}, Iconic fallbacks: ${report.fallbackIconic.length}`);
}

run().catch((e) => {
  console.error(e);
  process.exit(1);
});
