/**
 * The Firestore work behind the Cloud Functions. Each function takes the
 * database, so tests run the same code against the local emulator.
 *
 * Data (docs/PLAN.md → Firestore data model):
 *   users/{uid}                          levelReached, totalLevels, completed
 *                                        (server-only), plus the app's summary
 *   users/{uid}/save/main                the app's cloud save (app-written)
 *   users/{uid}/inbox/{id}               prizes; written here only
 *   leaderboards/weekly_{yyyy-Www}/entries/{uid}   name, score, updatedAt
 *   leaderboards/allTime/entries/{uid}             name, score, updatedAt
 *   reminders/{uid}                      fid, tzOffset, playedDay (app-written)
 */
import {
  DocumentReference,
  FieldValue,
  Firestore,
  Timestamp,
} from "firebase-admin/firestore";
import type { BatchResponse, FidMessage } from "firebase-admin/messaging";

import {
  checkCompletion,
  Completion,
  defaultName,
  levelById,
  needsReminder,
  parseReminder,
  PRIZE_PLACES,
  Reminder,
  REMINDER_TEXT,
  REMINDER_TTL_MS,
  reminderOffsetRanges,
  weekId,
  weeklyPrize,
} from "./logic.js";

/** A completion the server won't count (shown to the player as is). */
export class CompletionError extends Error {}

export interface CompletionResult {
  /** First time this level was finished (it counts for the leaderboards). */
  firstClear: boolean;
  totalLevels: number;
  levelReached: number;
  weeklyScore: number;
}

/**
 * Records a finished level in one transaction: the player's progress and,
 * on a first clear, the weekly and all-time leaderboards. Score = levels
 * completed; ties go to whoever got there first (updatedAt).
 */
export async function recordCompletion(
  db: Firestore,
  uid: string,
  c: Completion,
  now: Date,
): Promise<CompletionResult> {
  const level = levelById(c.levelId);
  if (!level) throw new CompletionError("Unknown level.");
  const week = weekId(now);
  const userRef = db.doc(`users/${uid}`);
  const weeklyRef = db.doc(`leaderboards/weekly_${week}/entries/${uid}`);
  const allTimeRef = db.doc(`leaderboards/allTime/entries/${uid}`);

  return db.runTransaction(async (tx) => {
    const [user, weekly] = await Promise.all([
      tx.get(userRef),
      tx.get(weeklyRef),
    ]);
    const u = user.data() ?? {};
    const levelReached =
      typeof u.levelReached === "number" ? u.levelReached : 0;
    const completed: Record<string, unknown> =
      typeof u.completed === "object" && u.completed ? u.completed : {};

    const problem = checkCompletion(c, level, levelReached);
    if (problem) throw new CompletionError(problem);

    const firstClear = completed[c.levelId] !== true;
    const totalLevels =
      (typeof u.totalLevels === "number" ? u.totalLevels : 0) +
      (firstClear ? 1 : 0);
    const newReached = Math.max(levelReached, level.index + 1);
    const weeklyScore =
      (typeof weekly.data()?.score === "number" ? weekly.data()!.score : 0) +
      (firstClear ? 1 : 0);

    tx.set(
      userRef,
      {
        levelReached: newReached,
        totalLevels,
        completed: { [c.levelId]: true },
      },
      { merge: true },
    );
    if (firstClear) {
      const name =
        typeof u.displayName === "string" ? u.displayName : defaultName(uid);
      const at = Timestamp.fromDate(now);
      tx.set(weeklyRef, { name, score: weeklyScore, updatedAt: at });
      tx.set(allTimeRef, { name, score: totalLevels, updatedAt: at });
    }
    return { firstClear, totalLevels, levelReached: newReached, weeklyScore };
  });
}

/**
 * Pays the weekly prizes for [week] into the winners' inboxes (top 50).
 * Safe to run twice: a prize already in an inbox is left alone, so it
 * can't be claimed twice.
 */
export async function payWeeklyPrizes(
  db: Firestore,
  week: string,
): Promise<number> {
  const top = await db
    .collection(`leaderboards/weekly_${week}/entries`)
    .orderBy("score", "desc")
    .orderBy("updatedAt", "asc")
    .limit(PRIZE_PLACES)
    .get();
  if (top.empty) return 0;
  const refs = top.docs.map((d) => db.doc(`users/${d.id}/inbox/weekly_${week}`));
  const existing = await db.getAll(...refs);
  const batch = db.batch();
  let paid = 0;
  top.docs.forEach((entry, i) => {
    if (existing[i].exists) return;
    const rank = i + 1;
    batch.set(refs[i], {
      type: "weeklyPrize",
      week,
      rank,
      coins: weeklyPrize(rank),
      claimed: false,
      createdAt: FieldValue.serverTimestamp(),
    });
    paid++;
  });
  await batch.commit();
  return paid;
}

export interface InboxItem {
  id: string;
  coins: number;
  week?: string;
  rank?: number;
}

/**
 * Claims everything unclaimed in the player's inbox, once. The app adds
 * the returned coins to the player's balance.
 */
export async function claimInbox(
  db: Firestore,
  uid: string,
): Promise<{ coins: number; items: InboxItem[] }> {
  const unclaimed = db
    .collection(`users/${uid}/inbox`)
    .where("claimed", "==", false);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(unclaimed);
    const items: InboxItem[] = [];
    let coins = 0;
    for (const d of snap.docs) {
      const data = d.data();
      const amount = typeof data.coins === "number" ? data.coins : 0;
      coins += amount;
      items.push({ id: d.id, coins: amount, week: data.week, rank: data.rank });
      tx.update(d.ref, {
        claimed: true,
        claimedAt: FieldValue.serverTimestamp(),
      });
    }
    return { coins, items };
  });
}

/** What the reminders need from FCM (tests pass a fake). */
export interface Messenger {
  sendEach(messages: FidMessage[]): Promise<BatchResponse>;
}

/** The daily reminder for one phone. Tapping it opens the Daily tab. */
export function reminderMessage(fid: string, at: Date): FidMessage {
  const id = "daily_reminder";
  return {
    fid,
    notification: REMINDER_TEXT,
    data: { route: "/daily" },
    android: {
      collapseKey: id,
      ttl: REMINDER_TTL_MS,
      notification: { channelId: id, tag: id },
    },
    apns: {
      headers: {
        "apns-collapse-id": id,
        "apns-expiration": String(
          Math.floor((at.getTime() + REMINDER_TTL_MS) / 1000),
        ),
      },
    },
  };
}

/** FCM errors that mean the app is gone from that phone for good. */
const GONE = new Set([
  "messaging/installation-id-not-registered",
  "messaging/registration-token-not-registered",
]);

/** FCM takes at most 500 messages per call. */
const FCM_BATCH = 500;

/**
 * Sends the daily reminder to players for whom it is 18:00 to 19:00 at
 * the top of the hour [at] and who haven't opened the game today.
 *
 * One phone can have two documents (the same installation under an old and
 * a new account): only the newest counts, and the older ones are removed,
 * so nobody gets two reminders. Uninstalled apps are removed too (unless
 * the app wrote a new document since).
 */
export async function sendReminders(
  db: Firestore,
  messenger: Messenger,
  at: Date,
): Promise<{ sent: number; removed: number }> {
  interface Found {
    ref: DocumentReference;
    reminder: Reminder;
    written: Timestamp;
  }
  const newest = new Map<string, Found>();
  const older: Found[] = [];
  for (const [from, to] of reminderOffsetRanges(at)) {
    const snap = await db
      .collection("reminders")
      .where("tzOffset", ">=", from)
      .where("tzOffset", "<", to)
      .get();
    for (const d of snap.docs) {
      const reminder = parseReminder(d.data());
      if (!reminder) continue;
      const found = { ref: d.ref, reminder, written: d.updateTime };
      const other = newest.get(reminder.fid);
      if (other && other.written.toMillis() >= found.written.toMillis()) {
        older.push(found);
      } else {
        if (other) older.push(other);
        newest.set(reminder.fid, found);
      }
    }
  }
  const remove = (f: Found) =>
    f.ref.delete({ lastUpdateTime: f.written }).catch(() => {});
  await Promise.all(older.map(remove));

  const targets = [...newest.values()].filter((f) =>
    needsReminder(f.reminder, at),
  );
  let sent = 0;
  let removed = older.length;
  for (let i = 0; i < targets.length; i += FCM_BATCH) {
    const chunk = targets.slice(i, i + FCM_BATCH);
    const result = await messenger.sendEach(
      chunk.map((f) => reminderMessage(f.reminder.fid, at)),
    );
    const gone: Promise<unknown>[] = [];
    result.responses.forEach((r, j) => {
      if (r.success) {
        sent++;
      } else if (GONE.has(r.error?.code ?? "")) {
        removed++;
        gone.push(remove(chunk[j]));
      }
    });
    await Promise.all(gone);
  }
  return { sent, removed };
}

/** Deletes sign-in accounts (Firebase Auth; tests pass a fake). */
export interface AccountRemover {
  deleteUser(uid: string): Promise<void>;
}

export interface DeletedAccount {
  /** Leaderboards the player had a place on (weekly and all-time). */
  leaderboards: number;
}

/**
 * Deletes a player's account and everything stored online for it, which
 * both app stores require (docs/PLAN.md → Phase 8):
 *
 * - users/{uid} with the cloud save and the prize inbox under it
 * - their place on every leaderboard (each week, and all-time)
 * - reminders/{uid}
 * - the sign-in account itself, last, so a failure on the way can be
 *   retried by the same player
 *
 * Safe to run again: whatever is already gone is skipped.
 */
export async function deleteAccount(
  db: Firestore,
  auth: AccountRemover,
  uid: string,
): Promise<DeletedAccount> {
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`reminders/${uid}`).delete();

  // One board per week, so this list grows by about 52 a year.
  const boards = await db.collection("leaderboards").listDocuments();
  const entries = boards.map((b) => b.collection("entries").doc(uid));
  let leaderboards = 0;
  if (entries.length > 0) {
    const writer = db.bulkWriter();
    for (const entry of await db.getAll(...entries)) {
      if (!entry.exists) continue;
      leaderboards++;
      void writer.delete(entry.ref);
    }
    await writer.close();
  }

  try {
    await auth.deleteUser(uid);
  } catch (e) {
    if ((e as { code?: string }).code !== "auth/user-not-found") throw e;
  }
  return { leaderboards };
}
