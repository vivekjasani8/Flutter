/**
 * The Functions' Firestore work (recordCompletion, payWeeklyPrizes,
 * claimInbox, sendReminders, deleteAccount) against the local Firestore
 * emulator:
 *
 *   npm run test:emulator
 */
import assert from "node:assert/strict";
import { after, beforeEach, describe, it } from "node:test";

import { deleteApp, initializeApp } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";

import type { BatchResponse, FidMessage } from "firebase-admin/messaging";

import { levelById } from "../logic.js";
import {
  AccountRemover,
  claimInbox,
  CompletionError,
  deleteAccount,
  Messenger,
  payWeeklyPrizes,
  recordCompletion,
  sendReminders,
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

/** Pretends to be FCM: installations starting with "gone" were removed. */
class FakeMessenger implements Messenger {
  sent: FidMessage[] = [];

  async sendEach(messages: FidMessage[]): Promise<BatchResponse> {
    this.sent.push(...messages);
    const responses = messages.map((m) =>
      m.fid.startsWith("gone")
        ? {
            success: false,
            error: {
              code: "messaging/installation-id-not-registered",
              message: "gone",
            },
          }
        : { success: true, messageId: `id-${m.fid}` },
    );
    return {
      responses,
      successCount: responses.filter((r) => r.success).length,
      failureCount: responses.filter((r) => !r.success).length,
    } as BatchResponse;
  }
}

describe("dailyReminder", () => {
  // 13:00 UTC: 18:30 in India (+330), 08:00 in New York (-300).
  const at = new Date("2026-12-06T13:00:00Z");

  async function reminder(
    uid: string,
    tzOffset: number,
    playedDay: string,
    fid = `${uid}-phone`,
  ) {
    await db.doc(`reminders/${uid}`).set({
      fid,
      tzOffset,
      playedDay,
      updatedAt: Timestamp.fromDate(at),
    });
  }

  it("reaches players at 18:00 to 19:00 who haven't played today", async () => {
    await reminder("asha", 330, "2026-12-05");
    await reminder("ravi", 330, "2026-12-06"); // already played today
    await reminder("nick", -300, "2026-12-05"); // morning in New York
    await reminder("kamal", 345, "2026-12-01"); // Nepal, 18:45
    const fcm = new FakeMessenger();
    assert.deepEqual(await sendReminders(db, fcm, at), { sent: 2, removed: 0 });
    assert.deepEqual(fcm.sent.map((m) => m.fid).sort(), [
      "asha-phone",
      "kamal-phone",
    ]);
    const m = fcm.sent[0];
    assert.equal(m.notification?.title, "Your daily puzzle is ready");
    assert.deepEqual(m.data, { route: "/daily" });
    assert.equal(m.android?.notification?.channelId, "daily_reminder");
  });

  it("forgets phones the app was removed from", async () => {
    await reminder("gone", 330, "2026-12-05");
    await reminder("asha", 330, "2026-12-05");
    const fcm = new FakeMessenger();
    assert.deepEqual(await sendReminders(db, fcm, at), { sent: 1, removed: 1 });
    assert.equal((await db.doc("reminders/gone").get()).exists, false);
    assert.equal((await db.doc("reminders/asha").get()).exists, true);
  });

  it("one reminder per phone: an older account's copy is dropped", async () => {
    await reminder("old", 330, "2026-12-01", "phone"); // stale
    await reminder("new", 330, "2026-12-06", "phone"); // played today
    await reminder("old2", 330, "2026-12-01", "tablet");
    await reminder("new2", 330, "2026-12-05", "tablet");
    const fcm = new FakeMessenger();
    assert.deepEqual(await sendReminders(db, fcm, at), { sent: 1, removed: 2 });
    assert.deepEqual(
      fcm.sent.map((m) => m.fid),
      ["tablet"],
    );
    assert.equal((await db.doc("reminders/old").get()).exists, false);
    assert.equal((await db.doc("reminders/old2").get()).exists, false);
    assert.equal((await db.doc("reminders/new").get()).exists, true);
  });

  it("nobody to remind", async () => {
    const fcm = new FakeMessenger();
    assert.deepEqual(await sendReminders(db, fcm, at), { sent: 0, removed: 0 });
    assert.equal(fcm.sent.length, 0);
  });
});

/** Pretends to be Firebase Auth. */
class FakeAuth implements AccountRemover {
  users = new Set(["alice", "bob"]);
  deleted: string[] = [];

  async deleteUser(uid: string): Promise<void> {
    if (!this.users.delete(uid)) {
      throw Object.assign(new Error("no user"), { code: "auth/user-not-found" });
    }
    this.deleted.push(uid);
  }
}

describe("deleteAccount", () => {
  const exists = async (path: string) => (await db.doc(path).get()).exists;

  /** Alice and Bob have played two weeks; Alice won a prize. */
  async function twoPlayers() {
    const lastWeek = new Date("2026-11-29T10:00:00Z"); // 2026-W48
    for (const uid of ["alice", "bob"]) {
      await recordCompletion(db, uid, done("c01_l01"), lastWeek);
      await recordCompletion(db, uid, done("c01_l02"), now);
      await db.doc(`users/${uid}/save/main`).set({ player: {}, updatedAt: 1 });
      await db.doc(`reminders/${uid}`).set({ fid: `${uid}-phone` });
    }
    await payWeeklyPrizes(db, "2026-W48");
  }

  it("removes everything online for the player, and only them", async () => {
    await twoPlayers();
    assert.equal(await exists("users/alice/inbox/weekly_2026-W48"), true);
    const auth = new FakeAuth();

    assert.deepEqual(await deleteAccount(db, auth, "alice"), {
      leaderboards: 3, // two weeks and all-time
    });
    for (const path of [
      "users/alice",
      "users/alice/save/main",
      "users/alice/inbox/weekly_2026-W48",
      "reminders/alice",
      "leaderboards/weekly_2026-W48/entries/alice",
      "leaderboards/weekly_2026-W49/entries/alice",
      "leaderboards/allTime/entries/alice",
    ]) {
      assert.equal(await exists(path), false, path);
    }
    assert.deepEqual(auth.deleted, ["alice"]);

    // Bob keeps everything.
    for (const path of [
      "users/bob",
      "users/bob/save/main",
      "users/bob/inbox/weekly_2026-W48",
      "reminders/bob",
      "leaderboards/weekly_2026-W48/entries/bob",
      "leaderboards/weekly_2026-W49/entries/bob",
      "leaderboards/allTime/entries/bob",
    ]) {
      assert.equal(await exists(path), true, path);
    }
    assert.deepEqual([...auth.users], ["bob"]);
  });

  it("can run again after a failure part way", async () => {
    await twoPlayers();
    const auth = new FakeAuth();
    await deleteAccount(db, auth, "alice");
    // Already gone: nothing left to do, and no error.
    assert.deepEqual(await deleteAccount(db, auth, "alice"), {
      leaderboards: 0,
    });
    assert.deepEqual(auth.deleted, ["alice"]);
  });

  it("a player who never went online has nothing to delete", async () => {
    const auth = new FakeAuth();
    assert.deepEqual(await deleteAccount(db, auth, "bob"), { leaderboards: 0 });
    assert.deepEqual(auth.deleted, ["bob"]);
  });

  it("a sign-in failure is reported, so the app can try again", async () => {
    await twoPlayers();
    const broken: AccountRemover = {
      deleteUser: async () => {
        throw Object.assign(new Error("down"), { code: "auth/internal-error" });
      },
    };
    await assert.rejects(deleteAccount(db, broken, "alice"), /down/);
    assert.equal(await exists("users/alice"), false); // data first
  });
});
