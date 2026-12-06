/**
 * The Firestore work behind the Cloud Functions. Each function takes the
 * database, so tests run the same code against the local emulator.
 *
 * Data (docs/PLAN.md → Firestore data model):
 *   users/{uid}                          levelReached, totalLevels, completed
 *                                        (server-only), plus the app's summary
 *   users/{uid}/inbox/{id}               prizes; written here only
 *   leaderboards/weekly_{yyyy-Www}/entries/{uid}   name, score, updatedAt
 *   leaderboards/allTime/entries/{uid}             name, score, updatedAt
 */
import { FieldValue, Firestore, Timestamp } from "firebase-admin/firestore";

import {
  checkCompletion,
  Completion,
  defaultName,
  levelById,
  PRIZE_PLACES,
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
