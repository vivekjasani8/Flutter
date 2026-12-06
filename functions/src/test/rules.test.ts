/**
 * Firestore security rules against the real rules engine in the local
 * emulator (no Firebase project or internet needed):
 *
 *   npm run test:emulator
 */
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
} from "firebase/firestore";
import { readFileSync } from "node:fs";
import { after, before, beforeEach, describe, it } from "node:test";

let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-beadbloom",
    firestore: {
      rules: readFileSync("../firestore.rules", "utf8"),
      host: "127.0.0.1",
      port: 8080,
    },
  });
});

after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const summary = (over: Record<string, unknown> = {}) => ({
  coins: 500,
  tools: { magicBox: 3, flyBack: 3, magnet: 3 },
  totalStars: 0,
  levelsDone: 0,
  ...over,
});

const save = { player: { coins: 500 }, updatedAt: 1 };

const as = (uid: string) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

describe("users/{uid}: the player's summary", () => {
  it("the owner can write and read it", async () => {
    await assertSucceeds(setDoc(doc(as("alice"), "users/alice"), summary()));
    await assertSucceeds(getDoc(doc(as("alice"), "users/alice")));
  });

  it("nobody else can read or write it", async () => {
    await assertSucceeds(setDoc(doc(as("alice"), "users/alice"), summary()));
    await assertFails(getDoc(doc(as("bob"), "users/alice")));
    await assertFails(setDoc(doc(as("bob"), "users/alice"), summary()));
    await assertFails(getDoc(doc(anon(), "users/alice")));
  });

  it("leaderboard fields are server-only", async () => {
    for (const field of ["levelReached", "totalLevels", "completed"]) {
      await assertFails(
        setDoc(doc(as("alice"), "users/alice"), summary({ [field]: 1 })),
      );
    }
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), "users/alice"), summary({ totalLevels: 3 })),
    );
    await assertFails(
      updateDoc(doc(as("alice"), "users/alice"), { totalLevels: 99 }),
    );
    // Other fields can still change while the server fields stay put.
    await assertSucceeds(
      updateDoc(doc(as("alice"), "users/alice"), { coins: 650 }),
    );
  });

  it("values must make sense; deleting is not allowed", async () => {
    await assertFails(setDoc(doc(as("alice"), "users/alice"), summary({ coins: -5 })));
    await assertFails(setDoc(doc(as("alice"), "users/alice"), summary({ coins: "lots" })));
    await assertFails(setDoc(doc(as("alice"), "users/alice"), { coins: 5 }));
    await assertSucceeds(setDoc(doc(as("alice"), "users/alice"), summary()));
    await assertFails(deleteDoc(doc(as("alice"), "users/alice")));
  });
});

describe("users/{uid}/save/main: the whole save", () => {
  it("the owner can write and read it; others can't", async () => {
    await assertSucceeds(setDoc(doc(as("alice"), "users/alice/save/main"), save));
    await assertSucceeds(getDoc(doc(as("alice"), "users/alice/save/main")));
    await assertFails(getDoc(doc(as("bob"), "users/alice/save/main")));
    await assertFails(setDoc(doc(as("bob"), "users/alice/save/main"), save));
  });

  it("only the 'main' save, in the right shape, and no deleting", async () => {
    await assertFails(setDoc(doc(as("alice"), "users/alice/save/other"), save));
    await assertFails(
      setDoc(doc(as("alice"), "users/alice/save/main"), { player: "x", updatedAt: 1 }),
    );
    await assertSucceeds(setDoc(doc(as("alice"), "users/alice/save/main"), save));
    await assertFails(deleteDoc(doc(as("alice"), "users/alice/save/main")));
  });
});

describe("users/{uid}/inbox: prizes", () => {
  it("the owner can read prizes but never write them", async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), "users/alice/inbox/weekly_2026-W49"), {
        coins: 2000,
        claimed: false,
      }),
    );
    await assertSucceeds(getDoc(doc(as("alice"), "users/alice/inbox/weekly_2026-W49")));
    await assertFails(getDoc(doc(as("bob"), "users/alice/inbox/weekly_2026-W49")));
    await assertFails(
      updateDoc(doc(as("alice"), "users/alice/inbox/weekly_2026-W49"), { coins: 9999 }),
    );
    await assertFails(
      setDoc(doc(as("alice"), "users/alice/inbox/gift"), { coins: 9999, claimed: false }),
    );
  });
});

describe("reminders/{uid}: the daily reminder", () => {
  const reminder = (over: Record<string, unknown> = {}) => ({
    fid: "f1a2b3c4",
    tzOffset: 330,
    playedDay: "2026-12-06",
    updatedAt: serverTimestamp(),
    ...over,
  });

  it("the owner can write, read and delete it", async () => {
    const ref = doc(as("alice"), "reminders/alice");
    await assertSucceeds(setDoc(ref, reminder()));
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(setDoc(ref, reminder({ tzOffset: -300 })));
    await assertSucceeds(deleteDoc(ref));
  });

  it("nobody else can touch it", async () => {
    await assertSucceeds(setDoc(doc(as("alice"), "reminders/alice"), reminder()));
    await assertFails(getDoc(doc(as("bob"), "reminders/alice")));
    await assertFails(setDoc(doc(as("bob"), "reminders/alice"), reminder()));
    await assertFails(deleteDoc(doc(as("bob"), "reminders/alice")));
    await assertFails(setDoc(doc(anon(), "reminders/alice"), reminder()));
  });

  it("only well-formed reminders", async () => {
    const ref = doc(as("alice"), "reminders/alice");
    await assertFails(setDoc(ref, reminder({ fid: "" })));
    await assertFails(setDoc(ref, reminder({ tzOffset: 900 })));
    await assertFails(setDoc(ref, reminder({ tzOffset: 5.5 })));
    await assertFails(setDoc(ref, reminder({ playedDay: "today" })));
    await assertFails(setDoc(ref, reminder({ updatedAt: 1 })));
    await assertFails(setDoc(ref, reminder({ coins: 9999 })));
  });
});

describe("leaderboards", () => {
  it("signed-in players can read; nobody can write", async () => {
    const path = "leaderboards/allTime/entries/alice";
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), path), { name: "Alice", score: 3 }),
    );
    await assertSucceeds(getDoc(doc(as("bob"), path)));
    await assertFails(getDoc(doc(anon(), path)));
    await assertFails(setDoc(doc(as("alice"), path), { name: "Alice", score: 999 }));
  });

  it("everything else is closed", async () => {
    await assertFails(setDoc(doc(as("alice"), "anything/else"), { a: 1 }));
    await assertFails(getDoc(doc(as("alice"), "anything/else")));
  });
});
