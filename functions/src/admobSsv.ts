import * as crypto from "crypto";
import { onRequest } from "firebase-functions/v2/https";
import { realDeps } from "./adapters";
import { Data, DAILY_AD_LIMIT, Deps, FnError, HTTP_STATUS, STANDARD_AD_REWARD_COINS } from "./types";

export interface AdMobKey { keyId: number | string; pem: string }

const KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";
let keyCache: { at: number; keys: AdMobKey[] } | undefined;

export async function fetchAdMobKeys(): Promise<AdMobKey[]> {
  if (keyCache && Date.now() - keyCache.at < 6 * 3600_000) return keyCache.keys;
  const res = await fetch(KEYS_URL);
  if (!res.ok) throw new Error(`AdMob keys fetch failed: ${res.status}`);
  const json = (await res.json()) as { keys: AdMobKey[] };
  keyCache = { at: Date.now(), keys: json.keys };
  return json.keys;
}

function b64urlToBuf(s: string): Buffer {
  return Buffer.from(s.replace(/-/g, "+").replace(/_/g, "/"), "base64");
}

/**
 * Pure ECDSA (SHA-256, DER signature) verification per Google's SSV spec.
 * `rawQuery` is the original query string (no leading '?'), with `signature` and `key_id`
 * as the LAST two parameters. Returns false for missing/malformed/invalid signatures.
 */
export function verifyAdMobSignature(rawQuery: string, keys: AdMobKey[]): boolean {
  try {
    const q = rawQuery.replace(/^\?/, "");
    const idx = q.indexOf("&signature=");
    if (idx < 0) return false;
    const content = q.slice(0, idx);
    const rest = new URLSearchParams(q.slice(idx + 1));
    const signature = rest.get("signature");
    const keyId = rest.get("key_id");
    if (!signature || !keyId) return false;
    const key = keys.find((k) => String(k.keyId) === keyId);
    if (!key) return false;
    return crypto.verify("sha256", Buffer.from(content), key.pem, b64urlToBuf(signature));
  } catch {
    return false;
  }
}

export function utcDate(ms: number): string {
  return new Date(ms).toISOString().slice(0, 10);
}

export type AdRewardKind = "standard" | "double_match_reward";

export function parseCustomData(raw: string | undefined): { kind: AdRewardKind; roomId?: string } {
  if (!raw || raw === "standard") return { kind: "standard" };
  const m = /^double_match_reward(?::|=)([A-Za-z0-9_-]{1,128})$/.exec(raw);
  if (m) return { kind: "double_match_reward", roomId: m[1] };
  if (raw === "double_match_reward") throw new FnError("invalid-argument", "roomId required for double_match_reward");
  throw new FnError("invalid-argument", "Unknown custom_data");
}

/** Pure reward logic (signature already verified). Replay + daily cap + 2x match reward. */
export async function processAdReward(deps: Deps, params: Record<string, string>) {
  const now = (deps.now ?? Date.now)();
  const uid = params.user_id;
  const tid = params.transaction_id;
  if (!uid || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) throw new FnError("invalid-argument", "user_id missing");
  if (!tid || !/^[A-Za-z0-9_-]{1,200}$/.test(tid)) throw new FnError("invalid-argument", "transaction_id missing");
  const { kind, roomId } = parseCustomData(params.custom_data);
  const today = utcDate(now);

  return deps.fs.runTransaction(async (tx) => {
    const replay = await tx.get(`ad_rewards/${tid}`);
    const user = await tx.get(`users/${uid}`);
    const match = kind === "double_match_reward" ? await tx.get(`match_results/${roomId}`) : undefined;

    if (replay) throw new FnError("already-exists", "Duplicate transaction_id");
    if (!user) throw new FnError("not-found", "User not found");
    if (user.isBanned === true) throw new FnError("permission-denied", "Account banned");
    const count = user.lastAdDate === today && typeof user.dailyAdCount === "number" ? user.dailyAdCount : 0;
    if (count >= DAILY_AD_LIMIT) throw new FnError("resource-exhausted", "Daily ad limit reached");

    let coins = STANDARD_AD_REWARD_COINS;
    if (kind === "double_match_reward") {
      const mine = (match as Data | undefined)?.players?.[uid];
      if (!mine) throw new FnError("failed-precondition", "No finalized match for this user");
      if (match!.doubleClaimed?.[uid]) throw new FnError("already-exists", "2x reward already claimed");
      coins = mine.coinsAwarded;
      tx.set(`match_results/${roomId}`, { doubleClaimed: { ...(match!.doubleClaimed ?? {}), [uid]: true } }, { merge: true });
    }
    const newCoins = (typeof user.coins === "number" ? user.coins : 0) + coins;
    tx.set(`users/${uid}`, { coins: newCoins, dailyAdCount: count + 1, lastAdDate: today }, { merge: true });
    tx.set(`ad_rewards/${tid}`, { uid, kind, roomId: roomId ?? null, coins, at: now, adUnit: params.ad_unit ?? null });
    return { uid, kind, coinsGranted: coins, coins: newCoins, dailyAdCount: count + 1 };
  });
}

/** Full SSV pipeline -> {status, body}. Unsigned/invalid signature => 403 before any DB access. */
export async function handleAdMobSSV(
  deps: Deps, rawQuery: string, getKeys: () => Promise<AdMobKey[]> = fetchAdMobKeys,
): Promise<{ status: number; body: Data }> {
  let keys: AdMobKey[];
  try { keys = await getKeys(); } catch { return { status: 503, body: { error: "keys-unavailable" } }; }
  if (!verifyAdMobSignature(rawQuery, keys)) return { status: 403, body: { error: "invalid-signature" } };
  const params: Record<string, string> = {};
  new URLSearchParams(rawQuery.replace(/^\?/, "")).forEach((v, k) => { params[k] = v; });
  try {
    const r = await processAdReward(deps, params);
    return { status: 200, body: { ok: true, ...r } };
  } catch (e) {
    if (e instanceof FnError) return { status: HTTP_STATUS[e.code], body: { error: e.code, message: e.message } };
    console.error(e);
    return { status: 500, body: { error: "internal" } };
  }
}

export const verifyAdMobSSV = onRequest({ region: "europe-west1" }, async (req, res) => {
  if (req.method !== "GET") { res.status(405).send("Method Not Allowed"); return; }
  const rawQuery = req.url.includes("?") ? req.url.slice(req.url.indexOf("?") + 1) : "";
  const out = await handleAdMobSSV(realDeps(), rawQuery);
  res.status(out.status).json(out.body);
});
