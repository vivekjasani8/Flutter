/**
 * Pure rules for the server: what counts as a believable level completion,
 * ISO week ids for the weekly leaderboard, and weekly prize amounts.
 * No Firebase here, so it is quick to unit-test.
 */
import levels from "./levels.json";

export interface LevelInfo {
  id: string;
  /** Position in play order (0-based). */
  index: number;
  parTaps: number;
}

/** The levels the app ships, generated from assets/levels at build time. */
export const LEVELS: readonly LevelInfo[] = levels;

export function levelById(id: string): LevelInfo | undefined {
  return LEVELS.find((l) => l.id === id);
}

/** A level completion as the app reports it. */
export interface Completion {
  levelId: string;
  /** Placements (lifting and putting down don't count). */
  taps: number;
  toolsUsed: number;
  /** Time spent in the level. */
  durationMs: number;
}

const MAX_INT = 1_000_000_000;

function intField(data: Record<string, unknown>, key: string): number {
  const v = data[key];
  if (typeof v !== "number" || !Number.isInteger(v) || v < 0 || v > MAX_INT) {
    throw new Error(`"${key}" must be a whole number of 0 or more.`);
  }
  return v;
}

/** Reads a completion sent by the app. Throws an Error for bad input. */
export function parseCompletion(data: unknown): Completion {
  if (typeof data !== "object" || data === null) {
    throw new Error("Send an object.");
  }
  const d = data as Record<string, unknown>;
  if (typeof d.levelId !== "string" || d.levelId.length > 64) {
    throw new Error('"levelId" must be a level id.');
  }
  return {
    levelId: d.levelId,
    taps: intField(d, "taps"),
    toolsUsed: intField(d, "toolsUsed"),
    durationMs: intField(d, "durationMs"),
  };
}

/** A person needs at least this long per placement (docs/PLAN.md). */
export const MIN_MS_PER_TAP = 1500;

/**
 * Fewest taps that are believable without tools: a third of par. (Par is
 * the greedy bot's taps plus 10%; a person can beat the bot, but not by
 * that much.) Tools can finish many cells at once, so they lift this.
 */
export function minTapsFor(level: LevelInfo): number {
  return Math.max(1, Math.floor(level.parTaps / 3));
}

/**
 * Why a completion isn't believable, or null when it is.
 * [levelReached] is how many levels the player has opened up to now: a
 * player may finish the next level or replay an earlier one, not skip.
 */
export function checkCompletion(
  c: Completion,
  level: LevelInfo,
  levelReached: number,
): string | null {
  if (level.index > levelReached) return "Finish the earlier levels first.";
  if (c.toolsUsed === 0 && c.taps < minTapsFor(level)) {
    return "Too few taps for this level.";
  }
  if (c.durationMs < c.taps * MIN_MS_PER_TAP) {
    return "That was faster than possible.";
  }
  return null;
}

/** ISO 8601 week id, e.g. "2026-W49" (weeks start on Monday, UTC). */
export function weekId(now: Date): string {
  const d = new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()),
  );
  const day = d.getUTCDay() || 7; // Monday 1 … Sunday 7
  d.setUTCDate(d.getUTCDate() + 4 - day); // the Thursday of this week
  const yearStart = Date.UTC(d.getUTCFullYear(), 0, 1);
  const week = Math.ceil(((d.getTime() - yearStart) / 86_400_000 + 1) / 7);
  return `${d.getUTCFullYear()}-W${String(week).padStart(2, "0")}`;
}

/** The week before [now]'s week (the one the Monday reset pays out). */
export function previousWeekId(now: Date): string {
  return weekId(new Date(now.getTime() - 7 * 86_400_000));
}

/** How many places win a weekly prize. */
export const PRIZE_PLACES = 50;

/** Weekly prize for a 1-based rank (docs/PLAN.md → Economy). */
export function weeklyPrize(rank: number): number {
  if (rank === 1) return 2000;
  if (rank === 2) return 1500;
  if (rank === 3) return 1200;
  if (rank <= 5) return 900;
  if (rank <= 10) return 600;
  if (rank <= PRIZE_PLACES) return 200;
  return 0;
}

/** The name shown on leaderboards until the player picks one. */
export function defaultName(uid: string): string {
  return `Player ${uid.slice(0, 4).toUpperCase()}`;
}
