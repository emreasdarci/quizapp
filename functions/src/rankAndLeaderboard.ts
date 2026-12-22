import { onCall } from "firebase-functions/v2/https";
import { guard, realDeps, requireUid } from "./adapters";
import { assertId } from "./economyAndJokers";
import { Data, Deps, FnError, League, LEAGUES, LEAGUE_THRESHOLDS } from "./types";

export const RP = { win: 25, draw: 8, loss: -10, forfeitWin: 20, forfeitLoss: -15 };
export const COINS = { win: 50, draw: 25, loss: 10, forfeitWin: 50, forfeitLoss: 0 };

export function leagueForRankPoints(rp: number): League {
  let l: League = LEAGUES[0];
  for (const name of LEAGUES) if (rp >= LEAGUE_THRESHOLDS[name]) l = name;
  return l;
}

/** ISO-week season id, e.g. weekly_2026-W50 (UTC). */
export function weeklySeasonId(ms: number): string {
  const d = new Date(ms);
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  const day = t.getUTCDay() || 7;
  t.setUTCDate(t.getUTCDate() + 4 - day);
  const yearStart = Date.UTC(t.getUTCFullYear(), 0, 1);
  const week = Math.ceil(((t.getTime() - yearStart) / 86400000 + 1) / 7);
  return `weekly_${t.getUTCFullYear()}-W${String(week).padStart(2, "0")}`;
}

export type Outcome = "win" | "draw" | "loss" | "forfeit_win" | "forfeit_loss";

/** Pure: decide outcome for each player from scores / forfeit. */
export function computeOutcomes(
  scores: Record<string, number>, forfeitBy?: string | null,
): Record<string, Outcome> {
  const uids = Object.keys(scores);
  const out: Record<string, Outcome> = {};
  if (forfeitBy && scores[forfeitBy] !== undefined && uids.length === 2) {
    for (const u of uids) out[u] = u === forfeitBy ? "forfeit_loss" : "forfeit_win";
    return out;
  }
  const max = Math.max(...uids.map((u) => scores[u]));
  const winners = uids.filter((u) => scores[u] === max);
  for (const u of uids) {
    out[u] = scores[u] === max ? (winners.length === uids.length || winners.length > 1 ? "draw" : "win") : "loss";
  }
  return out;
}

export function rewardFor(o: Outcome): { rp: number; coins: number } {
  switch (o) {
    case "win": return { rp: RP.win, coins: COINS.win };
    case "draw": return { rp: RP.draw, coins: COINS.draw };
    case "loss": return { rp: RP.loss, coins: COINS.loss };
    case "forfeit_win": return { rp: RP.forfeitWin, coins: COINS.forfeitWin };
    default: return { rp: RP.forfeitLoss, coins: COINS.forfeitLoss };
  }
}

export interface MatchResult {
  roomId: string;
  seasonId: string;
  finalizedAt: number;
  forfeitBy: string | null;
  winnerUid: string | null;
  players: Record<string, {
    score: number; outcome: Outcome; rpDelta: number; coinsAwarded: number;
    rankPointsAfter: number; league: League; leagueBefore: League; promoted: boolean;
  }>;
  doubleClaimed?: Record<string, boolean>;
}

/**
 * Idempotent: match_results/{roomId} is the idempotency record. A second call (or a call
 * by the other player) returns the stored result without touching balances.
 * The caller must be a member of the room; scores are read from server-written RTDB.
 */
export async function executeFinalizeMatch(
  deps: Deps, caller: string, req: { roomId: string },
): Promise<MatchResult & { alreadyFinalized: boolean }> {
  const now = (deps.now ?? Date.now)();
  const roomId = assertId(req?.roomId, "roomId");
  const resultPath = `match_results/${roomId}`;

  const existing = await deps.fs.get(resultPath);
  if (existing) {
    const r = existing as MatchResult;
    if (!r.players[caller]) throw new FnError("permission-denied", "Not a player of this match");
    return { ...r, alreadyFinalized: true };
  }

  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  const players: Data | null = await deps.rtdb.get(`live_rooms/${roomId}/players`);
  if (!meta || !players) throw new FnError("not-found", "Room not found");
  if (!players[caller]) throw new FnError("permission-denied", "Not a player of this match");
  if (meta.status === "lobby") throw new FnError("failed-precondition", "Match not started");

  const uids = Object.keys(players);
  const scores: Record<string, number> = {};
  for (const u of uids) scores[u] = Number.isFinite(players[u].score) ? Math.max(0, players[u].score) : 0;
  const forfeitBy: string | null = meta.forfeitBy ?? null;

  // Finishing requires the match to have ended: all questions done, or a forfeit.
  const total = Number(meta.questionCount ?? 0);
  const done = meta.status === "finished" || meta.roundsDone === true ||
    (total > 0 && Number(meta.currentIndex ?? 0) >= total - 1);
  if (!forfeitBy && !done) throw new FnError("failed-precondition", "Match still in progress");

  const outcomes = computeOutcomes(scores, forfeitBy);
  const seasonId = weeklySeasonId(now);
  let winnerUid: string | null = null;
  for (const u of uids) if (outcomes[u] === "win" || outcomes[u] === "forfeit_win") winnerUid = u;

  const result = await deps.fs.runTransaction(async (tx) => {
    // ---- reads first ----
    const again = await tx.get(resultPath);
    if (again) return { r: again as MatchResult, already: true };
    const users: Record<string, Data> = {};
    const weekly: Record<string, Data | undefined> = {};
    const global: Record<string, Data | undefined> = {};
    for (const u of uids) {
      const doc = await tx.get(`users/${u}`);
      if (!doc) throw new FnError("not-found", `User ${u} not found`);
      users[u] = doc;
      weekly[u] = await tx.get(`leaderboards/${seasonId}/entries/${u}`);
      global[u] = await tx.get(`leaderboards/global/entries/${u}`);
    }
    // ---- writes ----
    const out: MatchResult = {
      roomId, seasonId, finalizedAt: now, forfeitBy, winnerUid, players: {}, doubleClaimed: {},
    };
    for (const u of uids) {
      const user = users[u];
      const rw = rewardFor(outcomes[u]);
      const beforeRp = typeof user.rankPoints === "number" ? user.rankPoints : 0;
      const afterRp = Math.max(0, beforeRp + rw.rp);
      const leagueBefore = leagueForRankPoints(beforeRp);
      const league = leagueForRankPoints(afterRp);
      const stats: Data = { ...(user.stats ?? {}) };
      stats.matchesPlayed = (stats.matchesPlayed ?? 0) + 1;
      if (outcomes[u] === "win" || outcomes[u] === "forfeit_win") stats.wins = (stats.wins ?? 0) + 1;
      tx.set(`users/${u}`, {
        rankPoints: afterRp, league, stats,
        coins: (typeof user.coins === "number" ? user.coins : 0) + rw.coins,
        points: (typeof user.points === "number" ? user.points : 0) + scores[u],
      }, { merge: true });
      const username = user.username ?? "Player";
      const wRp = Math.max(0, (weekly[u]?.rankPoints ?? 0) + rw.rp);
      const gRp = afterRp;
      tx.set(`leaderboards/${seasonId}/entries/${u}`, { uid: u, username, rankPoints: wRp, league, updatedAt: now }, { merge: true });
      tx.set(`leaderboards/global/entries/${u}`, { uid: u, username, rankPoints: gRp, league, updatedAt: now }, { merge: true });
      out.players[u] = {
        score: scores[u], outcome: outcomes[u], rpDelta: afterRp - beforeRp, coinsAwarded: rw.coins,
        rankPointsAfter: afterRp, league, leagueBefore, promoted: LEAGUES.indexOf(league) > LEAGUES.indexOf(leagueBefore),
      };
    }
    tx.set(resultPath, out as unknown as Data);
    return { r: out, already: false };
  });

  if (!result.already) {
    await deps.rtdb.update(`live_rooms/${roomId}/meta`, { status: "finished", finishedAt: now }).catch(() => undefined);
  }
  return { ...result.r, alreadyFinalized: result.already };
}

export const finalizeMatchAndRank = onCall({ region: "europe-west1" }, (r) =>
  guard(async () => executeFinalizeMatch(realDeps(), requireUid(r), r.data)));
