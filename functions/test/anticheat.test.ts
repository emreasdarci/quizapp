import { test } from "node:test";
import assert from "node:assert/strict";
import * as crypto from "crypto";
import { MemoryFirestore, MemoryRtdb } from "../src/memoryStore";
import { executeUseJoker } from "../src/economyAndJokers";
import { handlePlayerDisconnect, executeCreateCustomRoom, executeJoinRoomByCode, executeSetPlayerReady } from "../src/customRooms";
import { executeFinalizeMatch } from "../src/rankAndLeaderboard";
import { handleAdMobSSV, AdMobKey } from "../src/admobSsv";
import { Deps, FnError, JOKER_COSTS } from "../src/types";

function mk(): { deps: Deps; fs: MemoryFirestore; rtdb: MemoryRtdb } {
  const fs = new MemoryFirestore();
  const rtdb = new MemoryRtdb();
  return { deps: { fs, rtdb, now: () => Date.UTC(2026, 11, 8, 12), rng: Math.random }, fs, rtdb };
}
const code = (e: unknown) => (e as FnError).code;

// ---------- 1. Race condition ----------
test("race: 2 concurrent useJoker with balance == cost -> exactly 1 succeeds, coins never negative", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: JOKER_COSTS.fifty_fifty, username: "a" });
  fs.seed("question_secrets/q1", { correctIndex: 2 });
  const req = { roomId: "room1", questionId: "q1", joker: "fifty_fifty" as const };
  const res = await Promise.allSettled([executeUseJoker(deps, "u1", req), executeUseJoker(deps, "u1", req)]);
  const ok = res.filter((r) => r.status === "fulfilled");
  const bad = res.filter((r) => r.status === "rejected") as PromiseRejectedResult[];
  assert.equal(ok.length, 1);
  assert.equal(bad.length, 1);
  assert.equal(code(bad[0].reason), "failed-precondition");
  assert.equal((await fs.get("users/u1"))!.coins, 0);
});

test("race: 10 concurrent different jokers with coins for only 2 -> coins never < 0", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 40 });
  fs.seed("question_secrets/q1", { correctIndex: 0 });
  const calls = [];
  for (let i = 0; i < 10; i++) calls.push(executeUseJoker(deps, "u1", { roomId: "r", questionId: `q${i}`, joker: "fifty_fifty" }));
  fs.seed("question_secrets/q0", { correctIndex: 0 });
  for (let i = 1; i < 10; i++) fs.seed(`question_secrets/q${i}`, { correctIndex: 1 });
  const res = await Promise.allSettled(calls);
  assert.equal(res.filter((r) => r.status === "fulfilled").length, 2);
  assert.equal((await fs.get("users/u1"))!.coins, 0);
});

test("same joker on same question cannot be bought twice even with plenty of coins", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 500 });
  fs.seed("question_secrets/q1", { correctIndex: 3 });
  const req = { roomId: "r", questionId: "q1", joker: "double_dip" as const };
  await executeUseJoker(deps, "u1", req);
  await assert.rejects(executeUseJoker(deps, "u1", req), (e) => code(e) === "failed-precondition");
  assert.equal((await fs.get("users/u1"))!.coins, 500 - JOKER_COSTS.double_dip);
});

test("insufficient coins rejected, balance untouched", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 19 });
  fs.seed("question_secrets/q1", { correctIndex: 1 });
  await assert.rejects(executeUseJoker(deps, "u1", { roomId: "r", questionId: "q1", joker: "fifty_fifty" }),
    (e) => code(e) === "failed-precondition");
  assert.equal((await fs.get("users/u1"))!.coins, 19);
});

// ---------- 2. fifty_fifty leak ----------
test("fifty_fifty: exactly 2 wrong indices, correctIndex never leaks (value or field)", async () => {
  for (let correct = 0; correct < 4; correct++) {
    for (let t = 0; t < 25; t++) {
      const { deps, fs } = mk();
      fs.seed("users/u1", { coins: 100 });
      fs.seed("question_secrets/q1", { correctIndex: correct });
      const r = await executeUseJoker(deps, "u1", { roomId: "r", questionId: "q1", joker: "fifty_fifty" });
      const el = r.eliminatedIndices!;
      assert.equal(el.length, 2);
      assert.notEqual(el[0], el[1]);
      for (const i of el) { assert.ok(Number.isInteger(i) && i >= 0 && i <= 3); assert.notEqual(i, correct); }
      const json = JSON.stringify(r);
      assert.ok(!/correct/i.test(json), `payload leaks correct*: ${json}`);
      assert.deepEqual(Object.keys(r).sort(), ["coinsLeft", "cost", "eliminatedIndices", "joker"]);
    }
  }
});

test("audience_hint: percentages sum to 100 and no correctIndex field", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 100 });
  fs.seed("question_secrets/q1", { correctIndex: 1 });
  const r = await executeUseJoker(deps, "u1", { roomId: "r", questionId: "q1", joker: "audience_hint" });
  assert.equal(r.percentages!.length, 4);
  assert.equal(r.percentages!.reduce((a, b) => a + b, 0), 100);
  assert.ok(!/correct/i.test(JSON.stringify(r)));
});

// ---------- 3. 1v1 disconnect ----------
async function setup1v1() {
  const { deps, fs, rtdb } = mk();
  fs.seed("users/a", { username: "A", coins: 0, rankPoints: 0 });
  fs.seed("users/b", { username: "B", coins: 0, rankPoints: 0 });
  for (let i = 0; i < 6; i++) fs.seed(`questions/q${i}`, { showId: "s1", textTr: "x", optionsTr: ["1", "2", "3", "4"] });
  const room = await executeCreateCustomRoom(deps, "a", { mode: "1v1_duel", showId: "s1", questionCount: 5, jokersEnabled: true });
  await executeJoinRoomByCode(deps, "b", { roomCode: room.roomCode });
  await executeSetPlayerReady(deps, "a", { roomId: room.roomId });
  const st = await executeSetPlayerReady(deps, "b", { roomId: room.roomId });
  assert.equal(st.started, true);
  return { deps, fs, rtdb, roomId: room.roomId };
}

test("1v1: opponent disconnect -> survivor not locked, finalizes and gets RP + coins", async () => {
  const { deps, fs, rtdb, roomId } = await setup1v1();
  const r = await handlePlayerDisconnect(deps, roomId, "b");
  assert.equal(r.action, "forfeit");
  assert.equal(await rtdb.get(`live_rooms/${roomId}/players/b/isOnline`), false);
  const meta = await rtdb.get(`live_rooms/${roomId}/meta`);
  assert.equal(meta.opponentLeft, true);
  assert.equal(meta.forfeitBy, "b");

  const res = await executeFinalizeMatch(deps, "a", { roomId });
  assert.equal(res.players.a.outcome, "forfeit_win");
  assert.ok(res.players.a.rpDelta > 0);
  const a = (await fs.get("users/a"))!;
  assert.ok(a.rankPoints > 0);
  assert.ok(a.coins > 0);
  assert.equal(res.winnerUid, "a");
  // idempotent: second call does not pay again
  const again = await executeFinalizeMatch(deps, "a", { roomId });
  assert.equal(again.alreadyFinalized, true);
  assert.equal((await fs.get("users/a"))!.coins, a.coins);
  // leaver gets no coins
  assert.equal((await fs.get("users/b"))!.coins, 0);
});

test("1v1: finalize without disconnect while match in progress is rejected (no free rewards)", async () => {
  const { deps, roomId } = await setup1v1();
  await assert.rejects(executeFinalizeMatch(deps, "a", { roomId }), (e) => code(e) === "failed-precondition");
});

// ---------- 4. AdMob SSV ----------
const { privateKey, publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "P-256" });
const pem = publicKey.export({ type: "spki", format: "pem" }).toString();
const keys: AdMobKey[] = [{ keyId: 1234, pem }];
const getKeys = async () => keys;
function signed(params: Record<string, string>, key = privateKey): string {
  const content = new URLSearchParams(params).toString();
  const sig = crypto.sign("sha256", Buffer.from(content), key).toString("base64")
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  return `${content}&signature=${sig}&key_id=1234`;
}

test("SSV: unsigned, garbage-signed, wrong-key and tampered requests -> 403, no coins granted", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 0 });
  const p = { ad_unit: "x", user_id: "u1", transaction_id: "t1", custom_data: "standard" };
  const other = crypto.generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey;
  const good = signed(p);
  const bad = [
    new URLSearchParams(p).toString(),
    `${new URLSearchParams(p)}&signature=AAAA&key_id=1234`,
    signed(p, other),
    good.replace("user_id=u1", "user_id=u2"),
    good.replace("key_id=1234", "key_id=9999"),
    "",
  ];
  for (const q of bad) assert.equal((await handleAdMobSSV(deps, q, getKeys)).status, 403, q);
  assert.equal((await fs.get("users/u1"))!.coins, 0);
  assert.equal(await fs.get("ad_rewards/t1"), undefined);
});

test("SSV: valid signature rewards once; duplicate transaction_id rejected (409), no double coins", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 0 });
  const q = signed({ ad_unit: "x", user_id: "u1", transaction_id: "t1", custom_data: "standard" });
  const first = await handleAdMobSSV(deps, q, getKeys);
  assert.equal(first.status, 200);
  const coinsAfter = (await fs.get("users/u1"))!.coins;
  assert.ok(coinsAfter > 0);
  const second = await handleAdMobSSV(deps, q, getKeys);
  assert.equal(second.status, 409);
  assert.equal(second.body.error, "already-exists");
  assert.equal((await fs.get("users/u1"))!.coins, coinsAfter);
});

test("SSV: daily limit exceeded -> 429 resource-exhausted; next UTC day resets", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 0 });
  let last = { status: 0, body: {} as any };
  for (let i = 0; i < 5; i++) {
    last = await handleAdMobSSV(deps, signed({ user_id: "u1", transaction_id: `t${i}`, custom_data: "standard" }), getKeys);
    assert.equal(last.status, 200);
  }
  const coins5 = (await fs.get("users/u1"))!.coins;
  const over = await handleAdMobSSV(deps, signed({ user_id: "u1", transaction_id: "t99", custom_data: "standard" }), getKeys);
  assert.equal(over.status, 429);
  assert.equal(over.body.error, "resource-exhausted");
  assert.equal((await fs.get("users/u1"))!.coins, coins5);
  assert.equal(await fs.get("ad_rewards/t99"), undefined);
  const tomorrow: Deps = { ...deps, now: () => Date.UTC(2026, 11, 9, 1) };
  const next = await handleAdMobSSV(tomorrow, signed({ user_id: "u1", transaction_id: "t100", custom_data: "standard" }), getKeys);
  assert.equal(next.status, 200);
});

test("SSV: concurrent identical transaction_id pays only once", async () => {
  const { deps, fs } = mk();
  fs.seed("users/u1", { coins: 0 });
  const q = signed({ user_id: "u1", transaction_id: "dup", custom_data: "standard" });
  const rs = await Promise.all([handleAdMobSSV(deps, q, getKeys), handleAdMobSSV(deps, q, getKeys)]);
  assert.deepEqual(rs.map((r) => r.status).sort(), [200, 409]);
});
