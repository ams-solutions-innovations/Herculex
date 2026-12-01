/**
 * Tremble — GDPR Functions
 *
 * Data export, account deletion, and consent management.
 * Compliant with GDPR Articles 15, 17, 20 (access, erasure, portability).
 * ZVOP-2 čl. 23 — Pravica do izbrisa (Right to Erasure).
 */

import { onCall, HttpsError } from "firebase-functions/v2/https";
import {
    getFirestore,
    FieldValue,
    Timestamp,
    DocumentReference,
    QueryDocumentSnapshot,
} from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { S3Client, ListObjectsV2Command, DeleteObjectsCommand } from "@aws-sdk/client-s3";
import { requireAuth } from "../../middleware/authGuard";
import { checkRateLimit } from "../../middleware/rateLimit";
import { getConfig, ENFORCE_APP_CHECK } from "../../config/env";
import { deleteRedisUserKeys } from "./redis_erasure";

const db = getFirestore();
const auth = getAuth();

// ── R2 Helper ─────────────────────────────────────────────────────────────

/**
 * Create an S3-compatible client for Cloudflare R2.
 */
function createR2Client(): S3Client {
    const config = getConfig();
    return new S3Client({
        region: "auto",
        endpoint: config.r2.endpoint,
        credentials: {
            accessKeyId: config.r2.accessKeyId,
            secretAccessKey: config.r2.secretAccessKey,
        },
    });
}

/**
 * Delete all R2 objects under a given prefix (e.g., users/{uid}/).
 * Uses paginated ListObjectsV2 + bulk DeleteObjects.
 * GDPR Article 17 — Right to Erasure (includes uploaded files).
 */
async function deleteR2UserFiles(uid: string): Promise<void> {
    const config = getConfig();

    if (!config.r2.accessKeyId || !config.r2.secretAccessKey) {
        console.warn("[GDPR] R2 credentials not configured — skipping R2 deletion.");
        return;
    }

    // Every prefix this user can own bytes under. This used to be the single
    // `users/{uid}/` string, which quietly meant an erasure request left the
    // user's intercept media and report evidence in the bucket. A new upload
    // purpose MUST be added here at the same time it is added to
    // `buildUploadObjectKey` — that pairing is the whole reason the list lives
    // next to a comment saying so.
    const prefixes = [
        `users/${uid}/`,
        `intercepts/${uid}/`,
        `reports/${uid}/`,
    ];

    let totalDeleted = 0;
    for (const prefix of prefixes) {
        totalDeleted += await deleteR2Prefix(prefix);
    }

    console.log(`[GDPR] R2: deleted ${totalDeleted} files for user ${uid.substring(0, 8)}...`);
}

/** Delete every object under one prefix. Returns how many were removed. */
async function deleteR2Prefix(prefix: string): Promise<number> {
    const config = getConfig();
    const s3 = createR2Client();
    let continuationToken: string | undefined;
    let totalDeleted = 0;

    do {
        // List up to 1000 objects per page
        const listResp = await s3.send(
            new ListObjectsV2Command({
                Bucket: config.r2.bucketName,
                Prefix: prefix,
                ContinuationToken: continuationToken,
            })
        );

        const objects = listResp.Contents ?? [];

        if (objects.length > 0) {
            await s3.send(
                new DeleteObjectsCommand({
                    Bucket: config.r2.bucketName,
                    Delete: {
                        Objects: objects.map((obj) => ({ Key: obj.Key! })),
                        Quiet: true,
                    },
                })
            );
            totalDeleted += objects.length;
        }

        continuationToken = listResp.IsTruncated ? listResp.NextContinuationToken : undefined;
    } while (continuationToken);

    return totalDeleted;
}

// ── Batch deletion helper ─────────────────────────────────────────────────

/**
 * Delete document references in paginated batches of 500.
 * Firestore batches are capped at 500 operations — this handles arbitrarily
 * large collections without hitting that limit.
 */
async function deleteBatch(refs: DocumentReference[]): Promise<void> {
    const CHUNK_SIZE = 500;
    let total = 0;
    for (let i = 0; i < refs.length; i += CHUNK_SIZE) {
        const chunk = refs.slice(i, i + CHUNK_SIZE);
        const batch = db.batch();
        chunk.forEach((ref) => batch.delete(ref));
        await batch.commit();
        total += chunk.length;
    }
    if (total > 0) {
        console.log(`[GDPR] deleteBatch: removed ${total} documents`);
    }
}

/**
 * Delete the `finder` subcollection under each supplied match document.
 *
 * AUDIT-002. `matches/{matchId}/finder/{uid}` holds raw {lat,lng,accuracy}
 * written by the Precise Finder (ADR-010, finder.functions.ts). Deleting the
 * parent match document does NOT remove it — Firestore never cascades — so an
 * erasure request would otherwise leave live coordinates behind until the
 * finder/expireAt TTL happened to sweep them.
 *
 * Deletes every finder doc under the match, not just the erased user's: the
 * parent is about to disappear, so the counterparty's doc would be orphaned
 * and unreachable too.
 */
async function deleteFinderSubcollections(
    matchDocs: QueryDocumentSnapshot[],
): Promise<void> {
    const finderRefs: DocumentReference[] = [];

    for (const matchDoc of matchDocs) {
        const finderSnapshot = await matchDoc.ref.collection("finder").get();
        finderSnapshot.docs.forEach((doc) => finderRefs.push(doc.ref));
    }

    if (finderRefs.length === 0) return;

    await deleteBatch(finderRefs);
    console.log(
        `[GDPR] Purged ${finderRefs.length} finder location doc(s) across ${matchDocs.length} match(es) (Art. 17)`,
    );
}

/**
 * Delete the `viewedRecaps` subcollection under a user document.
 *
 * Same trap as `deleteFinderSubcollections`, found the same way and one level
 * higher: `users/{uid}/viewedRecaps/{recapId}` survived erasure entirely,
 * because step 1 deletes `users/{uid}` and Firestore never cascades.
 *
 * The documents look innocuous — `{closedAt, type}` — but the IDENTIFIER is the
 * payload. A recapId is a match id, an event id, a gym id, or ANOTHER USER'S
 * uid (`shouldHideViewedMatchRecap` passes `profile.id`), so each row links two
 * people and a timestamp. It carries no TTL, so without this it was permanent.
 */
async function deleteViewedRecaps(uid: string): Promise<void> {
    const snapshot = await db
        .collection("users")
        .doc(uid)
        .collection("viewedRecaps")
        .get();

    if (snapshot.empty) return;

    await deleteBatch(snapshot.docs.map((d) => d.ref));
    console.log(
        `[GDPR] Purged ${snapshot.size} viewedRecaps doc(s) for user ${uid.substring(0, 8)}... (Art. 17)`,
    );
}

/**
 * Delete every "I'm going" record this user made, and take each one off its
 * event's public number.
 *
 * `event_going/{eventId}_{uid}` says that an identified person intends to be at
 * a named event, and that can reveal something sensitive (a Pride night, a
 * support group). Its `expiresAt` TTL is storage limitation (Art. 5(1)(e)) and
 * has never been an answer to an erasure request (Rule #171), so the records are
 * deleted here, explicitly.
 *
 * `events/{id}.goingCount` is the public side of the same fact. Leaving it
 * would keep a number that counts a person who no longer exists, so each record
 * is deleted and its event's count lowered in ONE transaction: the doc is
 * re-read inside it, so a withdrawal that landed after the query (setEventGoing
 * has already lowered the count) is not subtracted twice. An event that no
 * longer exists has no count to lower and the record is simply deleted.
 *
 * A transaction that fails throws: erasure is reported as failed rather than
 * left half-done, like every other step here.
 *
 * Equality on one field — Firestore indexes that automatically, so this needs
 * no entry in firestore.indexes.json.
 */
async function eraseEventGoing(uid: string): Promise<void> {
    const going = await db.collection("event_going").where("uid", "==", uid).get();

    for (const goingDoc of going.docs) {
        const eventId: unknown = goingDoc.data().eventId;
        await db.runTransaction(async (tx) => {
            const goingSnap = await tx.get(goingDoc.ref);
            if (!goingSnap.exists) return;

            if (typeof eventId === "string" && eventId !== "") {
                const eventRef = db.collection("events").doc(eventId);
                const eventSnap = await tx.get(eventRef);
                if (eventSnap.exists) {
                    const raw: unknown = eventSnap.data()?.goingCount;
                    const count = typeof raw === "number" && raw > 0 ? Math.floor(raw) : 0;
                    tx.update(eventRef, { goingCount: Math.max(0, count - 1) });
                }
            }
            tx.delete(goingDoc.ref);
        });
    }

    if (going.docs.length > 0) {
        console.log(
            `[GDPR] Purged ${going.docs.length} event_going doc(s) for user ${uid.substring(0, 8)}... (Art. 17)`,
        );
    }
}

// ── GDPR Request TTL helper ───────────────────────────────────────────────

/**
 * Returns a Firestore Timestamp 2 years from now.
 * GDPR Art. 5(1)(e) — storage limitation.
 */
function twoYearsFromNow(): Timestamp {
    const d = new Date();
    d.setFullYear(d.getFullYear() + 2);
    return Timestamp.fromDate(d);
}

// ── Export helpers ────────────────────────────────────────────────────────

/**
 * A live Event/Gym or Run cross as the caller may have it back.
 *
 * These documents hold each participant's own decision: `signals.{uid}` (a
 * wave) and `dismissedBy` (a pass). The app never tells one person that the
 * other waved or passed (it filters on the caller's own uid only, and no push
 * goes out for a one-sided wave), so returning the document "as stored" would
 * hand the person, in a formal file, the one thing the app hides: that someone
 * waved at them without them waving back, or passed on them. Art. 15(4): the
 * right of access must not adversely affect the rights of others.
 *
 * The caller keeps their OWN wave and pass and everything else (the other
 * person's uid in `userIds`, `status`, the times). A field that is absent stays
 * absent: nothing is invented.
 */
function crossForCaller(
    uid: string,
    data: Record<string, unknown>,
): Record<string, unknown> {
    const out: Record<string, unknown> = { ...data };

    const signals = data.signals;
    if (signals !== null && typeof signals === "object" && !Array.isArray(signals)) {
        const own = (signals as Record<string, unknown>)[uid];
        out.signals = own === undefined ? {} : { [uid]: own };
    }

    const dismissedBy = data.dismissedBy;
    if (Array.isArray(dismissedBy)) {
        out.dismissedBy = dismissedBy.filter((entry) => entry === uid);
    }

    return out;
}

// ── Functions ─────────────────────────────────────────────────────────────

/**
 * Export all user data (GDPR Article 15 & 20 — Right of Access & Portability).
 *
 * Returns all personal data in a structured JSON format, including:
 *   - user profile, proximity state, matches
 *   - waves sent (fromUid == uid) and waves received (toUid == uid)
 *   - photo screening, the registration draft, closed recaps
 *   - where the live modes recorded the person, and whether they said they
 *     would be there (P10b, 2026-11): `eventGoing`, `eventPresence`,
 *     `eventSessionCrosses`, `modeCrosses`, `gymPresence`, `gymSessionCrosses`,
 *     `runCrosses`. Rule: what `deleteUserAccount` erases from these seven
 *     stores, this returns. Two-person records come back as stored, with the
 *     other person's uid inside `userIds` (as `wavesReceived` returns
 *     `fromUid`); nothing else about them is added, and for the live crosses
 *     (`modeCrosses`, `runCrosses`) the OTHER person's wave and pass are left
 *     out, see {@link crossForCaller}.
 *
 * Every read must succeed or the export fails: a person asking for ALL their
 * data is never handed a file that silently lacks a store and looks complete.
 *
 * Rate limited to prevent abuse.
 */
export const exportUserData = onCall(
    { maxInstances: 10, enforceAppCheck: ENFORCE_APP_CHECK, region: "europe-west1" },
    async (request) => {
        const uid = requireAuth(request);

        // Rate limit: max 3 exports per hour
        await checkRateLimit(uid, "exportUserData", {
            maxRequests: 3,
            windowMs: 3_600_000,
        });

        // Log the GDPR request with 2-year TTL
        await db.collection("gdprRequests").add({
            uid,
            type: "export",
            status: "processing",
            requestedAt: FieldValue.serverTimestamp(),
            ttl: twoYearsFromNow(), // TTL — Firestore will auto-delete after 2 years
        });

        // Fetch all user data
        const [
            userDoc,
            matchesDocs,
            wavesSent,
            wavesReceived,
            proximityDoc,
            moderationEvents,
            draftDoc,
            viewedRecaps,
            eventGoing,
            eventPresenceDoc,
            eventSessionCrosses,
            modeCrosses,
            gymPresenceDoc,
            gymSessionCrosses,
            runCrosses,
            paywallStateDoc,
        ] =
            await Promise.all([
                db.collection("users").doc(uid).get(),
                db
                    .collection("matches")
                    .where("userA", "==", uid)
                    .get()
                    .then(async (asA) => {
                        const asB = await db
                            .collection("matches")
                            .where("userB", "==", uid)
                            .get();
                        return [...asA.docs, ...asB.docs];
                    }),
                db.collection("waves").where("fromUid", "==", uid).get(),
                db.collection("waves").where("toUid", "==", uid).get(),
                db.collection("proximity").doc(uid).get(),
                // Backlog B3, export parity. Google's SafeSearch scoring of a
                // user's own photos is personal data about that user, so
                // Art. 15/20 covers it and the export has to carry it. It was
                // absent for the same reason the TTL and the erasure sweep
                // were: the collection was written and never passed through
                // the GDPR module at all.
                db
                    .collection("moderation_events")
                    .where("uid", "==", uid)
                    .get(),
                // Art. 15/20 parity, same reasoning as photoScreening above.
                // `drafts/{uid}` is a full second copy of the profile — Art. 9
                // religion and ethnicity included — so a subject-access request
                // has to return it. It was absent for the same reason it was
                // absent from erasure: the collection never passed through this
                // module at all.
                db.collection("drafts").doc(uid).get(),
                db
                    .collection("users")
                    .doc(uid)
                    .collection("viewedRecaps")
                    .get(),
                // P10b. The seven live-mode stores erasure deletes (5c to 5e in
                // deleteUserAccount). Each is found exactly the way erasure finds
                // it: one equality or one array-contains, which Firestore indexes
                // by itself, so none of these needs a firestore.indexes.json entry.
                db.collection("event_going").where("uid", "==", uid).get(),
                db.collection("event_presence").doc(uid).get(),
                db
                    .collection("event_session_crosses")
                    .where("userIds", "array-contains", uid)
                    .get(),
                db
                    .collection("active_mode_crosses")
                    .where("userIds", "array-contains", uid)
                    .get(),
                db.collection("gym_presence").doc(uid).get(),
                db
                    .collection("gym_session_crosses")
                    .where("userIds", "array-contains", uid)
                    .get(),
                db
                    .collection("active_run_crosses")
                    .where("userIds", "array-contains", uid)
                    .get(),
                // Task 4 (20261120-code-backlog). How often this account
                // cancelled a lifetime purchase and which discounts it was
                // offered: erasure deletes it, so the export returns it.
                db.collection("paywall_state").doc(uid).get(),
            ]);

        const exportData = {
            exportedAt: new Date().toISOString(),
            user: userDoc.exists ? userDoc.data() : null,
            matches: matchesDocs.map((doc) => ({ id: doc.id, ...doc.data() })),
            wavesSent: wavesSent.docs.map((doc) => ({ id: doc.id, ...doc.data() })),
            wavesReceived: wavesReceived.docs.map((doc) => ({ id: doc.id, ...doc.data() })),
            proximity: proximityDoc.exists ? proximityDoc.data() : null,
            photoScreening: moderationEvents.docs.map((doc) => ({
                id: doc.id,
                ...doc.data(),
            })),
            registrationDraft: draftDoc.exists ? draftDoc.data() : null,
            viewedRecaps: viewedRecaps.docs.map((doc) => ({
                id: doc.id,
                ...doc.data(),
            })),
            eventGoing: eventGoing.docs.map((doc) => ({ id: doc.id, ...doc.data() })),
            eventPresence: eventPresenceDoc.exists ? eventPresenceDoc.data() : null,
            eventSessionCrosses: eventSessionCrosses.docs.map((doc) => ({
                id: doc.id,
                ...doc.data(),
            })),
            modeCrosses: modeCrosses.docs.map((doc) => ({
                id: doc.id,
                ...crossForCaller(uid, doc.data()),
            })),
            gymPresence: gymPresenceDoc.exists ? gymPresenceDoc.data() : null,
            gymSessionCrosses: gymSessionCrosses.docs.map((doc) => ({
                id: doc.id,
                ...doc.data(),
            })),
            runCrosses: runCrosses.docs.map((doc) => ({
                id: doc.id,
                ...crossForCaller(uid, doc.data()),
            })),
            paywallState: paywallStateDoc.exists ? paywallStateDoc.data() : null,
        };

        console.log(`[GDPR] Data exported for user: ${uid.substring(0, 8)}...`);

        return { data: exportData };
    }
);

/**
 * Delete all user data (GDPR Article 17 — Right to Erasure / ZVOP-2 čl. 23).
 *
 * Performs a hard delete of the following Firestore collections:
 *   - users/{uid}                          (profile)
 *   - users/{uid}/viewedRecaps/*           (closed-recap log — subcollection,
 *                                           NOT cascaded by the parent delete)
 *   - drafts/{uid}                         (registration checkpoint — a second
 *                                           copy of the profile incl. Art. 9
 *                                           religion + ethnicity)
 *   - paywall_state/{uid}                  (one-time price offers: lifetime-cancel
 *                                           count + plans already offered)
 *   - proximity/{uid}                      (location/BLE state)
 *   - waves where fromUid == uid           (waves sent)
 *   - waves where toUid == uid             (waves received)
 *   - proximity_events where fromUid == uid (encounters sent)
 *   - proximity_events where toUid == uid   (encounters received)
 *   - proximity_notifications where users array-contains uid
 *   - active_run_crosses where userIds array-contains uid
 *                                          (Run Mode co-location records)
 *   - gym_session_crosses where userIds array-contains uid
 *                                          (Gym Mode co-presence records)
 *   - event_session_crosses where userIds array-contains uid
 *                                          (Event Mode co-presence records)
 *   - gym_presence/{uid}                   (Gym Mode dwell clock)
 *   - event_going where uid == uid         ("I'm going" records; each one also
 *                                           lowers its event's public count)
 *   - moderation_events where uid == uid   (Cloud Vision photo-screening
 *                                           records incl. Google's SafeSearch
 *                                           scoring — backlog B3)
 *   - idempotencyKeys range {uid}:*        (deduplication keys)
 *   - reports where reporterId == uid      (reports filed by user — hard delete)
 *   - reports where reportedId == uid      (reports about user — anonymised per
 *                                           Art. 17(3)(e): reportedId set to "[deleted]",
 *                                           document retained for legal defence)
 *   - matches where userA == uid           (matches as initiator)
 *   - matches where userB == uid           (matches as recipient)
 *   - rateLimits range {uid}:*             (rate limit counters)
 *
 * Also deletes:
 *   - Cloudflare R2: users/{uid}/, intercepts/{uid}/, reports/{uid}/
 *   - Upstash Redis: every key naming this uid — see redis_erasure.ts. The
 *     load-bearing one is `encounter_count:{uidA}_{uidB}`, which held a
 *     two-named-people proximity record for 90 days.
 *   - Firebase Auth: account record
 *
 * A GDPR audit log entry is kept in gdprRequests for 2 years (Firestore TTL).
 */
export const deleteUserAccount = onCall(
    { maxInstances: 10, enforceAppCheck: ENFORCE_APP_CHECK, region: "europe-west1" },
    async (request) => {
        const uid = requireAuth(request);

        // Rate limit: max 1 deletion per day
        await checkRateLimit(uid, "deleteUserAccount", {
            maxRequests: 1,
            windowMs: 86_400_000,
        });

        // Log the GDPR request with 2-year TTL
        const gdprRef = await db.collection("gdprRequests").add({
            uid,
            type: "delete",
            status: "processing",
            requestedAt: FieldValue.serverTimestamp(),
            ttl: twoYearsFromNow(), // TTL — auto-deleted by Firestore after 2 years
        });

        try {
            // 1. Delete user profile (single doc — direct batch delete)
            //
            //    `drafts/{uid}` is here because it is a SECOND copy of the
            //    profile, not a scratch file. The registration flow checkpoints
            //    the whole payload to it on every step
            //    (registration_flow.dart → auth_repository.updateRegistrationDraft),
            //    religion and ethnicity included — the two Art. 9 special-category
            //    fields. It has no TTL, so an abandoned signup left them in
            //    Firestore permanently, and an erasure request did not reach them.
            const profileBatch = db.batch();
            profileBatch.delete(db.collection("users").doc(uid));
            profileBatch.delete(db.collection("proximity").doc(uid));
            profileBatch.delete(db.collection("drafts").doc(uid));
            //    `paywall_state/{uid}`: lifetime-cancel count and the discounts
            //    offered (paywall_offers.functions.ts). Server-only, no TTL.
            profileBatch.delete(db.collection("paywall_state").doc(uid));
            await profileBatch.commit();

            // 1b. Delete the viewedRecaps subcollection. Must be explicit —
            //     deleting users/{uid} above does not remove it.
            await deleteViewedRecaps(uid);

            // 2. Delete waves sent by user
            const wavesSent = await db.collection("waves").where("fromUid", "==", uid).get();
            await deleteBatch(wavesSent.docs.map((d) => d.ref));

            // 3. Delete waves received by user
            const wavesReceived = await db.collection("waves").where("toUid", "==", uid).get();
            await deleteBatch(wavesReceived.docs.map((d) => d.ref));

            // 4. Delete proximity_events involving user
            const proximityEventsSent = await db
                .collection("proximity_events")
                .where("fromUid", "==", uid)
                .get();
            await deleteBatch(proximityEventsSent.docs.map((d) => d.ref));

            const proximityEventsReceived = await db
                .collection("proximity_events")
                .where("toUid", "==", uid)
                .get();
            await deleteBatch(proximityEventsReceived.docs.map((d) => d.ref));

            // 5. Delete proximity_notifications involving user
            //    Documents store users: [fromUid, toUid] array
            const proximityNotifs = await db
                .collection("proximity_notifications")
                .where("users", "array-contains", uid)
                .get();
            await deleteBatch(proximityNotifs.docs.map((d) => d.ref));

            // 5b. Remove deleted user UID from other users' block arrays (GDPR Art. 17)
            const blockersOf = await db.collection("users")
                .where("blockedUserIds", "array-contains", uid)
                .get();
            if (!blockersOf.empty) {
                const BATCH_LIMIT = 499;
                for (let i = 0; i < blockersOf.docs.length; i += BATCH_LIMIT) {
                    const chunk = blockersOf.docs.slice(i, i + BATCH_LIMIT);
                    const cleanBatch = db.batch();
                    chunk.forEach((doc) => {
                        cleanBatch.update(doc.ref, {
                            blockedUserIds: FieldValue.arrayRemove(uid),
                            blockedBy: FieldValue.arrayRemove(uid),
                        });
                    });
                    await cleanBatch.commit();
                }
                console.log(`[GDPR] Removed block references from ${blockersOf.size} user(s) for ${uid.substring(0, 8)}...`);
            }

            // 5c. Delete Run Mode crossing records involving this user.
            //     BLOCKER-RUNCROSS-RETENTION. `active_run_crosses/{crossId}`
            //     records that two IDENTIFIED users were physically co-located.
            //     Its `expiresAt` is read only as a logic gate
            //     (run_cross.functions.ts:44 refuses an expired cross); the TTL
            //     policy enforces Art. 5(1)(e) storage limitation, but a
            //     best-effort sweep is not a mechanism for an Art. 17 erasure
            //     request — same reasoning as the finder subcollection below.
            //     Deletes the whole document, not just this user's UID from the
            //     array: the record's entire subject matter is the pairing.
            const runCrosses = await db
                .collection("active_run_crosses")
                .where("userIds", "array-contains", uid)
                .get();
            await deleteBatch(runCrosses.docs.map((d) => d.ref));

            // 5d. Delete Gym Mode records involving this user. D-145-1.
            //     Same class of record as 5c, and the same reasoning applies:
            //     `gym_session_crosses/{crossId}` records that two IDENTIFIED
            //     users were co-present at a named gym for 15min+, and its
            //     `expiresAt` TTL enforces Art. 5(1)(e) storage limitation but
            //     is not a mechanism for an Art. 17 erasure request.
            //     Deletes the whole document rather than removing this UID from
            //     `userIds`: the record's entire subject matter is the pairing,
            //     and a one-element remainder still describes an encounter with
            //     a now-erased user.
            const gymCrosses = await db
                .collection("gym_session_crosses")
                .where("userIds", "array-contains", uid)
                .get();
            await deleteBatch(gymCrosses.docs.map((d) => d.ref));

            // 5e. Delete live Event/Gym crosses involving this user.
            //     Same class of record as 5c and 5d: active_mode_crosses
            //     records that two IDENTIFIED users were co-present at a named
            //     event or gym. Its expiresAt TTL satisfies Art. 5(1)(e)
            //     storage limitation, but a best-effort sweep is not a
            //     mechanism for an Art. 17 erasure request.
            //     Deletes the whole document rather than removing this uid from
            //     userIds: the record's entire subject matter is the pairing,
            //     and a one-element remainder still describes an encounter.
            const modeCrosses = await db
                .collection("active_mode_crosses")
                .where("userIds", "array-contains", uid)
                .get();
            await deleteBatch(modeCrosses.docs.map((d) => d.ref));

            //     `event_session_crosses` is the same class of record for Event
            //     Mode, added 2026-09-10 with the collection itself rather than
            //     after it — a co-presence store that ships without its erasure
            //     step is how `drafts`, `viewedRecaps` and Redis all ended up in
            //     the S177 findings. Same reasoning as gym above: the whole
            //     document goes, because the pairing IS the subject matter.
            const eventCrosses = await db
                .collection("event_session_crosses")
                .where("userIds", "array-contains", uid)
                .get();
            await deleteBatch(eventCrosses.docs.map((d) => d.ref));

            //     `gym_presence/{uid}` is keyed by UID and holds the dwell clock
            //     (gymId, firstSeenAt, lastSeenAt, activated). It writes an
            //     `expiresAt` (gym_presence.ts:219, GYM_PRESENCE_TTL_HOURS), but
            //     a TTL is best-effort expiry and never an Art. 17 erasure — the
            //     same distinction 5c draws. Deleted explicitly here.
            await deleteBatch([db.collection("gym_presence").doc(uid)]);

            //     `event_presence/{uid}` is the Event Mode twin of the doc
            //     above — same shape, same best-effort `expiresAt`, same
            //     reason it cannot stand in for an Art. 17 erasure.
            await deleteBatch([db.collection("event_presence").doc(uid)]);

            //     `event_going/{eventId}_{uid}` — "I'm going" (ADR-028). Not
            //     keyed by UID alone, so it is a query, and each record also
            //     drops its event's public count. See eraseEventGoing.
            await eraseEventGoing(uid);

            // 5e. Delete Cloud Vision photo-screening records. Backlog B3.
            //     `moderation_events/{sha256(objectKey)}` holds this user's uid,
            //     the R2 object key of a photo they uploaded, and Google's full
            //     SafeSearch scoring of it (adult / racy / violence / medical /
            //     spoof). For a REJECTED photo the object itself is already
            //     deleted, so this record is the only remaining trace that the
            //     upload ever happened — which makes leaving it behind after an
            //     erasure request the sharpest version of the problem, not the
            //     mildest.
            //     Same two-mechanism rule as 5c and 5d: `expiresAt` +
            //     MODERATION_EVENT_RETENTION_DAYS bounds the record under
            //     Art. 5(1)(e), and this sweep is the Art. 17 half. The TTL is
            //     best-effort and asynchronous and has never been an answer to
            //     an erasure request (Rule #171).
            //     Equality on a single field — Firestore indexes that
            //     automatically, so this needs no entry in firestore.indexes.json.
            const moderationEvents = await db
                .collection("moderation_events")
                .where("uid", "==", uid)
                .get();
            await deleteBatch(moderationEvents.docs.map((d) => d.ref));

            // 6. Delete idempotency keys for this user (format: {uid}:{requestId})
            const idempotencyKeys = await db
                .collection("idempotencyKeys")
                .where("__name__", ">=", `${uid}:`)
                .where("__name__", "<=", `${uid}:\uf8ff`)
                .get();
            await deleteBatch(idempotencyKeys.docs.map((d) => d.ref));

            // 7a. Delete reports filed BY this user (user is reporter — full erase)
            const reportsFiled = await db
                .collection("reports")
                .where("reporterId", "==", uid)
                .get();
            await deleteBatch(reportsFiled.docs.map((d) => d.ref));

            // 7b. Anonymise reports ABOUT this user (user is reported subject).
            //     GDPR Art. 17(3)(e) exemption: moderation evidence retained for legal defence.
            //     reportedId is replaced with "[deleted]" — no PII remains in the document.
            const reportsAbout = await db
                .collection("reports")
                .where("reportedId", "==", uid)
                .get();
            if (!reportsAbout.empty) {
                const anonymiseBatch = db.batch();
                reportsAbout.docs.forEach((doc) => {
                    anonymiseBatch.update(doc.ref, { reportedId: "[deleted]" });
                });
                await anonymiseBatch.commit();
                console.log(`[GDPR] Anonymised ${reportsAbout.size} report(s) about user ${uid.substring(0, 8)}... (Art. 17(3)(e))`);
            }

            // 8. Delete matches involving user.
            //    Firestore does NOT cascade subcollection deletes, so the
            //    `finder` subcollection — which holds RAW {lat,lng,accuracy}
            //    written by ADR-010's Precise Finder (finder.functions.ts) —
            //    must be purged explicitly. The finder/expireAt TTL would
            //    eventually sweep it, but a best-effort ~24 h sweep is not an
            //    acceptable mechanism for an Art. 17 erasure request.
            const matchesAsA = await db.collection("matches").where("userA", "==", uid).get();
            const matchesAsB = await db.collection("matches").where("userB", "==", uid).get();

            await deleteFinderSubcollections([...matchesAsA.docs, ...matchesAsB.docs]);

            await deleteBatch(matchesAsA.docs.map((d) => d.ref));
            await deleteBatch(matchesAsB.docs.map((d) => d.ref));

            // 9. Delete rate limit entries for this user (format: {uid}:{endpoint})
            const rateLimits = await db
                .collection("rateLimits")
                .where("__name__", ">=", `${uid}:`)
                .where("__name__", "<=", `${uid}:\uf8ff`)
                .get();
            await deleteBatch(rateLimits.docs.map((d) => d.ref));

            // 10. Delete all R2 photos and files for this user (GDPR Art. 17)
            await deleteR2UserFiles(uid);

            // 10b. Delete every Redis key naming this user.
            //      Until this existed, erasure covered Firestore + R2 + Auth and
            //      silently stopped there. The key that mattered is
            //      `encounter_count:{uidA}_{uidB}` — a 90-day record that two
            //      named people were in proximity, i.e. exactly the "encounter
            //      history" Truth Table E4b says we do not keep. Never throws;
            //      see redis_erasure.ts.
            await deleteRedisUserKeys(uid);

            // 11. Delete Firebase Auth account
            await auth.deleteUser(uid);

            // Mark GDPR log as completed (kept for 2 years per TTL)
            await gdprRef.update({
                status: "completed",
                completedAt: FieldValue.serverTimestamp(),
            });

            console.log(`[GDPR] Account fully deleted (Firestore + R2 + Auth): ${uid.substring(0, 8)}...`);
            return { success: true, message: "All data has been permanently deleted." };
        } catch (error) {
            await gdprRef.update({
                status: "failed",
                error: String(error),
                completedAt: FieldValue.serverTimestamp(),
            });

            console.error(`[GDPR] Deletion failed for ${uid.substring(0, 8)}...:`, error);
            throw new HttpsError("internal", "Account deletion failed.");
        }
    }
);
