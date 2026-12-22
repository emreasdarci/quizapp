// firebase-admin adapters + callable error mapping.
import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";
import { Data, Deps, FnError, FsLike, FsTx, QueryFilter, RtdbLike } from "./types";

let app: admin.app.App | undefined;
function getApp(): admin.app.App {
  return (app ??= admin.apps.length ? admin.app() : admin.initializeApp());
}

export function firestoreAdapter(): FsLike {
  const db = getApp().firestore();
  return {
    async get(path) {
      const s = await db.doc(path).get();
      return s.exists ? (s.data() as Data) : undefined;
    },
    async query(collection, filters: QueryFilter[], limit) {
      let q: admin.firestore.Query = db.collection(collection);
      for (const [f, op, v] of filters) q = q.where(f, op, v);
      const snap = await q.limit(limit).get();
      return snap.docs.map((d) => ({ id: d.id, data: d.data() as Data }));
    },
    runTransaction(fn) {
      return db.runTransaction(async (t) => {
        const tx: FsTx = {
          get: async (p) => {
            const s = await t.get(db.doc(p));
            return s.exists ? (s.data() as Data) : undefined;
          },
          set: (p, d, o) => { t.set(db.doc(p), d, o?.merge ? { merge: true } : {}); },
        };
        return fn(tx);
      });
    },
  };
}

export function rtdbAdapter(): RtdbLike {
  const db = getApp().database();
  return {
    async get(path) { return (await db.ref(path).get()).val(); },
    async set(path, value) { await db.ref(path).set(value); },
    async update(path, values) { await db.ref(path).update(values); },
    async remove(path) { await db.ref(path).remove(); },
    async transaction(path, fn) {
      const r = await db.ref(path).transaction((c) => { const n = fn(c); return n === undefined ? undefined : n; });
      return { committed: r.committed, value: r.snapshot.val() };
    },
  };
}

export function realDeps(): Deps {
  return { fs: firestoreAdapter(), rtdb: rtdbAdapter() };
}

export function requireUid(request: { auth?: { uid: string } | null }): string {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "Sign-in required");
  return request.auth.uid;
}

/** Run business logic and convert FnError -> HttpsError. */
export async function guard<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (e) {
    if (e instanceof FnError) throw new HttpsError(e.code, e.message);
    if (e instanceof HttpsError) throw e;
    console.error(e);
    throw new HttpsError("internal", "Internal error");
  }
}
