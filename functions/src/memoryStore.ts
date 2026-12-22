// In-memory FsLike / RtdbLike for unit tests (no emulator). Transactions are serialized,
// which gives the same isolation guarantee as Firestore's optimistic retry.
import { Data, FsLike, FsTx, QueryFilter, RtdbLike } from "./types";

const clone = <T>(v: T): T => (v === undefined ? v : JSON.parse(JSON.stringify(v)));

export class MemoryFirestore implements FsLike {
  docs = new Map<string, Data>();
  private chain: Promise<unknown> = Promise.resolve();

  seed(path: string, data: Data): void {
    this.docs.set(path, clone(data));
  }
  async get(path: string): Promise<Data | undefined> {
    return clone(this.docs.get(path));
  }
  async query(collection: string, filters: QueryFilter[], limit: number) {
    const out: Array<{ id: string; data: Data }> = [];
    const prefix = collection + "/";
    for (const [p, d] of this.docs) {
      if (!p.startsWith(prefix) || p.slice(prefix.length).includes("/")) continue;
      const ok = filters.every(([f, op, v]) =>
        op === "==" ? d[f] === v : Array.isArray(d[f]) && d[f].includes(v));
      if (ok) out.push({ id: p.slice(prefix.length), data: clone(d) });
      if (out.length >= limit) break;
    }
    return out;
  }
  runTransaction<T>(fn: (tx: FsTx) => Promise<T>): Promise<T> {
    const run = async (): Promise<T> => {
      const writes: Array<[string, Data, boolean]> = [];
      let wrote = false;
      const tx: FsTx = {
        get: async (p) => {
          if (wrote) throw new Error("Firestore transactions require all reads before writes");
          return clone(this.docs.get(p));
        },
        set: (p, d, o) => { wrote = true; writes.push([p, clone(d), !!o?.merge]); },
      };
      const result = await fn(tx);
      for (const [p, d, merge] of writes) {
        this.docs.set(p, merge ? { ...(this.docs.get(p) ?? {}), ...d } : d);
      }
      return result;
    };
    const p = this.chain.then(run, run);
    this.chain = p.catch(() => undefined);
    return p;
  }
}

export class MemoryRtdb implements RtdbLike {
  root: any = {};
  private parts(path: string) { return path.split("/").filter(Boolean); }
  private read(path: string): any {
    let cur = this.root;
    for (const k of this.parts(path)) {
      if (cur == null || typeof cur !== "object") return null;
      cur = cur[k];
    }
    return cur === undefined ? null : cur;
  }
  private write(path: string, value: any): void {
    const ps = this.parts(path);
    if (ps.length === 0) { this.root = value ?? {}; return; }
    let cur = this.root;
    for (let i = 0; i < ps.length - 1; i++) {
      if (cur[ps[i]] == null || typeof cur[ps[i]] !== "object") cur[ps[i]] = {};
      cur = cur[ps[i]];
    }
    const last = ps[ps.length - 1];
    if (value === null || value === undefined) delete cur[last]; else cur[last] = clone(value);
  }
  async get(path: string) { return clone(this.read(path)); }
  async set(path: string, value: any) { this.write(path, value); }
  async update(path: string, values: Record<string, any>) {
    for (const [k, v] of Object.entries(values)) this.write(`${path}/${k}`, v);
  }
  async remove(path: string) { this.write(path, null); }
  async transaction(path: string, fn: (c: any) => any) {
    const next = fn(clone(this.read(path)));
    if (next === undefined) return { committed: false, value: this.read(path) };
    this.write(path, next);
    return { committed: true, value: clone(next) };
  }
}
