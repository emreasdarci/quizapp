// Shared types, constants and storage abstractions.
// Pure business logic depends ONLY on FsLike / RtdbLike, so it can be unit-tested
// with the in-memory implementations in memoryStore.ts (no emulator needed).

export type Data = Record<string, any>;

export type FnErrorCode =
  | "unauthenticated"
  | "invalid-argument"
  | "failed-precondition"
  | "permission-denied"
  | "not-found"
  | "already-exists"
  | "resource-exhausted"
  | "internal";

/** Business error. Callables map it to HttpsError, SSV maps it to HTTP status. */
export class FnError extends Error {
  constructor(public code: FnErrorCode, message: string) {
    super(message);
    this.name = "FnError";
  }
}

export const HTTP_STATUS: Record<FnErrorCode, number> = {
  unauthenticated: 401,
  "invalid-argument": 400,
  "failed-precondition": 412,
  "permission-denied": 403,
  "not-found": 404,
  "already-exists": 409,
  "resource-exhausted": 429,
  internal: 500,
};

// ---------- Storage abstraction ----------
export interface FsTx {
  get(path: string): Promise<Data | undefined>;
  set(path: string, data: Data, opts?: { merge?: boolean }): void;
}
export type QueryFilter = [field: string, op: "==" | "array-contains", value: unknown];
export interface FsLike {
  runTransaction<T>(fn: (tx: FsTx) => Promise<T>): Promise<T>;
  get(path: string): Promise<Data | undefined>;
  query(collection: string, filters: QueryFilter[], limit: number): Promise<Array<{ id: string; data: Data }>>;
}
export interface RtdbLike {
  get(path: string): Promise<any>;
  set(path: string, value: any): Promise<void>;
  /** Multi-path update; keys are relative paths from `path`. */
  update(path: string, values: Record<string, any>): Promise<void>;
  remove(path: string): Promise<void>;
  transaction(path: string, fn: (current: any) => any): Promise<{ committed: boolean; value: any }>;
}
export interface Deps {
  fs: FsLike;
  rtdb: RtdbLike;
  now?: () => number;
  rng?: () => number;
}

// ---------- Jokers ----------
export type JokerType = "fifty_fifty" | "double_dip" | "skip_keep_streak" | "audience_hint";
export const JOKER_COSTS: Record<JokerType, number> = {
  fifty_fifty: 20,
  double_dip: 25,
  skip_keep_streak: 30,
  audience_hint: 15,
};
export const JOKER_TYPES = Object.keys(JOKER_COSTS) as JokerType[];

export interface UseJokerRequest {
  roomId: string;
  questionId: string;
  joker: JokerType;
}
/** NEVER contains correctIndex. */
export interface UseJokerResponse {
  joker: JokerType;
  cost: number;
  coinsLeft: number;
  eliminatedIndices?: [number, number];
  percentages?: [number, number, number, number];
  secondChance?: boolean;
  streakShield?: boolean;
}

// ---------- Rooms ----------
export type RoomMode = "1v1_duel" | "party_room";
export type RoomStatus = "lobby" | "playing" | "finished";
export const MAX_PLAYERS: Record<RoomMode, number> = { "1v1_duel": 2, party_room: 12 };
export const QUESTION_COUNTS = [5, 10, 15];

export interface CreateRoomRequest {
  mode: RoomMode;
  categoryKey?: string;
  showId?: string;
  questionCount: number;
  jokersEnabled: boolean;
}

// ---------- Rank ----------
export const LEAGUES = ["FigÃ¼ran", "YardÄ±mcÄ± Oyuncu", "BaÅŸrol", "YÃ¶netmen", "YÄ±ldÄ±z", "Efsane"] as const;
export type League = (typeof LEAGUES)[number];
export const LEAGUE_THRESHOLDS: Record<League, number> = {
  "FigÃ¼ran": 0,
  "YardÄ±mcÄ± Oyuncu": 100,
  "BaÅŸrol": 300,
  "YÃ¶netmen": 700,
  "YÄ±ldÄ±z": 1500,
  "Efsane": 3500,
};

// ---------- Ads ----------
export const DAILY_AD_LIMIT = 5;
export const STANDARD_AD_REWARD_COINS = 20;

