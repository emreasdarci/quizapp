import test from "node:test";
import assert from "node:assert/strict";
import { MemoryFirestore, MemoryRtdb } from "../src/memoryStore";
import {
  executeBlockUser,
  executeCleanupMatchChat,
  executeFindRandomMatch,
  executeSendDirectMessage,
  executeSendMatchChat,
  executeSubmitReport,
} from "../src/socialAndMatch";
import { Deps } from "../src/types";

function makeDeps(now = 1_700_000_000_000): { deps: Deps; fs: MemoryFirestore; rtdb: MemoryRtdb } {
  const fs = new MemoryFirestore();
  const rtdb = new MemoryRtdb();
  return { deps: { fs, rtdb, now: () => now, rng: () => 0.42 }, fs, rtdb };
}

test("findRandomMatch pairs two unblocked players in same contextKey & language", async () => {
  const { deps, rtdb } = makeDeps();
  const r1 = await executeFindRandomMatch(deps, "u1", {
    contextKey: "show_breaking_bad",
    language: "tr",
    username: "Alice",
  });
  assert.equal(r1.status, "waiting");

  const r2 = await executeFindRandomMatch(deps, "u2", {
    contextKey: "show_breaking_bad",
    language: "tr",
    username: "Bob",
  });
  assert.equal(r2.status, "matched");
  assert.ok(r2.roomId);

  const meta = await rtdb.get(`live_rooms/${r2.roomId}/meta`);
  assert.equal(meta.status, "playing");
  assert.equal(meta.mode, "1v1_duel");
});

test("blocked users never match and cannot DM each other", async () => {
  const { deps } = makeDeps();
  await executeBlockUser(deps, "u1", { targetUid: "u2" });

  await executeFindRandomMatch(deps, "u1", { contextKey: "cat_komedi", language: "tr" });
  const r2 = await executeFindRandomMatch(deps, "u2", { contextKey: "cat_komedi", language: "tr" });
  assert.equal(r2.status, "waiting");

  await assert.rejects(
    () => executeSendDirectMessage(deps, "u1", { recipientUid: "u2", ciphertext: "enc_hello" }),
    (e: any) => e.code === "permission-denied",
  );
  await assert.rejects(
    () => executeSendDirectMessage(deps, "u2", { recipientUid: "u1", ciphertext: "enc_hi" }),
    (e: any) => e.code === "permission-denied",
  );
});

test("cleanupMatchChat deletes ephemeral room chat while direct_chats stay persistent", async () => {
  const { deps, rtdb } = makeDeps();
  await executeFindRandomMatch(deps, "u1", { contextKey: "cat_drama", language: "en" });
  const matched = await executeFindRandomMatch(deps, "u2", { contextKey: "cat_drama", language: "en" });
  const roomId = matched.roomId!;

  await executeSendMatchChat(deps, "u1", { roomId, ciphertext: "enc_gg" });
  const dm = await executeSendDirectMessage(deps, "u1", { recipientUid: "u2", ciphertext: "enc_persist" });

  const preChat = await rtdb.get(`live_rooms/${roomId}/chat`);
  assert.ok(preChat && Object.keys(preChat).length === 1);

  const clean = await executeCleanupMatchChat(deps, roomId, "finished");
  assert.equal(clean.cleaned, true);
  assert.equal(await rtdb.get(`live_rooms/${roomId}/chat`), null);

  const savedDm = await rtdb.get(`direct_chats/${dm.chatId}/messages/${dm.messageId}`);
  assert.equal(savedDm.ciphertext, "enc_persist");
});

test("submitReport triggers temporary chatMutedUntil after 3 distinct reporters", async () => {
  const { deps } = makeDeps();
  const r1 = await executeSubmitReport(deps, "r1", { targetUid: "toxic", reason: "abuse" });
  assert.equal(r1.muted, false);
  const r2 = await executeSubmitReport(deps, "r2", { targetUid: "toxic", reason: "abuse" });
  assert.equal(r2.muted, false);
  const r3 = await executeSubmitReport(deps, "r3", { targetUid: "toxic", reason: "spam" });
  assert.equal(r3.muted, true);
  assert.ok(r3.chatMutedUntil && r3.chatMutedUntil > 1_700_000_000_000);

  await assert.rejects(
    () => executeSendDirectMessage(deps, "toxic", { recipientUid: "r1", ciphertext: "enc_msg" }),
    (e: any) => e.code === "permission-denied",
  );
});
