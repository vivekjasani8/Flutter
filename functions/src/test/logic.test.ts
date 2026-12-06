/** Unit tests for the server rules (no emulator needed): npm test */
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, it } from "node:test";

import {
  checkCompletion,
  Completion,
  defaultName,
  levelById,
  LEVELS,
  localDayKey,
  MAX_TZ_OFFSET,
  MIN_TZ_OFFSET,
  minTapsFor,
  needsReminder,
  parseCompletion,
  parseReminder,
  previousWeekId,
  reminderOffsetRanges,
  startOfHour,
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
    // lib/test → assets/levels/index.json, the order the app plays them in.
    const index = JSON.parse(
      readFileSync(
        join(__dirname, "..", "..", "..", "assets", "levels", "index.json"),
        "utf8",
      ),
    ) as { levels: string[] };
    assert.deepEqual(
      LEVELS.map((l) => `${l.id}.json`),
      index.levels,
    );
    assert.deepEqual(
      LEVELS.map((l) => l.index),
      [...index.levels.keys()],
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

describe("daily reminders", () => {
  const at = (iso: string) => new Date(iso);
  const local = (hourUtc: number, offset: number) =>
    (((hourUtc * 60 + offset) % 1440) + 1440) % 1440;

  it("reach the time zones where it is 18:00 to 19:00", () => {
    // 13:00 UTC is 18:30 in India.
    assert.deepEqual(reminderOffsetRanges(at("2026-12-06T13:00:00Z")), [
      [300, 360],
    ]);
    // 00:00 UTC is 18:00 the day before in UTC−6.
    assert.deepEqual(reminderOffsetRanges(at("2026-12-07T00:00:00Z")), [
      [-360, -300],
    ]);
    // 06:00 UTC: 18:00 in both UTC+12 and UTC−12 (a day apart).
    assert.deepEqual(reminderOffsetRanges(at("2026-12-06T06:00:00Z")), [
      [-720, -660],
      [720, 780],
    ]);
    // 04:00 UTC: UTC+14 (Kiribati) and UTC−10 (Hawaii).
    assert.deepEqual(reminderOffsetRanges(at("2026-12-06T04:00:00Z")), [
      [-600, -540],
      [840, 841],
    ]);
  });

  it("reach every time zone exactly once a day", () => {
    for (let offset = MIN_TZ_OFFSET; offset <= MAX_TZ_OFFSET; offset += 15) {
      const hours = [];
      for (let h = 0; h < 24; h++) {
        const t = at(`2026-12-06T${String(h).padStart(2, "0")}:00:00Z`);
        if (reminderOffsetRanges(t).some(([lo, hi]) => offset >= lo && offset < hi)) {
          hours.push(h);
        }
      }
      assert.equal(hours.length, 1, `offset ${offset}`);
      const minutes = local(hours[0], offset);
      assert.ok(minutes >= 18 * 60 && minutes < 19 * 60, `offset ${offset}`);
    }
  });

  it("go to players who haven't opened the game today", () => {
    const t = at("2026-12-06T13:00:00Z");
    assert.equal(localDayKey(t, 330), "2026-12-06");
    assert.equal(localDayKey(at("2026-12-07T00:00:00Z"), -360), "2026-12-06");
    const r = { fid: "f", tzOffset: 330, playedDay: "2026-12-06" };
    assert.equal(needsReminder(r, t), false);
    assert.equal(needsReminder({ ...r, playedDay: "2026-12-05" }, t), true);
  });

  it("use the hour the run was scheduled for", () => {
    assert.equal(
      startOfHour(at("2026-12-06T13:00:07.250Z")).toISOString(),
      "2026-12-06T13:00:00.000Z",
    );
  });

  it("skip malformed documents", () => {
    assert.equal(parseReminder({ fid: "", tzOffset: 0, playedDay: "x" }), null);
    assert.equal(parseReminder({ fid: "f", tzOffset: 1.5, playedDay: "x" }), null);
    assert.equal(parseReminder({ fid: "f", tzOffset: 0 }), null);
    assert.equal(parseReminder({ token: "t", tzOffset: 0, playedDay: "x" }), null);
    assert.deepEqual(parseReminder({ fid: "f", tzOffset: -300, playedDay: "d" }), {
      fid: "f",
      tzOffset: -300,
      playedDay: "d",
    });
  });
});
