import { onCall } from "firebase-functions/v2/https";
import { onValueUpdated } from "firebase-functions/v2/database";
import { guard, realDeps, requireUid } from "./adapters";
import { Data, Deps, FnError } from "./types";

const REPORT_MUTE_THRESHOLD = 3;
const REPORT_WINDOW_MS = 24 * 60 * 60 * 1000;
const MUTE_DURATION_MS = 60 * 60 * 1000; // 1 hour

const MODERATION_BANNED_TERMS = [
  "amk", "aq", "orospu", "siktir", "pic", "yarak", "yarrak", "gavat", "pezevenk",
  "kahpe", "ibne", "bok", "sikis", "porno", "seks",
  "fuck", "shit", "bitch", "asshole", "dick", "pussy", "porn", "sex", "slut", "nude",
];

function nowMs(deps: Deps): number {
  return deps.now ? deps.now() : Date.now();
}

export function directChatId(uidA: string, uidB: string): string {
  return [uidA, uidB].sort().join("__");
}

export function normalizeForModeration(input: string): string {
  const leetMap: Record<string, string> = {
    "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s",
    "ğ": "g", "ü": "u", "ş": "s", "ı": "i", "ö": "o", "ç": "c",
    "İ": "i", "Ğ": "g", "Ü": "u", "Ş": "s", "Ö": "o", "Ç": "c",
  };
  return input
    .toLowerCase()
    .split("")
    .map((ch) => leetMap[ch] ?? ch)
    .join("")
    .replace(/[^a-z\s]/g, "")
    .replace(/(.)\1+/g, "$1")
    .trim();
}

export function containsProhibitedContent(text: string): boolean {
  const norm = normalizeForModeration(text);
  const compact = norm.replace(/\s+/g, "");
  return MODERATION_BANNED_TERMS.some((term) => norm.includes(term) || compact.includes(term));
}

export async function isBlockedEitherWay(deps: Deps, uidA: string, uidB: string): Promise<boolean> {
  if (!uidA || !uidB || uidA === uidB) return false;
  const [aBlocksB, bBlocksA] = await Promise.all([
    deps.fs.get(`users/${uidA}/blocked/${uidB}`),
    deps.fs.get(`users/${uidB}/blocked/${uidA}`),
  ]);
  return Boolean(aBlocksB || bBlocksA);
}

export async function assertChatNotMuted(deps: Deps, uid: string): Promise<void> {
  const user = await deps.fs.get(`users/${uid}`);
  const mutedUntil = Number(user?.chatMutedUntil ?? 0);
  if (mutedUntil > nowMs(deps)) {
    throw new FnError(
      "permission-denied",
      `Chat temporarily muted until ${new Date(mutedUntil).toISOString()}`,
    );
  }
}

export async function executeFindRandomMatch(
  deps: Deps,
  uid: string,
  req: { contextKey: string; language: string; username?: string },
): Promise<{ status: "matched" | "waiting"; roomId?: string; opponentUid?: string; contextKey: string; language: string }> {
  const contextKey = (req.contextKey || "").trim();
  const language = (req.language || "tr").trim().toLowerCase();
  if (!contextKey) throw new FnError("invalid-argument", "contextKey is required");
  if (!["tr", "en", "es", "de", "fr"].includes(language)) {
    throw new FnError("invalid-argument", "Unsupported language");
  }

  const queuePath = `matchmaking/${contextKey}/${language}`;
  const currentQueue = (await deps.rtdb.get(queuePath)) as Record<string, Data> | null;

  let matchedOpponent: { uid: string; data: Data } | null = null;
  if (currentQueue) {
    for (const [candidateUid, candidateData] of Object.entries(currentQueue)) {
      if (candidateUid === uid) continue;
      if (await isBlockedEitherWay(deps, uid, candidateUid)) continue;
      matchedOpponent = { uid: candidateUid, data: candidateData };
      break;
    }
  }

  if (!matchedOpponent) {
    await deps.rtdb.set(`${queuePath}/${uid}`, {
      uid,
      username: req.username || "Player",
      joinedAt: nowMs(deps),
    });
    return { status: "waiting", contextKey, language };
  }

  // Remove both from queue and create live_rooms/{roomId}
  const ts = nowMs(deps);
  const rand = Math.floor((deps.rng ? deps.rng() : Math.random()) * 1e6).toString(36);
  const roomId = `rnd_${ts}_${rand}`;

  await Promise.all([
    deps.rtdb.remove(`${queuePath}/${matchedOpponent.uid}`),
    deps.rtdb.remove(`${queuePath}/${uid}`),
  ]);

  await deps.rtdb.set(`live_rooms/${roomId}`, {
    meta: {
      roomId,
      mode: "1v1_duel",
      contextKey,
      language,
      status: "playing",
      createdAt: ts,
      matchmaking: true,
    },
    players: {
      [uid]: {
        uid,
        username: req.username || "Player",
        score: 0,
        isReady: true,
        isOnline: true,
      },
      [matchedOpponent.uid]: {
        uid: matchedOpponent.uid,
        username: matchedOpponent.data?.username || "Opponent",
        score: 0,
        isReady: true,
        isOnline: true,
      },
    },
    chat: {},
  });

  return { status: "matched", roomId, opponentUid: matchedOpponent.uid, contextKey, language };
}

/** Deletes ephemeral match chat once room status transitions to `finished`. */
export async function executeCleanupMatchChat(
  deps: Deps,
  roomId: string,
  newStatus: string,
): Promise<{ cleaned: boolean }> {
  if (!roomId || newStatus !== "finished") {
    return { cleaned: false };
  }
  await deps.rtdb.remove(`live_rooms/${roomId}/chat`);
  return { cleaned: true };
}

export async function executeSendDirectMessage(
  deps: Deps,
  senderUid: string,
  req: { recipientUid: string; ciphertext: string; senderName?: string },
): Promise<{ chatId: string; messageId: string }> {
  const recipientUid = (req.recipientUid || "").trim();
  const ciphertext = (req.ciphertext || "").trim();
  if (!recipientUid || !ciphertext) {
    throw new FnError("invalid-argument", "recipientUid and ciphertext are required");
  }
  if (senderUid === recipientUid) {
    throw new FnError("invalid-argument", "Cannot message yourself");
  }
  if (await isBlockedEitherWay(deps, senderUid, recipientUid)) {
    throw new FnError("permission-denied", "Messaging is blocked between these users");
  }
  await assertChatNotMuted(deps, senderUid);

  const chatId = directChatId(senderUid, recipientUid);
  const ts = nowMs(deps);
  const messageId = `msg_${ts}_${Math.floor((deps.rng ? deps.rng() : Math.random()) * 1e5)}`;

  await deps.rtdb.set(`direct_chats/${chatId}/messages/${messageId}`, {
    id: messageId,
    senderUid,
    senderName: req.senderName || "Player",
    ciphertext,
    createdAt: ts,
    encrypted: true,
  });
  await deps.rtdb.update(`direct_chats/${chatId}/meta`, {
    participants: { [senderUid]: true, [recipientUid]: true },
    lastMessageAt: ts,
    persistent: true,
  });

  return { chatId, messageId };
}

export async function executeSendMatchChat(
  deps: Deps,
  senderUid: string,
  req: { roomId: string; ciphertext: string; senderName?: string },
): Promise<{ messageId: string }> {
  const roomId = (req.roomId || "").trim();
  const ciphertext = (req.ciphertext || "").trim();
  if (!roomId || !ciphertext) {
    throw new FnError("invalid-argument", "roomId and ciphertext are required");
  }
  await assertChatNotMuted(deps, senderUid);

  const meta = (await deps.rtdb.get(`live_rooms/${roomId}/meta`)) as Data | null;
  if (!meta) throw new FnError("not-found", "Room not found");
  if (meta.status === "finished") {
    throw new FnError("failed-precondition", "Match chat is closed");
  }

  const ts = nowMs(deps);
  const messageId = `mchat_${ts}_${Math.floor((deps.rng ? deps.rng() : Math.random()) * 1e5)}`;
  await deps.rtdb.set(`live_rooms/${roomId}/chat/${messageId}`, {
    id: messageId,
    senderUid,
    senderName: req.senderName || "Player",
    ciphertext,
    createdAt: ts,
    encrypted: true,
  });
  return { messageId };
}

export async function executeSubmitReport(
  deps: Deps,
  reporterUid: string,
  req: { targetUid: string; reason: string; context?: string; messageId?: string },
): Promise<{ reportId: string; muted: boolean; chatMutedUntil?: number }> {
  const targetUid = (req.targetUid || "").trim();
  const reason = (req.reason || "").trim();
  if (!targetUid || !reason) {
    throw new FnError("invalid-argument", "targetUid and reason are required");
  }
  if (reporterUid === targetUid) {
    throw new FnError("invalid-argument", "Cannot report yourself");
  }

  const ts = nowMs(deps);
  const reportId = `rep_${ts}_${Math.floor((deps.rng ? deps.rng() : Math.random()) * 1e6)}`;

  let muted = false;
  let chatMutedUntil: number | undefined;

  await deps.fs.runTransaction(async (tx) => {
    const userPath = `users/${targetUid}`;
    const targetData = (await tx.get(userPath)) ?? {};
    const prevLog = Array.isArray(targetData.recentReportReporters)
      ? (targetData.recentReportReporters as Array<{ uid: string; at: number }>)
      : [];

    const recent = prevLog.filter((r) => ts - Number(r.at || 0) <= REPORT_WINDOW_MS);
    if (!recent.some((r) => r.uid === reporterUid)) {
      recent.push({ uid: reporterUid, at: ts });
    }

    const patch: Data = {
      recentReportReporters: recent,
      reportCount: Number(targetData.reportCount || 0) + 1,
    };

    if (recent.length >= REPORT_MUTE_THRESHOLD) {
      chatMutedUntil = ts + MUTE_DURATION_MS;
      patch.chatMutedUntil = chatMutedUntil;
      muted = true;
    }

    tx.set(`reports/${reportId}`, {
      id: reportId,
      reporterUid,
      targetUid,
      reason,
      context: req.context ?? null,
      messageId: req.messageId ?? null,
      createdAt: ts,
    });
    tx.set(userPath, patch, { merge: true });
  });

  return { reportId, muted, ...(chatMutedUntil ? { chatMutedUntil } : {}) };
}

export async function executeBlockUser(
  deps: Deps,
  uid: string,
  req: { targetUid: string },
): Promise<{ blocked: true; targetUid: string }> {
  const targetUid = (req.targetUid || "").trim();
  if (!targetUid) throw new FnError("invalid-argument", "targetUid is required");
  if (uid === targetUid) throw new FnError("invalid-argument", "Cannot block yourself");

  const ts = nowMs(deps);
  await deps.fs.runTransaction(async (tx) => {
    tx.set(`users/${uid}/blocked/${targetUid}`, {
      targetUid,
      blockedAt: ts,
    });
  });

  return { blocked: true, targetUid };
}

// ---------- Cloud Functions v2 Exports ----------

export const findRandomMatch = onCall(async (request) => {
  const uid = requireUid(request);
  return guard(() =>
    executeFindRandomMatch(realDeps(), uid, {
      contextKey: String(request.data?.contextKey ?? ""),
      language: String(request.data?.language ?? "tr"),
      username: typeof request.data?.username === "string" ? request.data.username : undefined,
    }),
  );
});

export const cleanupMatchChat = onValueUpdated(
  "/live_rooms/{roomId}/meta/status",
  async (event) => {
    const after = String(event.data.after.val() ?? "");
    if (after === "finished") {
      await executeCleanupMatchChat(realDeps(), event.params.roomId, after);
    }
  },
);

export const submitReport = onCall(async (request) => {
  const uid = requireUid(request);
  return guard(() =>
    executeSubmitReport(realDeps(), uid, {
      targetUid: String(request.data?.targetUid ?? ""),
      reason: String(request.data?.reason ?? ""),
      context: typeof request.data?.context === "string" ? request.data.context : undefined,
      messageId: typeof request.data?.messageId === "string" ? request.data.messageId : undefined,
    }),
  );
});

export const blockUser = onCall(async (request) => {
  const uid = requireUid(request);
  return guard(() =>
    executeBlockUser(realDeps(), uid, {
      targetUid: String(request.data?.targetUid ?? ""),
    }),
  );
});

export const sendDirectMessage = onCall(async (request) => {
  const uid = requireUid(request);
  return guard(() =>
    executeSendDirectMessage(realDeps(), uid, {
      recipientUid: String(request.data?.recipientUid ?? ""),
      ciphertext: String(request.data?.ciphertext ?? ""),
      senderName: typeof request.data?.senderName === "string" ? request.data.senderName : undefined,
    }),
  );
});

export const sendMatchChat = onCall(async (request) => {
  const uid = requireUid(request);
  return guard(() =>
    executeSendMatchChat(realDeps(), uid, {
      roomId: String(request.data?.roomId ?? ""),
      ciphertext: String(request.data?.ciphertext ?? ""),
      senderName: typeof request.data?.senderName === "string" ? request.data.senderName : undefined,
    }),
  );
});
