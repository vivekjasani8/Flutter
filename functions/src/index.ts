/**
 * Bead Bloom Cloud Functions (Phase 6).
 *
 * The server is the authority for what the leaderboards and prizes need;
 * the phone keeps the coin balance (docs/PLAN.md → Firebase backend).
 *
 * - getServerTime: the server's clock, so the app can catch a changed
 *   phone clock (daily challenge, check-in).
 * - completeLevel: the only way leaderboard progress is written.
 * - weeklyReset: Monday 00:00 UTC, pays last week's top 50 into inboxes.
 * - claimInbox: hands out unclaimed prizes, once.
 * - dailyReminder: hourly, a push at 18:00 local time to players who
 *   haven't opened the game today.
 * - deleteAccount: deletes the caller's account and all their online data
 *   (Settings → Delete account; both stores require it).
 *
 * completeLevel and claimInbox accept calls from the real app only (App
 * Check); the emulator skips that check so local tests can call them.
 *
 * Deploying needs the Blaze plan:
 *   firebase deploy --only functions --project dev
 */
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";

import { parseCompletion, previousWeekId, startOfHour } from "./logic.js";
import {
  claimInbox as claimInboxIn,
  CompletionError,
  deleteAccount as deleteAccountIn,
  payWeeklyPrizes,
  recordCompletion,
  sendReminders,
} from "./store.js";

initializeApp();

/** Same region as the Firestore database (Mumbai). */
const REGION = "asia-south1";

/** Refuse calls without a valid App Check token (not in the emulator). */
const enforceAppCheck = process.env.FUNCTIONS_EMULATOR !== "true";

function requireUid(auth: { uid: string } | undefined): string {
  if (!auth?.uid) {
    throw new HttpsError("unauthenticated", "Sign in to use online features.");
  }
  return auth.uid;
}

export const getServerTime = onCall({ region: REGION }, () => ({
  now: Date.now(),
}));

export const completeLevel = onCall(
  { region: REGION, maxInstances: 10, enforceAppCheck },
  async (request) => {
    const uid = requireUid(request.auth);
    let completion;
    try {
      completion = parseCompletion(request.data);
    } catch (e) {
      throw new HttpsError("invalid-argument", (e as Error).message);
    }
    try {
      return await recordCompletion(getFirestore(), uid, completion, new Date());
    } catch (e) {
      if (e instanceof CompletionError) {
        logger.warn("Completion refused", { uid, completion, why: e.message });
        throw new HttpsError("failed-precondition", e.message);
      }
      throw e;
    }
  },
);

export const weeklyReset = onSchedule(
  { region: REGION, schedule: "0 0 * * 1", timeZone: "Etc/UTC" },
  async () => {
    const week = previousWeekId(new Date());
    const paid = await payWeeklyPrizes(getFirestore(), week);
    logger.info(`Weekly prizes for ${week}: ${paid} paid`);
  },
);

export const claimInbox = onCall(
  { region: REGION, enforceAppCheck },
  async (request) => {
    const uid = requireUid(request.auth);
    return claimInboxIn(getFirestore(), uid);
  },
);

export const dailyReminder = onSchedule(
  { region: REGION, schedule: "0 * * * *", timeZone: "Etc/UTC" },
  async (event) => {
    const at = startOfHour(new Date(event.scheduleTime));
    const { sent, removed } = await sendReminders(
      getFirestore(),
      getMessaging(),
      at,
    );
    logger.info(
      `Reminders for ${at.toISOString()}: ${sent} sent, ${removed} removed`,
    );
  },
);

/**
 * Deletes the caller's account: progress, cloud save, prizes, leaderboard
 * places, reminder, and the sign-in account. Not behind App Check: it only
 * touches the caller's own data, and deleting must always work.
 */
export const deleteAccount = onCall({ region: REGION }, async (request) => {
  const uid = requireUid(request.auth);
  const auth = getAuth();
  const { leaderboards } = await deleteAccountIn(
    getFirestore(),
    { deleteUser: (id) => auth.deleteUser(id) },
    uid,
  );
  logger.info(`Account deleted (${leaderboards} leaderboard places)`);
  return { deleted: true };
});
