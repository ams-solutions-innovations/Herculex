/**
 * Tremble — Redis erasure (GDPR Art. 17)
 *
 * `deleteUserAccount` swept Firestore, R2 and the Auth record and never touched
 * Redis at all — the GDPR module did not import the client. Four key families
 * outlived the account they described, the longest by ninety days:
 *
 *   | key                                            | TTL      |
 *   |------------------------------------------------|----------|
 *   | `encounter_count:{uidA}_{uidB}`                 | 90 days  |
 *   | `wave-delivery:{waveId}:recipient:{uid}:{...}`  | 24 hours |
 *   | `prox_cooldown:{uidA}_{uidB}`                   | 30 min   |
 *   | `intercept:{targetUid}:{senderUid}[:{type}]`    | 10 min   |
 *   | `mode_cross_live:{uidA}_{uidB}`                 | 5 min    |
 *   | `global_throttle:{uid}` · `wave_dedup:{a}_{b}`  | 10 / 5 m |
 *   | `finder_invite:{matchId}:{windowId}:{uid}`     | 30 min   |
 *   | `nm_mode:{mode}:{YYYY-MM}:{ownerUid}_{otherUid}` | 35 days  |
 *
 * `finder_invite` names both people through the match id (`{uidA}_{uidB}`) and
 * the caller again at the end, so the scan below finds it for either of them.
 * `finder_invite.test.ts` runs this very function against it.
 *
 * `nm_mode` is the "this person has counted that person in this mode this month"
 * marker behind the per-mode missed-chance count (`proximity/near_miss.ts`).
 * There is one for EACH person of a pair (each is counted in their own month),
 * owner first, and it names both people, so the scan finds it for either of
 * them; `near_miss_mode_erasure.test.ts` runs this function against it. Truth
 * Table E4c.
 *
 * The 90-day one is the reason this file exists. `encounter_count` names BOTH
 * users in the key itself, so it is a record that two specific people were near
 * each other — not the anonymous integer the Near Miss tally (Truth Table E4b)
 * is described as. Deleting an account has to take it with them.
 *
 * ## Why SCAN and not constructed keys
 *
 * Every family above embeds the uid as a literal substring, but three of them
 * embed it as one half of a PAIR whose other half we do not know at deletion
 * time. There is no index from uid → partner uids, so the keys cannot be
 * reconstructed; they have to be found. `SCAN … MATCH *{uid}*` is O(keyspace),
 * which is acceptable here precisely because erasure is rare and manual —
 * this runs on a human-initiated request, never on a hot path.
 *
 * ## What this deliberately does NOT delete
 *
 * `wave-delivery:{waveId}:…` keys for waves this user SENT do not carry the
 * sender's uid — they carry the waveId and the RECIPIENT's uid. They are
 * bookkeeping about delivery to someone else, they expire in 24 hours, and
 * matching them would mean scanning for wave ids we have already deleted from
 * Firestore. Left to their TTL, on purpose.
 */

import { getRedis } from "../../core/redis";

/** Upstash caps a single request; keep pages small enough to stay well under it. */
const SCAN_PAGE_SIZE = 500;

/** A stuck cursor must never spin forever inside a callable. */
const MAX_SCAN_PAGES = 200;

/** Redis rejects an unbounded variadic DEL; delete in batches. */
const DELETE_BATCH_SIZE = 100;

/**
 * Delete every Redis key that names this uid.
 *
 * Never throws. Erasure has already removed the Firestore and R2 record by the
 * time this runs, and a Redis outage must not fail the request or leave the
 * caller thinking their account survived — every key this misses expires on its
 * own within 90 days. Failures are logged loudly instead.
 *
 * @returns how many keys were removed (0 on any failure).
 */
export async function deleteRedisUserKeys(uid: string): Promise<number> {
    if (!uid) return 0;

    try {
        const redis = getRedis();
        const matched = new Set<string>();

        let cursor = "0";
        let pages = 0;

        do {
            const [nextCursor, keys] = await redis.scan(cursor, {
                match: `*${uid}*`,
                count: SCAN_PAGE_SIZE,
            });

            for (const key of keys) matched.add(key);

            cursor = nextCursor;
            pages += 1;
        } while (cursor !== "0" && pages < MAX_SCAN_PAGES);

        if (cursor !== "0") {
            console.warn(
                `[GDPR] Redis scan hit the ${MAX_SCAN_PAGES}-page ceiling for ` +
                `${uid.substring(0, 8)}... — some keys were left to expire.`
            );
        }

        const keys = [...matched];
        if (keys.length === 0) {
            console.log(`[GDPR] Redis: no keys for user ${uid.substring(0, 8)}...`);
            return 0;
        }

        for (let i = 0; i < keys.length; i += DELETE_BATCH_SIZE) {
            const batch = keys.slice(i, i + DELETE_BATCH_SIZE);
            await redis.del(...batch);
        }

        console.log(
            `[GDPR] Redis: deleted ${keys.length} keys for user ${uid.substring(0, 8)}...`
        );
        return keys.length;
    } catch (error) {
        // Deliberately swallowed — see the doc comment above.
        console.error(
            `[GDPR] Redis erasure FAILED for ${uid.substring(0, 8)}... ` +
            "Keys will expire on their own TTL (up to 90 days).",
            error
        );
        return 0;
    }
}
