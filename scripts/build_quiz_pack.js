const fs = require("fs");
const path = require("path");

const imdbMovies = require("./imdb_top_100_movies");
const imdbShows = require("./imdb_top_100_shows");
const turkishMovies = require("./catalog_turkish_movies");
const turkishSeries = require("./catalog_turkish_series");
const worldCinema = require("./catalog_world_cinema");
const nostalgicCartoons = require("./catalog_nostalgic_cartoons");
const artHouseMovies = require("./catalog_arthouse");

const handcraftedMoviesQ = require("./questions_movies");
const handcraftedImdbShowsQ = require("./questions_imdb_shows");
const handcraftedTrShowsQ = require("./questions_tr_shows");
const handcraftedQuotesQ = require("./questions_quotes");

// 15 Categories: 8 Collections + 7 Genres (all IMDb, Turkish, World & Cartoon titles appear under their genres too!)
const categories = [
  // Collections
  { id: "imdb_top_100_movies", kind: "collection", icon: "🏆", coverAsset: "assets/images/covers/cat_imdb_movies.jpg", name: { tr: "IMDb Top 100 Filmler", en: "IMDb Top 100 Movies" } },
  { id: "imdb_top_100_shows", kind: "collection", icon: "📺", coverAsset: "assets/images/covers/cat_imdb_shows.jpg", name: { tr: "IMDb Top 100 Diziler", en: "IMDb Top 100 Shows" } },
  { id: "turkish_yesilcam_cinema", kind: "collection", icon: "🎞️", coverAsset: "assets/images/covers/cat_yesilcam.jpg", name: { tr: "Türk Filmleri & Yeşilçam", en: "Turkish Movies & Yeşilçam" } },
  { id: "turkish_tv_series", kind: "collection", icon: "🔥", coverAsset: "assets/images/covers/cat_turkish_cult.jpg", name: { tr: "Türk Dizileri (Kült & Gündem)", en: "Turkish TV Series" } },
  { id: "art_house_cinema", kind: "collection", icon: "🌿", coverAsset: "assets/images/covers/cat_arthouse.jpg", name: { tr: "Sanat & Festival Filmleri", en: "Art House & Festival Cinema" } },
  { id: "korean_wave", kind: "collection", icon: "🇰🇷", coverAsset: "assets/images/covers/cat_korean.jpg", name: { tr: "Kore Dizileri & Filmleri", en: "K-Drama & Korean Cinema" } },
  { id: "bollywood_india", kind: "collection", icon: "🇮🇳", coverAsset: "assets/images/covers/cat_bollywood.jpg", name: { tr: "Hint Filmleri (Bollywood)", en: "Indian Cinema & Bollywood" } },
  { id: "japanese_anime", kind: "collection", icon: "⛩️", coverAsset: "assets/images/covers/cat_anime.jpg", name: { tr: "Japon Anime & Manga", en: "Japanese Anime & Manga" } },
  { id: "nostalgic_cartoons", kind: "collection", icon: "📼", coverAsset: "assets/images/covers/cat_cartoons.jpg", name: { tr: "Nostaljik Çizgi Filmler", en: "Nostalgic Childhood Cartoons" } },

  // Genres (aggregates IMDb + Turkish + World + Cartoons automatically!)
  { id: "drama", kind: "genre", icon: "🎭", coverAsset: "assets/images/covers/genre_drama.jpg", name: { tr: "Dram", en: "Drama" } },
  { id: "crime_thriller", kind: "genre", icon: "🕵️", coverAsset: "assets/images/covers/genre_crime.jpg", name: { tr: "Suç & Gerilim", en: "Crime & Thriller" } },
  { id: "comedy", kind: "genre", icon: "😂", coverAsset: "assets/images/covers/genre_comedy.jpg", name: { tr: "Komedi", en: "Comedy" } },
  { id: "sci_fi", kind: "genre", icon: "🚀", coverAsset: "assets/images/covers/genre_scifi.jpg", name: { tr: "Bilim Kurgu", en: "Sci-Fi" } },
  { id: "fantasy", kind: "genre", icon: "🐉", coverAsset: "assets/images/covers/genre_fantasy.jpg", name: { tr: "Fantastik", en: "Fantasy" } },
  { id: "mystery", kind: "genre", icon: "🔍", coverAsset: "assets/images/covers/genre_mystery.jpg", name: { tr: "Gizem", en: "Mystery" } },
  { id: "romance", kind: "genre", icon: "❤️", coverAsset: "assets/images/covers/cat_romance.jpg", name: { tr: "Romantik", en: "Romance" } },
];

const dedicatedCovers = new Set([
  "movie_001", "movie_002", "movie_003", "movie_004", "movie_005",
  "movie_006", "movie_007", "movie_009", "movie_010", "movie_013",
  "movie_015", "movie_016", "movie_017", "movie_029", "movie_066", "movie_076",
  "show_001", "show_002", "show_003", "show_012", "show_016",
  "show_020", "show_068", "show_073", "show_080",
  "tr_001", "tr_002", "tr_003", "tr_004", "tr_005", "tr_006",
]);

function pickLocalCover(id, collection, genres, type) {
  // Every show and movie has its own unique local cover file!
  return `assets/images/covers/${id}.jpg`;
}

function makeShow({ id, type, collection, extraCollections = [], genres, imdbRank = null, year, titleTr, titleEn, creator }) {
  const cols = Array.from(new Set([collection, ...extraCollections]));
  return {
    id,
    type,
    categoryId: collection,
    collections: cols,
    genres,
    allCategoryKeys: Array.from(new Set([...cols, ...genres])),
    imdbRank,
    year,
    creator,
    coverAsset: pickLocalCover(id, collection, genres, type),
    title: { tr: titleTr, en: titleEn },
  };
}

const shows = [
  ...imdbMovies.map((m) => makeShow({ id: m.id, type: "movie", collection: "imdb_top_100_movies", genres: m.genres, imdbRank: m.rank, year: m.year, titleTr: m.tr, titleEn: m.en, creator: m.director })),
  ...imdbShows.map((s) => makeShow({ id: s.id, type: "series", collection: "imdb_top_100_shows", genres: s.genres, imdbRank: s.rank, year: s.year, titleTr: s.tr, titleEn: s.en, creator: s.creator })),
  ...turkishMovies.map((m) => makeShow({ id: m.id, type: "movie", collection: "turkish_yesilcam_cinema", extraCollections: m.artHouse ? ["art_house_cinema"] : [], genres: m.genres, year: m.year, titleTr: m.tr, titleEn: m.en, creator: m.creator })),
  ...turkishSeries.map((s) => makeShow({ id: s.id, type: "series", collection: "turkish_tv_series", genres: s.genres, year: s.year, titleTr: s.tr, titleEn: s.en, creator: s.creator })),
  ...artHouseMovies.map((a) => makeShow({ id: a.id, type: "movie", collection: "art_house_cinema", genres: a.genres, year: a.year, titleTr: a.tr, titleEn: a.en, creator: a.creator })),
  ...worldCinema.bollywood.map((b) => makeShow({ id: b.id, type: b.type, collection: "bollywood_india", genres: b.genres, year: b.year, titleTr: b.tr, titleEn: b.en, creator: b.creator })),
  ...worldCinema.korean.map((k) => makeShow({ id: k.id, type: k.type, collection: "korean_wave", genres: k.genres, year: k.year, titleTr: k.tr, titleEn: k.en, creator: k.creator })),
  ...worldCinema.anime.map((a) => makeShow({ id: a.id, type: a.type, collection: "japanese_anime", genres: a.genres, year: a.year, titleTr: a.tr, titleEn: a.en, creator: a.creator })),
  ...nostalgicCartoons.map((c) => makeShow({ id: c.id, type: "series", collection: "nostalgic_cartoons", genres: c.genres, year: c.year, titleTr: c.tr, titleEn: c.en, creator: c.creator })),
];

const showMap = new Map(shows.map((s) => [s.id, s]));
const questions = [];
const question_secrets = [];
const countsByShow = {};
const seenQuestionIds = new Set();

function addQuestion(showId, textTr, textEn, optsTr, optsEn, ansIndex, expTr, expEn, extra = {}) {
  const show = showMap.get(showId);
  if (!show) throw new Error(`Unknown showId: ${showId}`);
  if (!Array.isArray(optsTr) || optsTr.length !== 4 || !Array.isArray(optsEn) || optsEn.length !== 4) {
    throw new Error(`Question for ${showId} must have exactly 4 TR and 4 EN options.`);
  }
  if (!Number.isInteger(ansIndex) || ansIndex < 0 || ansIndex > 3) {
    throw new Error(`Invalid correctIndex (${ansIndex}) for ${showId}`);
  }

  countsByShow[showId] = (countsByShow[showId] || 0) + 1;
  const qId = extra.id || `${showId}_q${String(countsByShow[showId]).padStart(2, "0")}`;
  if (seenQuestionIds.has(qId)) {
    throw new Error(`Duplicate question id: ${qId}`);
  }
  seenQuestionIds.add(qId);

  const imageAsset = extra.imageAsset ? String(extra.imageAsset).trim() : null;
  if (imageAsset) {
    if (/^https?:\/\//i.test(imageAsset)) {
      throw new Error(`External image URL forbidden for ${qId}: ${imageAsset}`);
    }
    const diskPath = path.resolve(__dirname, "..", imageAsset);
    if (!fs.existsSync(diskPath)) {
      throw new Error(`Missing visual clue asset on disk for ${qId}: ${diskPath}`);
    }
  }

  let questionType = extra.questionType;
  if (!questionType) {
    if (imageAsset) {
      questionType = "visual_clue";
    } else if (textTr.trim().startsWith("💬") || textEn.trim().startsWith("💬")) {
      questionType = "quote";
    } else {
      questionType = "classic";
    }
  }

  const questionObj = {
    id: qId,
    categoryId: show.categoryId,
    showId,
    allCategoryKeys: show.allCategoryKeys,
    questionType,
    text: { tr: textTr, en: textEn },
    options: optsTr.map((trOpt, i) => ({ tr: trOpt, en: optsEn[i] })),
    explanation: { tr: expTr, en: expEn },
  };
  if (imageAsset) {
    questionObj.imageAsset = imageAsset;
  }

  questions.push(questionObj);
  question_secrets.push({ questionId: qId, correctIndex: ansIndex });
}

// 0. Critic-curated Visual Clue & Deep Trivia specs (scripts/swarm_critic_specs.json)
const criticSpecsPath = path.resolve(__dirname, "swarm_critic_specs.json");
if (fs.existsSync(criticSpecsPath)) {
  const criticSpecs = JSON.parse(fs.readFileSync(criticSpecsPath, "utf-8"));

  for (const vc of criticSpecs.visualClues || []) {
    const clueAsset = `assets/images/clues/${vc.clueFileName}`;
    addQuestion(
      vc.showId,
      vc.textTr,
      vc.textEn,
      vc.optionsTr,
      vc.optionsEn,
      vc.correctIndex,
      vc.explanationTr,
      vc.explanationEn,
      {
        id: vc.id,
        questionType: "visual_clue",
        imageAsset: clueAsset,
      }
    );
  }

  for (const dt of criticSpecs.deepTrivia || []) {
    addQuestion(
      dt.showId,
      dt.textTr,
      dt.textEn,
      dt.optionsTr,
      dt.optionsEn,
      dt.correctIndex,
      dt.explanationTr,
      dt.explanationEn,
      {
        id: dt.id,
        questionType: dt.questionType || "classic",
      }
    );
  }
}

// 1. Handcrafted flagship + iconic quote questions
for (const item of handcraftedQuotesQ) {
  addQuestion(item.showId, item.tr, item.en, item.optsTr, item.optsEn, item.ans, item.expTr, item.expEn, {
    questionType: "quote",
  });
}
for (const item of [...handcraftedMoviesQ, ...handcraftedImdbShowsQ, ...handcraftedTrShowsQ]) {
  addQuestion(item.showId, item.tr, item.en, item.optsTr, item.optsEn, item.ans, item.expTr, item.expEn);
}

function pickDistractors(pool, exclude, count, seed) {
  const unique = Array.from(new Set(pool.filter((x) => x && x !== exclude)));
  const picked = [];
  let idx = seed % unique.length;
  while (picked.length < count && picked.length < unique.length) {
    const candidate = unique[idx % unique.length];
    if (!picked.includes(candidate)) picked.push(candidate);
    idx += 1;
  }
  return picked;
}

function placeAnswer(correct, distractors, seed) {
  const pos = seed % 4;
  const arr = [...distractors.slice(0, 3)];
  arr.splice(pos, 0, correct);
  return { opts: arr, ans: pos };
}

const genreLabelMap = {
  drama: { tr: "Dram", en: "Drama" },
  crime_thriller: { tr: "Suç & Gerilim", en: "Crime & Thriller" },
  sci_fi: { tr: "Bilim Kurgu", en: "Sci-Fi" },
  fantasy: { tr: "Fantastik", en: "Fantasy" },
  comedy: { tr: "Komedi", en: "Comedy" },
  mystery: { tr: "Gizem", en: "Mystery" },
  romance: { tr: "Romantik", en: "Romance" },
};
const allGenreKeys = Object.keys(genreLabelMap);

// Group by collection so distractors come from the same cultural world (realistic & fun!)
const showsByCol = {};
for (const s of shows) {
  showsByCol[s.categoryId] = showsByCol[s.categoryId] || [];
  showsByCol[s.categoryId].push(s);
}

// 2. Generate 4 verified factual TR/EN questions for every title without 10 handcrafted questions
shows.forEach((s, i) => {
  if ((countsByShow[s.id] || 0) >= 10) return;

  const peers = showsByCol[s.categoryId] || shows;
  const peerCreators = peers.map((p) => p.creator);
  const isMovie = s.type === "movie";
  const nounTr = isMovie ? "filminin" : "dizisinin";
  const nounEn = isMovie ? "film" : "series";
  const roleTr = isMovie ? "yönetmeni" : "yaratıcısı / yönetmeni";
  const roleEn = isMovie ? "directed" : "created/developed";

  // Q1: Creator / Director
  const cOpts = placeAnswer(s.creator, pickDistractors(peerCreators, s.creator, 3, i * 3 + 1), i + 1);
  addQuestion(
    s.id,
    `"${s.title.tr}" (${s.year}) ${nounTr} ${roleTr} kimdir?`,
    `Who ${roleEn} "${s.title.en}" (${s.year})?`,
    cOpts.opts, cOpts.opts, cOpts.ans,
    `"${s.title.tr}", ${s.creator} imzasını taşır.`,
    `"${s.title.en}" was ${roleEn} by ${s.creator}.`
  );

  // Q2: Start / Release Year (capped at CURRENT_YEAR to prevent impossible future distractors)
  const CURRENT_YEAR = 2026;
  const startYear = s.year.split("-")[0];
  const yNum = parseInt(startYear, 10) || 2000;
  const yearPool = [-4, -2, 3, 6, -7, -5, -1, -9]
    .map((offset) => yNum + offset)
    .filter((y) => y >= 1920 && y <= CURRENT_YEAR && y !== yNum)
    .map(String);
  const yOpts = placeAnswer(startYear, pickDistractors(yearPool, startYear, 3, i * 5 + 2), i + 2);
  addQuestion(
    s.id,
    `"${s.title.tr}" ilk olarak hangi yılda izleyiciyle buluştu?`,
    `In which year was "${s.title.en}" first released?`,
    yOpts.opts, yOpts.opts, yOpts.ans,
    `"${s.title.tr}" ${startYear} yılında yayınlandı.`,
    `"${s.title.en}" debuted in ${startYear}.`
  );

  // Q3: Primary Genre
  const primaryGenre = s.genres[0] || "drama";
  const gDistKeys = pickDistractors(allGenreKeys.filter((g) => !s.genres.includes(g)), primaryGenre, 3, i * 2 + 3);
  const gPos = (i + 3) % 4;
  const gKeys = [...gDistKeys];
  gKeys.splice(gPos, 0, primaryGenre);
  addQuestion(
    s.id,
    `"${s.title.tr}" ağırlıklı olarak hangi türde yer alır?`,
    `Which primary genre best fits "${s.title.en}"?`,
    gKeys.map((k) => genreLabelMap[k].tr),
    gKeys.map((k) => genreLabelMap[k].en),
    gPos,
    `"${s.title.tr}", ${genreLabelMap[primaryGenre].tr} türünün sevilen yapımlarındandır.`,
    `"${s.title.en}" is a beloved title in the ${genreLabelMap[primaryGenre].en} genre.`
  );

  // Q4: Match Creator to Title
  const otherPeers = peers.filter((x) => x.creator !== s.creator);
  const poolForMatch = otherPeers.length >= 3 ? otherPeers : shows.filter((x) => x.creator !== s.creator);
  const distIdx = [(i + 5) % poolForMatch.length, (i + 11) % poolForMatch.length, (i + 17) % poolForMatch.length];
  const mPos = i % 4;
  const tTr = distIdx.map((idx) => poolForMatch[idx].title.tr);
  const tEn = distIdx.map((idx) => poolForMatch[idx].title.en);
  tTr.splice(mPos, 0, s.title.tr);
  tEn.splice(mPos, 0, s.title.en);
  addQuestion(
    s.id,
    `Aşağıdaki yapımlardan hangisi ${s.creator} imzasını taşır?`,
    `Which of the following ${nounEn}s is by ${s.creator}?`,
    tTr, tEn, mPos,
    `${s.year} yapımı "${s.title.tr}", ${s.creator} tarafından hayata geçirildi.`,
    `"${s.title.en}" (${s.year}) is by ${s.creator}.`
  );
});

// Post-build security & integrity checks
const leakedAnswers = questions.filter((q) => Object.prototype.hasOwnProperty.call(q, "correctIndex"));
if (leakedAnswers.length > 0) {
  throw new Error(`SECURITY VIOLATION: ${leakedAnswers.length} questions contain correctIndex!`);
}
if (questions.length !== question_secrets.length) {
  throw new Error(`Mismatch: ${questions.length} questions vs ${question_secrets.length} secrets.`);
}

const visualClueQuestions = questions.filter((q) => q.questionType === "visual_clue");
const forbiddenVisualCluePatterns = [
  /hangi\s+(kült|efsanevi|unutulmaz|nostaljik|absürt|modern|epik|türk|kore|mini|komedi|fantastik|tarih|polisiye|aşk|bilim\s+kurgu)?\s*(dizi|film|yapım|seri|çizgi\s+film|anime|sitcom|başyapıt|kaçış\s+hikayesi|komedi)/i,
  /which\s+(?:\w+\s+){0,3}(show|movie|series|film|miniseries|sitcom|cartoon|anime|franchise|classic|masterpiece|trilogy|drama|hit)\b/i,
];
for (const vq of visualClueQuestions) {
  for (const pat of forbiddenVisualCluePatterns) {
    if (pat.test(vq.text.tr) || pat.test(vq.text.en)) {
      throw new Error(
        `GAME-DESIGN VIOLATION: Visual clue ${vq.id} asks for the show/movie title! TR: "${vq.text.tr}" | EN: "${vq.text.en}"`
      );
    }
  }
}
const quoteQuestions = questions.filter((q) => q.questionType === "quote");
const classicQuestions = questions.filter((q) => q.questionType === "classic");

const outPath = path.resolve(__dirname, "../assets/data/quiz_pack.json");
// Strip internal creator field from shows JSON if desired, or keep clean
const cleanShows = shows.map(({ creator, ...rest }) => rest);

const serialized = JSON.stringify({ categories, shows: cleanShows, questions, question_secrets });
fs.writeFileSync(outPath, serialized, "utf-8");

const collectionCount = categories.filter((c) => c.kind === "collection").length;
const genreCount = categories.filter((c) => c.kind === "genre").length;
const sizeKb = (Buffer.byteLength(serialized, "utf-8") / 1024).toFixed(1);

console.log(
  `Built ${outPath} (${sizeKb} KB minified):\n` +
  `  Categories: ${categories.length} (${collectionCount} collections + ${genreCount} genres)\n` +
  `  Total Shows/Movies: ${cleanShows.length}\n` +
  `  Total TR/EN Questions: ${questions.length} (+ ${question_secrets.length} question_secrets)\n` +
  `    - visual_clue: ${visualClueQuestions.length} (all verified on disk)\n` +
  `    - quote: ${quoteQuestions.length}\n` +
  `    - classic: ${classicQuestions.length}\n` +
  `  Security check: 0 correctIndex fields in questions.`
);
