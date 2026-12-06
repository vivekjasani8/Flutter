/**
 * The Functions' Firestore work (recordCompletion, payWeeklyPrizes,
 * claimInbox) against the local Firestore emulator:
 *
 *   npm run test:emulator
 */
import assert from "node:assert/strict";
import { after, beforeEach, describe, it } from "node:test";

import { deleteApp, initializeApp } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";

import { levelById } from "../logic.js";
import {
  claimInbox,
  CompletionError,
  payWeeklyPrizes,
  recordCompletion,
} from "../store.js";

const projectId = "demo-beadbloom";
const app = initializeApp({ projectId }, "functions-test");
const db = getFirestore(app);
const now = new Date("2026-12-06T10:00:00Z"); // week 2026-W49

after(() => deleteApp(app));

beforeEach(async () => {
  const host = process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080";
  await fetch(
    `http://${host}/emulator/v1/projects/${projectId}/databases/(default)/documents`,
    { method: "DELETE" },
  );
});

const done = (levelId: string, over = {}) => ({
  levelId,
  taps: 20,
  toolsUsed: 0,
  durationMs: 120_000,
  ...over,
});

describe("completeLevel", () => {
  it("a first clear counts on both leaderboards", async () => {
    const r = await recordCompletion(db, "alice", done("c01_l01"), now);
    assert.deepEqual(r, {
      firstClear: true,
      totalLevels: 1,
      levelReached: 1,
      weeklyScore: 1,
    });
    const weekly = await db.doc("leaderboards/weekly_2026-W49/entries/alice").get();
    assert.equal(weekly.data()?.score, 1);
    assert.equal(weekly.data()?.name, "Player ALIC");
    const allTime = await db.doc("leaderboards/allTime/entries/alice").get();
    assert.equal(allTime.data()?.score, 1);
    const user = await db.doc("users/alice").get();
    assert.deepEqual(user.data()?.completed, { c01_l01: true });
  });

  it("a replay is fine but doesn't count again", async () => {
    await recordCompletion(db, "alice", done("c01_l01"), now);
    const r = await recordCompletion(db, "alice", done("c01_l01"), now);
    assert.equal(r.firstClear, false);
    assert.equal(r.totalLevels, 1);
    const weekly = await db.doc("leaderboards/weekly_2026-W49/entries/alice").get();
    assert.equal(weekly.data()?.score, 1);
  });

  it("keeps the player's summary written by the app", async () => {
    await db.doc("users/alice").set({ coins: 640, displayName: "Alice" });
    await recordCompletion(db, "alice", done("c01_l01"), now);
    const user = await db.doc("users/alice").get();
    assert.equal(user.data()?.coins, 640);
    const allTime = await db.doc("leaderboards/allTime/entries/alice").get();
    assert.equal(allTime.data()?.name, "Alice");
  });

  it("refuses skipping ahead, impossible speed, and too few taps", async () => {
    await assert.rejects(
      recordCompletion(db, "alice", done("c01_l05"), now),
      (e: unknown) => e instanceof CompletionError && /earlier levels/.test(e.message),
    );
    await assert.rejects(
      recordCompletion(db, "alice", done("c01_l01", { durationMs: 1000 }), now),
      /faster than possible/,
    );
    await db.doc("users/alice").set({ levelReached: 9 });
    const last = levelById("c01_l10")!;
    const few = done(last.id, { taps: 2, durationMs: 60_000 });
    await assert.rejects(recordCompletion(db, "alice", few, now), /Too few taps/);
    const withTool = await recordCompletion(db, "alice", { ...few, toolsUsed: 1 }, now);
    assert.equal(withTool.firstClear, true);
    assert.equal(withTool.levelReached, 10);
  });
});

describe("weekly prizes", () => {
  async function entry(uid: string, score: number, minute: number) {
    await db.doc(`leaderboards/weekly_2026-W49/entries/${uid}`).set({
      name: uid,
      score,
      updatedAt: Timestamp.fromDate(new Date(Date.UTC(2026, 11, 5, 0, minute))),
    });
  }

  it("pay the top places into inboxes, once; ties go to who got there first", async () => {
    await entry("carol", 7, 30);
    await entry("alice", 9, 10);
    await entry("bob", 7, 20); // same score as carol, but earlier
    assert.equal(await payWeeklyPrizes(db, "2026-W49"), 3);
    const prize = async (uid: string) =>
      (await db.doc(`users/${uid}/inbox/weekly_2026-W49`).get()).data();
    assert.equal((await prize("alice"))?.coins, 2000);
    assert.equal((await prize("bob"))?.rank, 2);
    assert.equal((await prize("carol"))?.coins, 1200);

    // Running the reset again must not pay (or reset) anything.
    await claimInbox(db, "alice");
    assert.equal(await payWeeklyPrizes(db, "2026-W49"), 0);
    assert.equal((await prize("alice"))?.claimed, true);
  });

  it("claimInbox hands out each prize once", async () => {
    await entry("alice", 9, 10);
    await payWeeklyPrizes(db, "2026-W49");
    const first = await claimInbox(db, "alice");
    assert.equal(first.coins, 2000);
    assert.equal(first.items.length, 1);
    const again = await claimInbox(db, "alice");
    assert.equal(again.coins, 0);
    assert.deepEqual(await claimInbox(db, "nobody"), { coins: 0, items: [] });
  });

  it("an empty week pays nothing", async () => {
    assert.equal(await payWeeklyPrizes(db, "2026-W01"), 0);
  });
});
