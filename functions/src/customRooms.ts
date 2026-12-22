import { onCall } from "firebase-functions/v2/https";
import { onValueWritten } from "firebase-functions/v2/database";
import { guard, realDeps, requireUid } from "./adapters";
import { assertId } from "./economyAndJokers";
import {
  CreateRoomRequest, Data, Deps, FnError, MAX_PLAYERS, QUESTION_COUNTS, RoomMode,
} from "./types";

const CODE_CHARS = "0123456789";
const SECRET_FIELDS = ["correctIndex", "correctAnswer", "answerIndex", "correct"];

export function generateRoomCode(rng: () => number = Math.random): string {
  let c = "";
  for (let i = 0; i < 6; i++) c += CODE_CHARS[Math.floor(rng() * 10)];
  return c;
}
function newRoomId(rng: () => number): string {
  const a = "abcdefghijklmnopqrstuvwxyz0123456789";
  let s = "r_";
  for (let i = 0; i < 20; i++) s += a[Math.floor(rng() * a.length)];
  return s;
}
function shuffle<T>(arr: T[], rng: () => number): T[] {
  const a = arr.slice();
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

async function loadPlayer(deps: Deps, uid: string): Promise<{ username: string }> {
  const u = await deps.fs.get(`users/${uid}`);
  if (!u) throw new FnError("not-found", "User not found");
  if (u.isBanned === true) throw new FnError("permission-denied", "Account banned");
  return { username: typeof u.username === "string" ? u.username : "Player" };
}

export async function executeCreateCustomRoom(deps: Deps, uid: string, req: CreateRoomRequest) {
  const rng = deps.rng ?? Math.random;
  const now = (deps.now ?? Date.now)();
  if (req?.mode !== "1v1_duel" && req?.mode !== "party_room") throw new FnError("invalid-argument", "Invalid mode");
  if (!QUESTION_COUNTS.includes(req.questionCount)) throw new FnError("invalid-argument", "Invalid questionCount");
  if (typeof req.jokersEnabled !== "boolean") throw new FnError("invalid-argument", "Invalid jokersEnabled");
  const categoryKey = req.categoryKey ? assertId(req.categoryKey, "categoryKey") : undefined;
  const showId = req.showId ? assertId(req.showId, "showId") : undefined;
  if (!categoryKey && !showId) throw new FnError("invalid-argument", "categoryKey or showId required");

  const me = await loadPlayer(deps, uid);

  // Question pool (ids only are kept server side in `queue`).
  const filters: Array<[string, "==" | "array-contains", unknown]> = showId
    ? [["showId", "==", showId]] : [["categoryKeys", "array-contains", categoryKey]];
  let pool = await deps.fs.query("questions", filters, 200);
  if (pool.length === 0 && categoryKey && !showId) {
    pool = await deps.fs.query("questions", [["categoryId", "==", categoryKey]], 200);
  }
  if (pool.length === 0) throw new FnError("not-found", "No questions for this selection");
  const queue = shuffle(pool.map((p) => p.id), rng).slice(0, req.questionCount);

  const roomId = newRoomId(rng);
  let roomCode: string | undefined;
  for (let i = 0; i < 20 && !roomCode; i++) {
    const code = generateRoomCode(rng);
    const r = await deps.rtdb.transaction(`room_codes/${code}`, (cur) => (cur == null ? roomId : undefined));
    if (r.committed) roomCode = code;
  }
  if (!roomCode) throw new FnError("resource-exhausted", "Could not allocate room code");

  const mode: RoomMode = req.mode;
  await deps.rtdb.set(`live_rooms/${roomId}`, {
    meta: {
      roomCode, mode, categoryKey: categoryKey ?? null, showId: showId ?? null,
      questionCount: queue.length, jokersEnabled: req.jokersEnabled, status: "lobby",
      hostUid: uid, maxPlayers: MAX_PLAYERS[mode], currentIndex: -1, createdAt: now,
    },
    queue,
    players: {
      [uid]: { username: me.username, isReady: false, isOnline: true, score: 0, joinedAt: now },
    },
  });
  return { roomId, roomCode, mode, questionCount: queue.length, maxPlayers: MAX_PLAYERS[mode] };
}

export async function executeJoinRoomByCode(deps: Deps, uid: string, req: { roomCode: string }) {
  const now = (deps.now ?? Date.now)();
  const code = req?.roomCode;
  if (typeof code !== "string" || !/^\d{6}$/.test(code)) throw new FnError("invalid-argument", "Invalid room code");
  const me = await loadPlayer(deps, uid);
  const roomId = await deps.rtdb.get(`room_codes/${code}`);
  if (typeof roomId !== "string") throw new FnError("not-found", "Room not found");
  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  if (!meta) throw new FnError("not-found", "Room not found");
  const max = MAX_PLAYERS[meta.mode as RoomMode] ?? 2;

  const r = await deps.rtdb.transaction(`live_rooms/${roomId}/players`, (cur) => {
    const players: Data = cur ?? {};
    if (players[uid]) return players; // idempotent rejoin
    if (meta.status !== "lobby") return undefined;
    if (Object.keys(players).length >= max) return undefined;
    return { ...players, [uid]: { username: me.username, isReady: false, isOnline: true, score: 0, joinedAt: now } };
  });
  if (!r.committed) {
    const fresh = await deps.rtdb.get(`live_rooms/${roomId}/meta/status`);
    throw new FnError("failed-precondition", fresh !== "lobby" ? "Match already started" : "Room is full");
  }
  return { roomId, mode: meta.mode, maxPlayers: max, playerCount: Object.keys(r.value).length };
}

/** Writes public_question (no correct answer) for the given queue index. */
export async function publishQuestion(deps: Deps, roomId: string, index: number): Promise<boolean> {
  const now = (deps.now ?? Date.now)();
  const queue: string[] | null = await deps.rtdb.get(`live_rooms/${roomId}/queue`);
  const qid = queue?.[index];
  if (!qid) return false;
  const q = await deps.fs.get(`questions/${qid}`);
  if (!q) throw new FnError("not-found", "Question missing");
  const pub: Data = { ...q };
  for (const f of SECRET_FIELDS) delete pub[f];
  await deps.rtdb.update(`live_rooms/${roomId}`, {
    public_question: { ...pub, questionId: qid, index, total: queue!.length, startedAt: now },
    reveal_data: null,
    "meta/currentIndex": index,
  });
  return true;
}

export async function executeSetPlayerReady(deps: Deps, uid: string, req: { roomId: string; isReady?: boolean }) {
  const now = (deps.now ?? Date.now)();
  const roomId = assertId(req?.roomId, "roomId");
  const isReady = req.isReady !== false;
  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  if (!meta) throw new FnError("not-found", "Room not found");
  if (meta.status !== "lobby") throw new FnError("failed-precondition", "Match already started");
  const mine = await deps.rtdb.get(`live_rooms/${roomId}/players/${uid}`);
  if (!mine) throw new FnError("permission-denied", "Not a player of this room");
  await deps.rtdb.update(`live_rooms/${roomId}/players/${uid}`, { isReady, isOnline: true });

  const players: Data = (await deps.rtdb.get(`live_rooms/${roomId}/players`)) ?? {};
  const list = Object.values(players) as Data[];
  const min = 2;
  const allReady = list.length >= min && list.every((p) => p.isReady === true && p.isOnline !== false);
  if (!allReady) return { started: false, readyCount: list.filter((p) => p.isReady).length, playerCount: list.length };

  let transitioned = false;
  await deps.rtdb.transaction(`live_rooms/${roomId}/meta`, (cur) => {
    if (!cur || cur.status !== "lobby") return undefined;
    transitioned = true;
    return { ...cur, status: "playing", startedAt: now, currentIndex: 0 };
  });
  if (transitioned) await publishQuestion(deps, roomId, 0);
  return { started: true, readyCount: list.length, playerCount: list.length };
}

/**
 * Presence handling. Guarantees the remaining 1v1 player is never locked:
 * `meta.forfeitBy` + `meta.opponentLeft` let the remaining player continue alone or
 * call finalizeMatchAndRank immediately (forfeit win).
 */
export async function handlePlayerDisconnect(deps: Deps, roomId: string, uid: string) {
  const now = (deps.now ?? Date.now)();
  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  if (!meta) return { action: "noop" as const };
  if (meta.status === "finished") return { action: "noop" as const };
  const players: Data = (await deps.rtdb.get(`live_rooms/${roomId}/players`)) ?? {};
  if (!players[uid]) return { action: "noop" as const };
  await deps.rtdb.update(`live_rooms/${roomId}/players/${uid}`, { isOnline: false, lastSeen: now });

  if (meta.status === "lobby") {
    await deps.rtdb.remove(`live_rooms/${roomId}/players/${uid}`);
    const left = Object.keys(players).filter((k) => k !== uid);
    if (left.length === 0) {
      await deps.rtdb.remove(`live_rooms/${roomId}`);
      if (meta.roomCode) await deps.rtdb.remove(`room_codes/${meta.roomCode}`);
      return { action: "room_closed" as const };
    }
    if (meta.hostUid === uid) await deps.rtdb.update(`live_rooms/${roomId}/meta`, { hostUid: left[0] });
    return { action: "left_lobby" as const };
  }

  const others = Object.entries(players).filter(([k]) => k !== uid);
  const online = others.filter(([, p]) => (p as Data).isOnline !== false);
  if (meta.mode === "1v1_duel") {
    if (online.length === 0) {
      await deps.rtdb.update(`live_rooms/${roomId}/meta`, { abandoned: true });
      return { action: "abandoned" as const };
    }
    await deps.rtdb.update(`live_rooms/${roomId}/meta`, {
      forfeitBy: uid, opponentLeft: true, soloContinue: true, forfeitAt: now,
    });
    return { action: "forfeit" as const, winnerUid: online[0][0] };
  }
  await deps.rtdb.update(`live_rooms/${roomId}/meta/leftPlayers`, { [uid]: now });
  return { action: "left_party" as const };
}

export async function handlePlayerReconnect(deps: Deps, roomId: string, uid: string) {
  const meta = await deps.rtdb.get(`live_rooms/${roomId}/meta`);
  if (meta && meta.status === "playing" && meta.forfeitBy === uid) {
    await deps.rtdb.update(`live_rooms/${roomId}/meta`, {
      forfeitBy: null, opponentLeft: null, soloContinue: null, forfeitAt: null, abandoned: null,
    });
    return { action: "reconnected" as const };
  }
  return { action: "noop" as const };
}

export async function executeReportDisconnect(deps: Deps, caller: string, req: { roomId: string; targetUid: string }) {
  const roomId = assertId(req?.roomId, "roomId");
  const targetUid = assertId(req?.targetUid, "targetUid");
  const players: Data = (await deps.rtdb.get(`live_rooms/${roomId}/players`)) ?? {};
  if (!players[caller]) throw new FnError("permission-denied", "Not a player of this room");
  if (!players[targetUid]) throw new FnError("not-found", "Target not in room");
  if (players[targetUid].isOnline !== false) throw new FnError("failed-precondition", "Target is still online");
  return handlePlayerDisconnect(deps, roomId, targetUid);
}

const opts = { region: "europe-west1" };
export const createCustomRoom = onCall(opts, (r) =>
  guard(async () => executeCreateCustomRoom(realDeps(), requireUid(r), r.data)));
export const joinRoomByCode = onCall(opts, (r) =>
  guard(async () => executeJoinRoomByCode(realDeps(), requireUid(r), r.data)));
export const setPlayerReady = onCall(opts, (r) =>
  guard(async () => executeSetPlayerReady(realDeps(), requireUid(r), r.data)));
export const reportPlayerDisconnect = onCall(opts, (r) =>
  guard(async () => executeReportDisconnect(realDeps(), requireUid(r), r.data)));

/** Presence trigger: RTDB players/{uid}/isOnline flips. */
export const onPlayerPresenceChange = onValueWritten(
  { ref: "/live_rooms/{roomId}/players/{uid}/isOnline" },
  async (event) => {
    const { roomId, uid } = event.params;
    const after = event.data.after.val();
    if (after === false) await handlePlayerDisconnect(realDeps(), roomId, uid);
    else if (after === true) await handlePlayerReconnect(realDeps(), roomId, uid);
  },
);
