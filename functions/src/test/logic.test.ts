/** Unit tests for the server rules (no emulator needed): npm test */
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  checkCompletion,
  Completion,
  defaultName,
  levelById,
  LEVELS,
  minTapsFor,
  parseCompletion,
  previousWeekId,
  weekId,
  weeklyPrize,
} from "../logic.js";

const c = (over: Partial<Completion> = {}): Completion => ({
  levelId: "c01_l01",
  taps: 6,
  toolsUsed: 0,
  durationMs: 60_000,
  ...over,
});

describe("levels", () => {
  it("come from the game's level files, in play order, with par", () => {
    assert.equal(LEVELS.length, 10);
    assert.deepEqual(
      LEVELS.map((l) => l.index),
      [...Array(10).keys()],
    );
    assert.ok(LEVELS.every((l) => l.parTaps > 0));
    assert.equal(levelById("c01_l01")?.index, 0);
    assert.equal(levelById("nope"), undefined);
  });
});

describe("parseCompletion", () => {
  it("accepts a well-formed completion", () => {
    assert.deepEqual(parseCompletion(c()), c());
  });
  it("rejects bad input", () => {
    assert.throws(() => parseCompletion(null));
    assert.throws(() => parseCompletion({ ...c(), levelId: 7 }));
    assert.throws(() => parseCompletion({ ...c(), taps: -1 }));
    assert.throws(() => parseCompletion({ ...c(), taps: 2.5 }));
    assert.throws(() => parseCompletion({ ...c(), durationMs: "fast" }));
  });
});

describe("checkCompletion", () => {
  const first = levelById("c01_l01")!;
  const last = levelById("c01_l10")!;

  it("allows the next level and replays; not skipping ahead", () => {
    assert.equal(checkCompletion(c(), first, 0), null);
    assert.equal(checkCompletion(c({ levelId: last.id, taps: 60, durationMs: 200_000 }), last, 9), null);
    assert.equal(
      checkCompletion(c({ levelId: last.id, taps: 60, durationMs: 200_000 }), last, 3),
      "Finish the earlier levels first.",
    );
  });

  it("needs at least a third of par without tools", () => {
    const min = minTapsFor(last);
    assert.equal(min, Math.floor(last.parTaps / 3));
    const few = c({ levelId: last.id, taps: min - 1 });
    assert.equal(checkCompletion(few, last, 9), "Too few taps for this level.");
    assert.equal(checkCompletion({ ...few, toolsUsed: 1 }, last, 9), null);
  });

  it("needs 1.5 seconds per tap", () => {
    assert.equal(
      checkCompletion(c({ taps: 10, durationMs: 14_999 }), first, 0),
      "That was faster than possible.",
    );
    assert.equal(checkCompletion(c({ taps: 10, durationMs: 15_000 }), first, 0), null);
  });
});

describe("weeks", () => {
  it("uses ISO weeks starting on Monday (UTC)", () => {
    assert.equal(weekId(new Date("2026-12-06T23:59:59Z")), "2026-W49"); // Sunday
    assert.equal(weekId(new Date("2026-12-07T00:00:00Z")), "2026-W50"); // Monday
    assert.equal(weekId(new Date("2026-01-01T12:00:00Z")), "2026-W01");
    assert.equal(weekId(new Date("2027-01-01T12:00:00Z")), "2026-W53");
  });
  it("the Monday reset pays out the week that just ended", () => {
    assert.equal(previousWeekId(new Date("2026-12-07T00:00:05Z")), "2026-W49");
  });
});

describe("prizes and names", () => {
  it("pay the top 50 as in the plan", () => {
    assert.deepEqual(
      [1, 2, 3, 4, 5, 6, 10, 11, 50, 51].map(weeklyPrize),
      [2000, 1500, 1200, 900, 900, 600, 600, 200, 200, 0],
    );
  });
  it("give unnamed players a short default name", () => {
    assert.equal(defaultName("abcdef123"), "Player ABCD");
  });
});
