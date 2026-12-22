import { onCall } from "firebase-functions/v2/https";
import { guard, realDeps, requireUid } from "./adapters";
import {
  Data, Deps, FnError, JOKER_COSTS, JOKER_TYPES, JokerType, UseJokerRequest, UseJokerResponse,
} from "./types";

export const ID_RE = /^[A-Za-z0-9_-]{1,128}$/;

export function assertId(v: unknown, name: string): string {
  if (typeof v !== "string" || !ID_RE.test(v)) throw new FnError("invalid-argument", `Invalid ${name}`);
  return v;
}

/** Picks 2 wrong option indices (out of 4) to eliminate. Never reveals the correct one. */
export function pickEliminated(correctIndex: number, rng: () => number = Math.random): [number, number] {
  const wrong = [0, 1, 2, 3].filter((i) => i !== correctIndex);
  const keep = Math.min(2, Math.floor(rng() * 3)); // wrong option that stays
  const out = wrong.filter((_, i) => i !== keep);
  return [out[0], out[1]];
}

/** Audience percentages: 4 integers summing to exactly 100; correct option is the likely favourite. */
export function buildAudiencePercentages(
  correctIndex: number, rng: () => number = Math.random,
): [number, number, number, number] {
  const correct = 45 + Math.floor(rng() * 26); // 45..70
  const rest = 100 - correct;
  const wrong = [0, 1, 2, 3].filter((i) => i !== correctIndex);
  const res = [0, 0, 0, 0];
  res[correctIndex] = correct;
  const a = Math.floor(rng() * (rest + 1));
  const b = Math.floor(rng() * (rest + 1));
  const [lo, hi] = a < b ? [a, b] : [b, a];
  res[wrong[0]] = lo;
  res[wrong[1]] = hi - lo;
  res[wrong[2]] = rest - hi;
  return res as [number, number, number, number];
}

export function usageKey(uid: string, roomId: string, questionId: string, joker: JokerType): string {
  return `joker_usage/${uid}__${roomId}__${questionId}__${joker}`;
}

/**
 * Pure business logic of `useJoker`. Atomically (Firestore transaction):
 *  - checks balance, ban, per-question one-time usage marker
 *  - deducts coins, writes marker
 * then applies RTDB side effects (double_dip / skip_keep_streak), refunding on failure.
 */
export async function executeUseJoker(deps: Deps, uid: string, req: UseJokerRequest): Promise<UseJokerResponse> {
  const rng = deps.rng ?? Math.random;
  const now = (deps.now ?? Date.now)();
  const roomId = assertId(req?.roomId, "roomId");
  const questionId = assertId(req?.questionId, "questionId");
  const joker = req?.joker;
  if (!JOKER_TYPES.includes(joker)) throw new FnError("invalid-argument", "Unknown joker");
  const cost = JOKER_COSTS[joker];

  // Room-level checks (RTDB, not balance related)
  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  if (meta) {
    if (meta.jokersEnabled === false) throw new FnError("failed-precondition", "Jokers disabled in this room");
    if (meta.status && meta.status !== "playing") throw new FnError("failed-precondition", "Match not in progress");
    const players = await deps.rtdb.get(`live_rooms/${roomId}/players/${uid}`);
    if (!players) throw new FnError("permission-denied", "Not a player of this room");
    const pq = await deps.rtdb.get(`live_rooms/${roomId}/public_question`);
    if (pq?.questionId && pq.questionId !== questionId) {
      throw new FnError("failed-precondition", "Not the active question");
    }
  }

  const userPath = `users/${uid}`;
  const markerPath = usageKey(uid, roomId, questionId, joker);
  const result = await deps.fs.runTransaction(async (tx) => {
    const user = await tx.get(userPath);
    const marker = await tx.get(markerPath);
    const secret = joker === "fifty_fifty" || joker === "audience_hint"
      ? await tx.get(`question_secrets/${questionId}`) : undefined;

    if (!user) throw new FnError("not-found", "User not found");
    if (user.isBanned === true) throw new FnError("permission-denied", "Account banned");
    if (marker?.active === true) throw new FnError("failed-precondition", "Joker already used on this question");
    const coins = typeof user.coins === "number" ? user.coins : 0;
    if (coins < cost) throw new FnError("failed-precondition", "Insufficient coins");

    let payload: Partial<UseJokerResponse> = {};
    if (joker === "fifty_fifty" || joker === "audience_hint") {
      const ci = secret?.correctIndex;
      if (!Number.isInteger(ci) || ci < 0 || ci > 3) throw new FnError("not-found", "Question secret missing");
      payload = joker === "fifty_fifty"
        ? { eliminatedIndices: pickEliminated(ci, rng) }
        : { percentages: buildAudiencePercentages(ci, rng) };
    } else if (joker === "double_dip") {
      payload = { secondChance: true };
    } else {
      payload = { streakShield: true };
    }

    const coinsLeft = coins - cost;
    tx.set(userPath, { coins: coinsLeft }, { merge: true });
    tx.set(markerPath, { active: true, uid, roomId, questionId, joker, cost, at: now });
    return { joker, cost, coinsLeft, ...payload } as UseJokerResponse;
  });

  // RTDB side effects, refund if they fail.
  if (joker === "double_dip" || joker === "skip_keep_streak") {
    try {
      const base = `live_rooms/${roomId}`;
      const upd: Record<string, any> = {
        [`jokersUsed/${uid}/${questionId}/${joker}`]: true,
      };
      if (joker === "skip_keep_streak") upd[`players/${uid}/streakShieldQuestionId`] = questionId;
      if (joker === "double_dip") upd[`players/${uid}/secondChanceQuestionId`] = questionId;
      await deps.rtdb.update(base, upd);
    } catch (e) {
      await refundJoker(deps, uid, markerPath, cost);
      throw new FnError("internal", "Joker could not be applied; coins refunded");
    }
  } else {
    await deps.rtdb.update(`live_rooms/${roomId}`, {
      [`jokersUsed/${uid}/${questionId}/${joker}`]: true,
    }).catch(() => undefined);
  }
  return result;
}

async function refundJoker(deps: Deps, uid: string, markerPath: string, cost: number): Promise<void> {
  await deps.fs.runTransaction(async (tx) => {
    const user = (await tx.get(`users/${uid}`)) as Data | undefined;
    tx.set(`users/${uid}`, { coins: (user?.coins ?? 0) + cost }, { merge: true });
    tx.set(markerPath, { active: false, refunded: true });
  });
}

export const useJoker = onCall({ region: "europe-west1" }, (request) =>
  guard(async () => {
    const uid = requireUid(request);
    return executeUseJoker(realDeps(), uid, request.data as UseJokerRequest);
  }));
