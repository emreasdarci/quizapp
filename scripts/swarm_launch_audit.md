# Pre-Launch Product, UX, Scalability & Security Audit

**Project:** `d:\dizi-film-quiz`  
**Auditor:** `@product-auditor`  
**Scope:** `lib/` (all 11 Dart files), `assets/data/quiz_pack.json`, `assets/data/avatars.json`, `assets/translations/{tr,en}.json`, `firestore.rules`, `database.rules.json`, `pubspec.yaml`, `scripts/build_quiz_pack.js`

---

## Executive Summary & Baseline Metrics

| Dimension | Current State | Status |
|---|---|---|
| **Catalog & Content** | 16 categories (9 collections + 7 genres), 473 titles, 1,988 questions (avg 4.20/title; 459 titles < 10 Q; 473/473 < 100 Q) | Needs expansion + sharded architecture |
| **Asset Footprint** | 25.10 MB total (`21.01 MB` 490 covers + `1.93 MB` 100 avatars + `2.16 MB` data) | Watch size as visual clues & questions grow |
| **External URLs** | `0` in `lib/`, `0` in `quiz_pack.json`, `0` in `avatars.json`; `0` missing local covers/avatars | **PASS** |
| **Answer Key Isolation** | `0` `correctIndex` fields in `quiz_pack.json -> questions`; `question_secrets` locked in `firestore.rules` | **PASS** (with 2 P0 production caveats below) |
| **Event 5-Day TTL** | Implemented in `DemoSocialEvent` + `purgeExpiredEvents()`; missing Firestore rules & TTL policy | **PARTIAL** |
| **Account Deletion** | Confirmation flow in `ProfileScreen`; `demo_backend.deleteAccount()` leaves session state behind | **PARTIAL** |

---

## 1. User-Centered UX & Localization Audit

### P1 — High Priority (Fix Before Launch)

1. **Missing Empty State in Category Search** (`lib/features/home/home_screen.dart:490-518`)
   - **Finding:** When `_searchQuery` matches 0 titles in `_buildCategoryDetailView`, the screen renders an empty `GridView.builder` with no feedback or quick reset.
   - **Fix (`@visual-ux-designer`):** Render a centered empty-state widget (icon + localized TR/EN message + "Aramayı Temizle" / "Clear Search" button), matching `favorite_shows_picker.dart:380-399`.

2. **Answer Option Text Truncation on Narrow Screens** (`lib/features/quiz_room/quiz_room_screen.dart:799, 829-830`)
   - **Finding:** `_AnswerOptionButton` enforces a fixed `height: 54` with `maxLines: 1` and `TextOverflow.ellipsis`. Audit of `quiz_pack.json` found **15 questions** with option strings exceeding 42 characters, which will clip on 360–390px mobile viewports and hide answer text.
   - **Fix (`@visual-ux-designer`):** Replace `height: 54` with `constraints: const BoxConstraints(minHeight: 54)`, vertical padding (`10px`), and `maxLines: 2` so every option remains readable without overflow.

3. **Fixed 2-Column Grids on Wide Desktop Viewports** (`lib/features/home/home_screen.dart:342-347, 378-383, 493-498`)
   - **Finding:** Collections, Genres, and Show Cards all hardcode `crossAxisCount: 2` inside a `maxWidth: 960` container, creating stretched cards on tablet/desktop.
   - **Fix (`@visual-ux-designer`):** Switch to `SliverGridDelegateWithMaxCrossAxisExtent` (e.g. `maxCrossAxisExtent: 280` for categories, `maxCrossAxisExtent: 210` for show cards) or responsive breakpoints (2 cols mobile / 3–4 cols wide).

4. **Visual Clue & Quote Question UX Readiness** (`lib/features/quiz_room/quiz_room_screen.dart`, `lib/features/home/home_screen.dart`)
   - **Finding:** Visual clue questions (`imageAsset != null`) and quote questions (`questionType == 'quote'`) need responsive framing so the image + question + 4 options never overflow on short mobile viewports.
   - **Fix (`@visual-ux-designer`):**
     - Render a 16:9 dark-cinema framed clue image capped at responsive max height (`<= 220px` on compact, `<= 280px` on wide) inside a scrollable container, with `"🖼️ Görsel İpucu"` / `"🖼️ Visual Clue"` badge, `errorBuilder`, and tap-to-zoom lightbox dialog.
     - Render a `"💬 Replik"` / `"💬 Quote"` pill badge when `q.questionType == 'quote'`.
     - In `home_screen.dart`, add a subtle visual-clue badge/indicator on `_ShowCard` when a title contains visual clue questions.

5. **Hardcoded Turkish Strings in EN Mode**
   - **Finding:**
     - `lib/features/events/events_hub_screen.dart:258`: `'Davet kodu kopyalandı: ${ev.inviteCode}'` is TR-only.
     - `lib/features/events/events_hub_screen.dart:345-555` (`_CreateEventSheet`): Entire Create Event sheet (headers, hints, dropdown labels, validation errors, buttons) is 100% hardcoded in Turkish.
     - `lib/core/services/demo_backend.dart:361-396`: Seeded default social events have TR-only `title`, `eventType`, `scheduledAtLabel`, `hostName`.
     - `lib/features/profile/profile_screen.dart:249`: `'audit_logs (Sunucu Denetim Kayıtları - Portsuz IP)'` is hardcoded TR.
   - **Fix:** Add `lang == 'en'` branching (or migrate keys to `assets/translations/{tr,en}.json`, which currently only hold 38 keys while >90% of strings are inline ternaries).

6. **Preview / Debug Copy Exposed in Production UI**
   - **Finding:**
     - `lib/features/auth/login_screen.dart:22-24, 224`: Pre-filled demo credentials (`oyuncu@dizifilm.app` / `123456`) and `"Interactive Web Preview • Firebase Blaze Architecture"` subtitle.
     - `lib/features/home/home_screen.dart:145, 151`: `"Simulate SSV (+25)"` / `"verifyAdMobSSV"` exposed to end users.
     - `lib/features/profile/profile_screen.dart:88, 249`: Raw `uid` and internal `audit_logs` IP table shown in user profile.
   - **Fix:** Gate preview helpers and debug labels behind a compile-time `kPreviewMode` / `kDebugMode` flag before store submission.

### P2 — Medium Priority (Polish & Edge Cases)

7. **Quiz Room Edge Cases & Bot Scoring Bug** (`lib/features/quiz_room/quiz_room_screen.dart`)
   - **Line 156:** `_players[1].score += (_roundIndex % 2 == 0) ? 130 : 0;` mutates index `1` *after* `_players.sort(...)` on prior rounds—if the player is ranked #2, the bot bonus is mistakenly awarded to the human player. Target `bot_1` by `uid` instead.
   - **Line 101:** `_startRoundTimer()` is called in `initState` even when `_roomQuestions.isEmpty` (`_phase == _Phase.finished`). Guard with `if (_roomQuestions.isNotEmpty) _startRoundTimer();`.
   - **Line 326:** AppBar pill renders `'${_phaseLabel(lang)} • ${_roundIndex + 1}/$totalQuestions'` -> shows `Bitti • 1/0` when all questions are already solved. Hide the `x/y` suffix when `totalQuestions == 0`.

8. **Android/Web System Back Button in Category Detail** (`lib/features/home/home_screen.dart:200`)
   - **Finding:** Category detail is toggled via `_selectedCategoryId` state without `PopScope`. Pressing hardware/browser back leaves the app instead of returning to Categories.
   - **Fix (`@visual-ux-designer`):** Wrap `HomeScreen` `Scaffold` in `PopScope(canPop: _selectedCategoryId == null, onPopInvokedWithResult: ...)` to invoke `_backToCategories()`.

9. **Missing `errorBuilder` on Cover & Avatar Images**
   - **Finding:** `home_screen.dart:843, 930, 1032` and `avatar_picker_sheet.dart:130` omit `errorBuilder` on `Image.asset`. Add a dark fallback container with icon (matching `favorite_shows_picker.dart:641`).

10. **Empty State Missing in Avatar Search** (`lib/features/profile/avatar_picker_sheet.dart:93-158`)
    - **Finding:** Zero-match search in Avatar Picker shows an empty grid with no message.

---

## 2. Sustainability & Scalability Architecture (473 Titles × 100+ Questions = 47,300+ Questions)

### Measured Current Footprint vs. Projected Scale

| Metric | Current (`1,988` Q) | Projected (`47,300` Q) | Risk at Scale |
|---|---|---|---|
| `quiz_pack.json` (pretty-printed) | **2.14 MB** (2,188 KB) | **~47.2 MB** | Blocks cold start 3–8s on main isolate; 150–250 MB JSON parse RAM spike |
| `quiz_pack.json` (minified) | **1.38 MB** (1,411 KB) | **~30.7 MB** | Still too large for single startup `rootBundle.loadString` + `jsonDecode` |
| Avg bytes / question (minified) | ~602 B (+47 B secret) | ~602 B (+47 B secret) | Linear bloat if bundled monolithically |
| `questionCountForShow()` lookup | `O(N)` full list scan per card | `47,300 × visible cards` per scroll frame | Severe scroll jank in `GridView.builder` |
| Image assets (490 covers + 100 avatars) | **22.94 MB** | **~30–40 MB** (+visual clues) | App binary size bloat if kept as uncompressed JPEGs |

### Recommended 3-Phase Sustainable Architecture

#### Phase A — Immediate Wins (`@content-engineer`, implement now)
1. **Minify `assets/data/quiz_pack.json`:** Change `JSON.stringify(..., null, 2)` in `scripts/build_quiz_pack.js:227` to `JSON.stringify(...)`. Immediately cuts bundle size by **~35% (~777 KB saved)** with zero schema change.
2. **Pre-index Questions in `DemoBackend.loadPack()`:** Build `Map<String, List<DemoQuestion>> _questionsByShow` and `Map<String, List<DemoQuestion>> _questionsByCategory` once during `loadPack()`. Turns `questionCountForShow`, `solvedCountForShow`, and `questionsForRoom` from `O(N)` scans into **O(1)** lookups.
3. **Log Accuracy Fix:** `scripts/build_quiz_pack.js:233` logs `(8 collections + 7 genres)` when there are actually `9 collections + 7 genres = 16`.
4. **Register Clues Folder:** Add `- assets/images/clues/` to `pubspec.yaml` and validate every `imageAsset` exists on disk inside `build_quiz_pack.js`.

#### Phase B — Sharded Local/Seed Packs (Next Milestone: 5,000–47,300 Questions)
Do **not** grow `assets/data/quiz_pack.json` into a 30–47 MB monolith. Split the build output into:
- **`assets/data/catalog_index.json` (~160 KB):** `categories` + `shows` (including precomputed `questionCount`, `visualClueCount`, and `packId`). Loaded at app startup in `< 20 ms`.
- **Sharded Seed Packs (`packs/shows/<showId>.json` or `packs/collections/<collectionId>.json`):**
  - Per-show shard at 100 questions ≈ **~60 KB** (minified) — loads in `< 5 ms` on demand when a user opens a room, backed by an in-memory LRU cache (e.g., max 15 shows).
  - Separate **server-only** `secrets/question_secrets_<batch>.json` outside `assets/` so client builds never ship answer keys.

#### Phase C — Production Firebase Blaze Scaling (47,300+ Questions)
1. **Firestore Per-Show Lazy Queries + Random Bucket Sampling:**
   - Store each question in `questions/{questionId}` with `showId`, `allCategoryKeys`, `questionType`, and a precomputed `randomBucket` (`0..999`).
   - Composite indexes: `(showId ASC, questionType ASC, randomBucket ASC)` and `(allCategoryKeys ARRAY_CONTAINS, randomBucket ASC)`.
   - Cloud Function `drawRoomQuestions(roomId, excludeIds)` draws 10–15 questions per round using a bounded range query (`where('randomBucket', '>=', rand).limit(15)`), prioritizing `visual_clue` and `quote` slots.
   - **Cost estimate:** 15 reads/match × 100,000 matches/month = 1.5M reads (~$0.90/month on Blaze).
2. **Idempotent Batched Seeding (`scripts/seed_firestore.js`):**
   - Chunk writes into Firestore `WriteBatch` (max 500 ops/batch -> ~95 batches for 47,300 questions + ~95 batches for `question_secrets`).
   - Store a `contentHash` (`sha256`) per pack/question so incremental content drops only write deltas.
3. **Media Budget:** Convert covers/clues to WebP (saves 35–45% vs JPEG) and serve >100 visual clues via Firebase Storage + CDN with local disk cache (never third-party hotlinks).

---

## 3. Security & Compliance Audit

### P0 — Critical Before Production Firebase Launch

1. **Strip `question_secrets` from Production Client Bundle** (`assets/data/quiz_pack.json`, `scripts/build_quiz_pack.js:227`)
   - **Finding:** `questions` correctly contains **0** `correctIndex` fields. However, `quiz_pack.json` currently includes the `question_secrets` array inside `assets/` for local `DemoBackend` grading.
   - **Requirement:** For production builds, `build_quiz_pack.js` must emit `question_secrets` to a server-only seed file outside `assets/` and grade answers exclusively via Cloud Functions.

2. **`explanation` Field Leaks Answers in `firestore.rules:70-73`**
   - **Finding:** `match /questions/{id}` grants `allow read: if isSignedIn();`. Because `explanation` explicitly states the correct answer (e.g. `"The iconic paper company is Dunder Mifflin."`), a modified client reading Firestore directly can infer the answer before submitting.
   - **Fix:** Move `explanation` into `question_secrets/{id}` (server-only) and publish it to RTDB `live_rooms/{roomId}/reveal_data` only when the round transitions to `reveal`.

### P1 — Important Security & Compliance Gaps

3. **Missing `events/{eventId}` Rules & Production 5-Day TTL Policy** (`firestore.rules`)
   - **Finding:** Client `DemoSocialEvent` enforces `isEntryClosed` (`now > endsAt`) and 5-day deletion (`deleteAfter = endsAt + 5d`), and `purgeExpiredEvents()` removes secrets. However, `firestore.rules` has **no** `events` match block (default-denied) and no documented Firestore TTL policy.
   - **Fix:** Add `match /events/{eventId}` (read-only for authenticated participants via Cloud Function invite validation; write via Cloud Function only), enable **Firestore TTL Policy** on `events.deleteAfter`, and run a daily scheduled Cloud Function to cascade-delete expired event `question_secrets`.
   - **Invite Code Entropy (`demo_backend.dart:439`):** Replace `'ETK${ms % 900 + 100}'` (900 combinations, trivially brute-forced) with a 6–8 char cryptographically random code in production.

4. **Account Deletion State Cleanup** (`lib/core/services/demo_backend.dart:746-760`)
   - **Finding:** `ProfileScreen` provides a compliant App Store / Google Play confirmation dialog, and `firestore.rules:48, 56` properly blocks direct client `delete` (forcing server-side Callable deletion). However, `DemoBackend.deleteAccount()` leaves `solvedQuestionIds` and `mutedUids` populated in memory.
   - **Fix (`@content-engineer`):** Clear `solvedQuestionIds.clear()` and `mutedUids.clear()` inside `deleteAccount()`.

5. **Tighten `firestore.rules` Field Validation**
   - **`reports/{id}` (`firestore.rules:83-86`):** `allow create: if isSignedIn();` lacks field allow-listing and reporter ownership check. Enforce `keys().hasOnly([...])` and `request.resource.data.reporterUid == request.auth.uid`.
   - **`users/{uid}` (`firestore.rules:27, 42`):** Field name `avatarUrl` mismatches Dart `avatarAsset` and allows arbitrary strings (potential external URL injection). Enforce regex `^assets/images/avatars/av_[0-9]{3}\.jpg$` and username length `2..24`.
   - **Starter Coins Mismatch:** `firestore.rules:31` enforces `coins == 0` on create, whereas `DemoUser` (`demo_backend.dart:34`) initializes `coins = 50`. Align starter balance before launch.

### Passing Security Controls
- **Zero External URLs:** Confirmed 0 `http://` / `https://` URLs across `lib/`, `quiz_pack.json`, and `avatars.json`.
- **RTDB Anti-Cheat (`database.rules.json`):** Clients cannot write `public_question`, `reveal_data`, `meta`, or `players/$uid/score`; only own `isOnline` boolean is writable.
- **No `correctIndex` in `questions`:** Confirmed 0 occurrences across all 1,988 questions in `quiz_pack.json`.

---

## 4. Actionable Handoff Checklist

### For `@visual-ux-designer` (`quiz_room_screen.dart` & `home_screen.dart`)
- [ ] **P1 (`quiz_room_screen.dart`):** Add responsive 16:9 Visual Clue card (`q.imageAsset != null`) with `"🖼️ Görsel İpucu"` / `"🖼️ Visual Clue"` badge, `errorBuilder`, and tap-to-zoom lightbox; add `"💬 Replik"` / `"💬 Quote"` pill when `q.questionType == 'quote'`.
- [ ] **P1 (`quiz_room_screen.dart:799, 829`):** Change `_AnswerOptionButton` from fixed `height: 54` + `maxLines: 1` to `minHeight: 54` + `maxLines: 2` so 15+ long options never truncate with `...`.
- [ ] **P2 (`quiz_room_screen.dart:101, 156, 326`):** Guard `_startRoundTimer()` and AppBar `x/y` pill when `_roomQuestions.isEmpty`; fix bot score update to target `uid == 'bot_1'` instead of `_players[1]`.
- [ ] **P1 (`home_screen.dart:490-518`):** Add empty-state UI + "Clear Search" button when category search returns 0 titles.
- [ ] **P1 (`home_screen.dart:342, 378, 493`):** Make category & show grids responsive (`SliverGridDelegateWithMaxCrossAxisExtent`) instead of hardcoded `crossAxisCount: 2`, and add subtle visual-clue indicator on shows that have visual clue questions.
- [ ] **P2 (`home_screen.dart:200, 843, 930, 1032`):** Add `PopScope` for back-to-categories navigation and `errorBuilder` on `Image.asset` calls.

### For `@content-engineer` (`build_quiz_pack.js`, `demo_backend.dart`, `pubspec.yaml`, `quiz_pack.json`)
- [ ] **P1 (`build_quiz_pack.js:227`):** Minify `quiz_pack.json` (`JSON.stringify(...)` without `null, 2`) to cut ~35% (~777 KB) bloat immediately; fix console log `(9 collections + 7 genres)`.
- [ ] **P1 (`demo_backend.dart:566-623`):** Pre-index `_questionsByShow` and `_questionsByCategory` in `loadPack()` for O(1) counts/room draws instead of O(N) scans; support `imageAsset` & `questionType` on `DemoQuestion` and prioritize visual clues/quotes in `questionsForRoom`.
- [ ] **P1 (`demo_backend.dart:746-760`):** Clear `solvedQuestionIds` and `mutedUids` inside `deleteAccount()`.
- [ ] **P1 (`pubspec.yaml` & `build_quiz_pack.js`):** Register `- assets/images/clues/` and verify 100% of `imageAsset` paths exist on disk and 0 `correctIndex` fields leak into `questions`.
