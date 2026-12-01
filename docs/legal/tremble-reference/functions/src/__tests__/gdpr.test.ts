/**
 * Tremble — GDPR Functions Unit Tests
 *
 * TDD: write tests first, expect RED before implementation.
 *
 * Mocks: firebase-admin/firestore, firebase-admin/auth,
 *        middleware/authGuard, middleware/rateLimit, @aws-sdk/client-s3
 */

import { describe, it, expect, jest, beforeEach } from "@jest/globals";

// ── Middleware mocks ──────────────────────────────────────────────────────

const TEST_UID = "gdpr-test-001";

jest.mock("../middleware/authGuard", () => ({
    requireAuth: jest.fn(() => TEST_UID),
}));

jest.mock("../middleware/rateLimit", () => ({
    checkRateLimit: jest.fn().mockImplementation(() => Promise.resolve()),
}));

// ── AWS S3 mock ───────────────────────────────────────────────────────────

jest.mock("@aws-sdk/client-s3", () => ({
    S3Client: jest.fn().mockImplementation(() => ({
        send: jest.fn().mockImplementation(() => Promise.resolve({ Contents: [], IsTruncated: false })),
    })),
    ListObjectsV2Command: jest.fn(),
    DeleteObjectsCommand: jest.fn(),
}));

// ── Config mock ───────────────────────────────────────────────────────────

jest.mock("../config/env", () => ({
    getConfig: jest.fn(() => ({
        r2: {
            endpoint: "https://example.r2.cloudflarestorage.com",
            accessKeyId: "test-key",
            secretAccessKey: "test-secret",
            bucketName: "test-bucket",
        },
    })),
}));

// ── Upstash Redis mock ────────────────────────────────────────────────────
//
// Erasure sweeps Redis as of 2026-09-01 (gap G3). The scan is stateful — it
// pages until the cursor returns to "0" — so the mock has to model the cursor
// or the loop never terminates.

const mockRedisScan = jest.fn();
const mockRedisDel = jest.fn().mockImplementation(() => Promise.resolve(1));

/** Queue one page of SCAN results, then a terminating empty page. */
function setRedisKeys(keys: string[]) {
    mockRedisScan.mockReset();
    mockRedisScan.mockImplementation(() => Promise.resolve(["0", keys]));
}

jest.mock("../core/redis", () => ({
    getRedis: jest.fn(() => ({
        scan: mockRedisScan,
        del: mockRedisDel,
    })),
}));

// ── Firebase Auth mock ────────────────────────────────────────────────────

const mockDeleteUser = jest.fn().mockImplementation(() => Promise.resolve());

jest.mock("firebase-admin/auth", () => ({
    getAuth: jest.fn(() => ({
        deleteUser: mockDeleteUser,
    })),
}));

// ── Firebase Functions mock ───────────────────────────────────────────────

jest.mock("firebase-functions/v2/https", () => ({
    onCall: jest.fn((_, fn) => fn),
    HttpsError: class HttpsError extends Error {
        code: string;
        constructor(code: string, message: string) {
            super(message);
            this.code = code;
        }
    },
}));

// ── Firestore mock helpers ────────────────────────────────────────────────

/** Returns a fake QuerySnapshot with N fake docs */
/**
 * Snapshot of documents whose refs expose `.collection(name)`, so code under
 * test can walk into a subcollection the way it does against real Firestore.
 * `subCount` is how many documents each such subcollection contains.
 */
function fakeSnapshot(count: number, subCount = 0) {
    const docs = Array.from({ length: count }, (_, i) => ({
        id: `doc-${i}`,
        ref: {
            id: `doc-${i}`,
            collection: jest.fn((sub: string) => ({
                get: jest.fn().mockImplementation(() =>
                    Promise.resolve(fakeSubSnapshot(`doc-${i}`, sub, subCount)),
                ),
            })),
        },
        data: () => ({ uid: TEST_UID }),
    }));
    return { docs, empty: count === 0 };
}

function fakeSubSnapshot(parentId: string, sub: string, count: number) {
    const docs = Array.from({ length: count }, (_, i) => ({
        id: `${sub}-${i}`,
        ref: { id: `${parentId}/${sub}/${sub}-${i}` },
        data: () => ({}),
    }));
    return { docs, empty: count === 0 };
}

/**
 * Ids of every ref passed to batch.delete(), in call order. Some refs in this
 * suite are shaped without an `id`, so the read is defensive.
 */
function deletedRefIds(batchDeleteMock: jest.Mock): string[] {
    return batchDeleteMock.mock.calls.map((call) => {
        const ref = call[0] as { id?: string } | undefined;
        return ref?.id ?? "";
    });
}

/** Records every .collection(name) call and returns controlled snapshots */
// eslint-disable-next-line @typescript-eslint/no-explicit-any
function buildMockDb(collectionOverrides: Record<string, number> = {}, finderDocsPerMatch = 0): { mockDb: any; calledWith: string[]; whereCalls: Array<{ collection: string; fieldPath: string; opStr: string; value: unknown }>; batchCommitMock: jest.Mock; batchDeleteMock: jest.Mock } {
    const calledWith: string[] = [];
    const whereCalls: Array<{ collection: string; fieldPath: string; opStr: string; value: unknown }> = [];
    const batchCommitMock = jest.fn().mockImplementation(() => Promise.resolve());
    const batchDeleteMock = jest.fn();

    const mockBatch = {
        delete: batchDeleteMock,
        update: jest.fn(),
        commit: batchCommitMock,
    };

    const mockDb = {
        collection: jest.fn((name: string) => {
            calledWith.push(name);
            const count = collectionOverrides[name] ?? 0;
            const collectionRef = {
                doc: jest.fn(() => ({
                    get: jest.fn().mockImplementation(() => Promise.resolve({ exists: true, data: () => ({}) })),
                    update: jest.fn().mockImplementation(() => Promise.resolve()),
                    set: jest.fn().mockImplementation(() => Promise.resolve()),
                    delete: jest.fn().mockImplementation(() => Promise.resolve()),
                    // Subcollections hang off a DOCUMENT, not a collection, so
                    // `users/{uid}/viewedRecaps` only reaches the recorder if the
                    // doc ref carries `.collection()` too. Recorded under a
                    // path-ish name so the completeness guard can see it.
                    collection: jest.fn((sub: string) => {
                        calledWith.push(`${name}/*/${sub}`);
                        const subCount = collectionOverrides[`${name}/*/${sub}`] ?? 0;
                        return {
                            get: jest.fn().mockImplementation(() =>
                                Promise.resolve(fakeSnapshot(subCount)),
                            ),
                        };
                    }),
                    ref: { id: "gdpr-doc-ref" },
                })),
                add: jest.fn().mockImplementation(() => Promise.resolve({
                    id: "gdpr-doc-id",
                    update: jest.fn().mockImplementation(() => Promise.resolve()),
                })),
                where: jest.fn((fieldPath: string, opStr: string, value: unknown) => {
                    whereCalls.push({ collection: name, fieldPath, opStr, value });
                    return collectionRef;
                }),
                get: jest.fn().mockImplementation(() => Promise.resolve(
                    fakeSnapshot(count, name === "matches" ? finderDocsPerMatch : 0),
                )),
            };
            return collectionRef;
        }),
        batch: jest.fn(() => mockBatch),
    };

    return { mockDb, calledWith, whereCalls, batchCommitMock, batchDeleteMock };
}

// ── Firestore module mock (set up before imports) ─────────────────────────

const firestoreMockState = {
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    mockDb: null as any,
};

// Proxy: db.collection/batch always delegates to firestoreMockState.mockDb
// so module-level `const db = getFirestore()` still picks up per-test mocks.
jest.mock("firebase-admin/firestore", () => ({
    getFirestore: jest.fn(() => ({
        // eslint-disable-next-line @typescript-eslint/no-explicit-any
        collection: (...args: any[]) => firestoreMockState.mockDb?.collection(...args),
        // eslint-disable-next-line @typescript-eslint/no-explicit-any
        batch: (...args: any[]) => firestoreMockState.mockDb?.batch(...args),
        // eslint-disable-next-line @typescript-eslint/no-explicit-any
        runTransaction: (...args: any[]) => firestoreMockState.mockDb?.runTransaction?.(...args),
    })),
    FieldValue: {
        serverTimestamp: jest.fn(() => "SERVER_TIMESTAMP"),
        arrayUnion: jest.fn((...args: unknown[]) => args),
        arrayRemove: jest.fn((...args: unknown[]) => args),
    },
    Timestamp: {
        fromDate: jest.fn((d: Date) => ({ _seconds: Math.floor(d.getTime() / 1000) })),
    },
    DocumentReference: jest.fn(),
}));

// ─────────────────────────────────────────────────────────────────────────
// Tests
// ─────────────────────────────────────────────────────────────────────────

describe("GDPR Functions", () => {
    beforeEach(() => {
        jest.clearAllMocks();
    });

    // ── Case 1: unauthenticated request rejected ──────────────────────────

    describe("Case 1 — unauthenticated request rejected", () => {
        it("deleteUserAccount rejects unauthenticated request", async () => {
            const { requireAuth } = await import("../middleware/authGuard");
            const HttpsErrorClass = (await import("firebase-functions/v2/https")).HttpsError;

            (requireAuth as jest.MockedFunction<typeof requireAuth>).mockImplementationOnce(() => {
                throw new HttpsErrorClass("unauthenticated", "Not authenticated");
            });

            const { mockDb } = buildMockDb();
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await expect(handler({ auth: null })).rejects.toMatchObject({ code: "unauthenticated" });
        });
    });

    // ── Case 2: deleteUserAccount queries all expected collections ────────

    describe("Case 2 — deleteUserAccount queries all 18 expected collections", () => {
        it("calls collection() for all required collections and deletes auth", async () => {
            const { mockDb, calledWith, whereCalls } = buildMockDb({
                waves: 1,
                proximity_events: 1,
                proximity_notifications: 1,
                matches: 1,
                rateLimits: 1,
                reports: 1,
                idempotencyKeys: 0,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // Must delete from all expected collections
            expect(calledWith).toContain("users");
            expect(calledWith).toContain("proximity");
            expect(calledWith).toContain("waves");
            expect(calledWith).toContain("proximity_events");
            expect(calledWith).toContain("proximity_notifications");
            expect(calledWith).toContain("idempotencyKeys");
            expect(calledWith).toContain("reports");
            expect(calledWith).toContain("matches");
            expect(calledWith).toContain("rateLimits");
            expect(calledWith).toContain("gdprRequests");
            expect(calledWith).toContain("active_run_crosses");
            expect(calledWith).toContain("gym_session_crosses");
            expect(calledWith).toContain("event_session_crosses");
            expect(calledWith).toContain("gym_presence");
            expect(calledWith).toContain("moderation_events");
            expect(calledWith).toContain("drafts");
            expect(calledWith).toContain("users/*/viewedRecaps");

            // Completeness guard (D-145-1). The assertions above are toContain,
            // so they can only catch a collection REMOVED from the purge — never
            // one that was never added. gym_session_crosses/gym_presence went
            // unpurged from launch precisely because nothing pinned the full set.
            // Adding a user-data collection must now either appear here or fail.
            //
            // 2026-09-01: `drafts` and `users/*/viewedRecaps` added — both were
            // missed the same way, and the subcollection was missed twice over
            // because Firestore does not cascade. Anything nested must be listed
            // as `parent/*/child` or this guard cannot see it.
            //
            // 2026-09-10: `event_session_crosses` added — and this guard is why
            // it was not forgotten. The collection was created the same day
            // (ADR-007 §9.2) and this list failed on the first full run, before
            // the code was committed. That is the point of pinning the complete
            // set rather than only asserting what is present.
            expect([...new Set(calledWith)].sort()).toEqual([
                "active_mode_crosses",
                "active_run_crosses",
                "drafts",
                "event_going",
                "event_presence",
                "event_session_crosses",
                "gdprRequests",
                "gym_presence",
                "gym_session_crosses",
                "idempotencyKeys",
                "matches",
                "moderation_events",
                "paywall_state",
                "proximity",
                "proximity_events",
                "proximity_notifications",
                "rateLimits",
                "reports",
                "users",
                "users/*/viewedRecaps",
                "waves",
            ]);

            // waves queried twice: fromUid + toUid
            expect(calledWith.filter((c) => c === "waves").length).toBeGreaterThanOrEqual(2);
            // matches queried twice: userA + userB
            expect(calledWith.filter((c) => c === "matches").length).toBeGreaterThanOrEqual(2);

            const proximityEventWhereCalls = whereCalls.filter((call) => call.collection === "proximity_events");
            expect(proximityEventWhereCalls).toEqual([
                { collection: "proximity_events", fieldPath: "fromUid", opStr: "==", value: TEST_UID },
                { collection: "proximity_events", fieldPath: "toUid", opStr: "==", value: TEST_UID },
            ]);

            // Auth account deleted
            expect(mockDeleteUser).toHaveBeenCalledWith(TEST_UID);
        });
    });

    // ── Case 2f: gap G4 — drafts/{uid} holds Art. 9 data and must be erased ──

    describe("Case 2f — deleteUserAccount erases drafts/{uid} (gap G4, Art. 9)", () => {
        it("deletes the registration draft in the same batch as the profile", async () => {
            const { mockDb, calledWith, batchDeleteMock } = buildMockDb({});
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // The draft is a SECOND copy of the profile — religion and ethnicity
            // included — written on every registration step. It has no TTL, so an
            // abandoned signup left special-category data in Firestore forever.
            expect(calledWith).toContain("drafts");
            expect(batchDeleteMock).toHaveBeenCalled();
        });
    });

    // ── Case 2j: Task 4 (20261120-code-backlog) — paywall_state/{uid} ─────

    describe("Case 2j — deleteUserAccount erases paywall_state/{uid} (Art. 17)", () => {
        it("account deletion deletes paywall_state/{uid}", async () => {
            const { mockDb, batchDeleteMock } = buildMockDb({});
            // Tag each doc ref with its path so the batch's deletes can be read back.
            const originalCollection = mockDb.collection;
            mockDb.collection = jest.fn((name: string) => {
                const ref = originalCollection(name);
                const originalDoc = ref.doc;
                ref.doc = jest.fn((id: string) => ({ ...originalDoc(id), id: `${name}/${id}` }));
                return ref;
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // How often a lifetime purchase was cancelled, and which discounts
            // were offered, is a record about an identified person. It has no
            // TTL, so erasure is the only thing that removes it.
            expect(deletedRefIds(batchDeleteMock)).toContain(`paywall_state/${TEST_UID}`);
        });
    });

    // ── Case 2g: gap G5 — the viewedRecaps subcollection must be erased ───

    describe("Case 2g — deleteUserAccount erases users/{uid}/viewedRecaps (gap G5)", () => {
        it("deletes every viewedRecaps doc, which the parent delete does not cascade", async () => {
            const { mockDb, batchDeleteMock } = buildMockDb({
                "users/*/viewedRecaps": 3,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // Each doc ID is a match id, event id, gym id or ANOTHER user's uid,
            // so a surviving row links two people and a timestamp.
            const ids = deletedRefIds(batchDeleteMock);
            expect(ids).toContain("doc-0");
            expect(ids).toContain("doc-1");
            expect(ids).toContain("doc-2");
        });

        it("is a no-op when the user closed no recaps", async () => {
            const { mockDb, calledWith } = buildMockDb({});
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await expect(handler({ auth: { uid: TEST_UID } })).resolves.toBeDefined();
            expect(calledWith).toContain("users/*/viewedRecaps");
        });
    });

    // ── Case 2h: gap G3 — Redis must be swept, incl. the 90-day pair key ──

    describe("Case 2h — deleteUserAccount sweeps Redis (gap G3)", () => {
        it("scans for every key naming the uid and deletes them", async () => {
            setRedisKeys([
                `encounter_count:${TEST_UID}_other-uid`,
                `prox_cooldown:${TEST_UID}_other-uid`,
                `global_throttle:${TEST_UID}`,
            ]);
            const { mockDb } = buildMockDb({});
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // Pair keys embed the uid as one half of a pair whose other half is
            // unknown at deletion time, so they must be FOUND, not constructed.
            expect(mockRedisScan).toHaveBeenCalledWith(
                "0",
                expect.objectContaining({ match: `*${TEST_UID}*` }),
            );
            expect(mockRedisDel).toHaveBeenCalledWith(
                `encounter_count:${TEST_UID}_other-uid`,
                `prox_cooldown:${TEST_UID}_other-uid`,
                `global_throttle:${TEST_UID}`,
            );
        });

        it("does not call del when the user has no Redis keys", async () => {
            setRedisKeys([]);
            const { mockDb } = buildMockDb({});
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            expect(mockRedisDel).not.toHaveBeenCalled();
        });

        it("still completes the erasure when Redis is unavailable", async () => {
            // A Redis outage must not fail the request or leave the caller
            // believing their account survived — every missed key expires on
            // its own within 90 days.
            mockRedisScan.mockReset();
            mockRedisScan.mockImplementation(() => Promise.reject(new Error("upstash down")));
            const { mockDb } = buildMockDb({});
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await expect(handler({ auth: { uid: TEST_UID } })).resolves.toBeDefined();
            expect(mockDeleteUser).toHaveBeenCalledWith(TEST_UID);
        });
    });

    // ── Case 2b: AUDIT-002 — the finder subcollection must be erased ──────

    describe("Case 2b — deleteUserAccount purges the finder subcollection (AUDIT-002)", () => {
        it("deletes every finder location doc under each match before deleting the match", async () => {
            // 1 match as userA + 1 as userB, each holding 2 finder docs
            // (one per participant) → 4 raw-coordinate docs must be erased.
            const { mockDb, batchDeleteMock } = buildMockDb({ matches: 1 }, 2);
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            const deletedIds = deletedRefIds(batchDeleteMock);
            const finderDeletes = deletedIds.filter((id) => id.includes("/finder/"));

            // Firestore does not cascade — without the explicit purge these
            // raw {lat,lng,accuracy} docs survive the erasure request.
            expect(finderDeletes).toHaveLength(4);
            expect(finderDeletes).toEqual(
                expect.arrayContaining([
                    "doc-0/finder/finder-0",
                    "doc-0/finder/finder-1",
                ]),
            );
        });

        it("erases the finder docs BEFORE the parent match doc", async () => {
            const { mockDb, batchDeleteMock } = buildMockDb({ matches: 1 }, 1);
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            const deletedIds = deletedRefIds(batchDeleteMock);
            const firstFinder = deletedIds.findIndex((id) => id.includes("/finder/"));
            const firstMatch = deletedIds.findIndex((id) => id === "doc-0");

            expect(firstFinder).toBeGreaterThanOrEqual(0);
            expect(firstMatch).toBeGreaterThanOrEqual(0);
            // Deleting the parent first would orphan the subcollection and make
            // the coordinates unreachable — TTL-only cleanup, which is the bug.
            expect(firstFinder).toBeLessThan(firstMatch);
        });

        it("is a no-op when the user has no matches", async () => {
            const { mockDb, batchDeleteMock } = buildMockDb({ matches: 0 }, 2);
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            const finderDeletes = deletedRefIds(batchDeleteMock)
                .filter((id) => id.includes("/finder/"));
            expect(finderDeletes).toHaveLength(0);
        });
    });

    // ── Case 2c: BLOCKER-RUNCROSS-RETENTION — crossing records must be erased ──

    describe("Case 2c — deleteUserAccount erases active_run_crosses (Art. 17)", () => {
        it("queries the collection by userIds array-contains and deletes every match", async () => {
            const { mockDb, calledWith, whereCalls, batchDeleteMock } = buildMockDb({
                active_run_crosses: 2,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // A record that two identified users were physically co-located is
            // personal data of BOTH — the 30-minute TTL is storage limitation
            // (Art. 5(1)(e)), not erasure (Art. 17).
            expect(calledWith).toContain("active_run_crosses");
            expect(whereCalls.filter((c) => c.collection === "active_run_crosses")).toEqual([
                {
                    collection: "active_run_crosses",
                    fieldPath: "userIds",
                    opStr: "array-contains",
                    value: TEST_UID,
                },
            ]);

            const deletedIds = deletedRefIds(batchDeleteMock);
            expect(deletedIds).toEqual(expect.arrayContaining(["doc-0", "doc-1"]));
        });

        it("is a no-op when the user has no crossings", async () => {
            const { mockDb, calledWith, batchDeleteMock } = buildMockDb({
                active_run_crosses: 0,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            expect(calledWith).toContain("active_run_crosses");
            expect(deletedRefIds(batchDeleteMock)).not.toContain("doc-0");
        });
    });

    // ── Case 2d: D-145-1 — Gym Mode records must be erased ──────────────

    describe("Case 2d — deleteUserAccount erases Gym Mode records (Art. 17)", () => {
        it("deletes gym_session_crosses by userIds array-contains, and gym_presence by UID", async () => {
            const { mockDb, calledWith, whereCalls, batchDeleteMock } = buildMockDb({
                gym_session_crosses: 2,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // A record that two identified users were co-present at a NAMED gym
            // for 15min+ is personal data of both. Same reasoning as Case 2c:
            // the expiresAt TTL is storage limitation, not erasure.
            expect(calledWith).toContain("gym_session_crosses");
            expect(whereCalls.filter((c) => c.collection === "gym_session_crosses")).toEqual([
                {
                    collection: "gym_session_crosses",
                    fieldPath: "userIds",
                    opStr: "array-contains",
                    value: TEST_UID,
                },
            ]);
            expect(deletedRefIds(batchDeleteMock)).toEqual(
                expect.arrayContaining(["doc-0", "doc-1"]),
            );

            // The dwell clock is keyed by UID, so it is a direct doc delete with
            // no query — assert the collection was reached at all.
            expect(calledWith).toContain("gym_presence");
        });

        it("still purges gym_presence when the user has no crossings", async () => {
            const { mockDb, calledWith, batchDeleteMock } = buildMockDb({
                gym_session_crosses: 0,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // gym_presence is unconditional: a user who never paired with anyone
            // still has a dwell-clock document.
            expect(calledWith).toContain("gym_session_crosses");
            expect(calledWith).toContain("gym_presence");
            expect(deletedRefIds(batchDeleteMock)).not.toContain("doc-0");
        });
    });

    // ── Case 2e: B3 — Cloud Vision screening records must be erased ──────

    describe("Case 2e — deleteUserAccount erases moderation_events (Art. 17)", () => {
        it("queries the collection by uid and deletes every screening record", async () => {
            const { mockDb, calledWith, whereCalls, batchDeleteMock } = buildMockDb({
                moderation_events: 3,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // The record holds the uid, the R2 object key, and Google's full
            // SafeSearch scoring of a photo of this person. For a REJECTED
            // photo the image itself is already gone, so this row is the only
            // surviving trace of the upload — which makes leaving it behind
            // after an erasure request the worst case, not the mildest.
            // The 90-day expiresAt is Art. 5(1)(e) storage limitation and is
            // never an answer to Art. 17 (Rule #171).
            expect(calledWith).toContain("moderation_events");
            expect(whereCalls.filter((c) => c.collection === "moderation_events")).toEqual([
                {
                    collection: "moderation_events",
                    fieldPath: "uid",
                    opStr: "==",
                    value: TEST_UID,
                },
            ]);

            expect(deletedRefIds(batchDeleteMock)).toEqual(
                expect.arrayContaining(["doc-0", "doc-1", "doc-2"]),
            );
        });

        it("is a no-op when the user never uploaded a photo", async () => {
            const { mockDb, calledWith, batchDeleteMock } = buildMockDb({
                moderation_events: 0,
            });
            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            expect(calledWith).toContain("moderation_events");
            expect(deletedRefIds(batchDeleteMock)).not.toContain("doc-0");
        });
    });

    // ── Case 2i: P10 — "I'm going" records must be erased, counts dropped ─

    describe("Case 2i — deleteUserAccount erases event_going and drops each count (Art. 17)", () => {
        type Ref = { collection: string; id: string };
        type Row = Record<string, unknown> | undefined;

        /**
         * A db whose `event_going` and `events` collections are real enough for
         * the erasure step: a transaction reads, buffers its writes and applies
         * them on commit, so what is asserted is the end state — the going docs
         * gone and each event's `goingCount` one lower.
         */
        function buildGoingDb(
            going: Array<{ id: string; eventId: string }>,
            events: Record<string, Row>,
            /** Runs right after the uid query is answered: a change that lands before the transaction. */
            afterQuery: (goingRows: Map<string, Row>) => void = () => undefined,
            /** Makes every transaction fail, as an exhausted retry would. */
            failTransactions = false,
        ) {
            const { mockDb: base } = buildMockDb();
            const goingRows = new Map<string, Row>(
                going.map((g) => [g.id, { uid: TEST_UID, eventId: g.eventId }]),
            );
            const eventRows = new Map<string, Row>(Object.entries(events));
            const rows = (r: Ref) => (r.collection === "events" ? eventRows : goingRows);
            const whereCalls: Array<{ fieldPath: string; opStr: string; value: unknown }> = [];

            const snapshot = (r: Ref) => ({
                exists: rows(r).get(r.id) !== undefined,
                data: () => rows(r).get(r.id),
            });

            const mockDb = {
                ...base,
                collection: (name: string) => {
                    if (name === "event_going") {
                        const query = {
                            where: (fieldPath: string, opStr: string, value: unknown) => {
                                whereCalls.push({ fieldPath, opStr, value });
                                return query;
                            },
                            get: async () => {
                                // A query snapshot holds the data as it was when the
                                // query ran, whatever happens to the rows afterwards.
                                const docs = [...goingRows.entries()].map(([id, row]) => ({
                                    id,
                                    ref: { collection: "event_going", id } as Ref,
                                    data: () => row,
                                }));
                                afterQuery(goingRows);
                                return { docs, empty: docs.length === 0 };
                            },
                        };
                        return query;
                    }
                    if (name === "events") {
                        return { doc: (id: string) => ({ collection: "events", id }) as Ref };
                    }
                    return base.collection(name);
                },
                runTransaction: async (fn: (tx: unknown) => Promise<unknown>) => {
                    if (failTransactions) throw new Error("transaction aborted");
                    const writes: Array<() => void> = [];
                    const tx = {
                        get: async (r: Ref) => snapshot(r),
                        update: (r: Ref, data: Record<string, unknown>) => {
                            writes.push(() => rows(r).set(r.id, { ...(rows(r).get(r.id) ?? {}), ...data }));
                        },
                        delete: (r: Ref) => {
                            writes.push(() => rows(r).delete(r.id));
                        },
                    };
                    const result = await fn(tx);
                    writes.forEach((w) => w());
                    return result;
                },
            };
            return { mockDb, goingRows, eventRows, whereCalls };
        }

        async function erase() {
            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;
            return handler({ auth: { uid: TEST_UID } });
        }

        it("queries event_going by uid, deletes each doc and lowers that event's count by one", async () => {
            const { mockDb, goingRows, eventRows, whereCalls } = buildGoingDb(
                [
                    { id: `e1_${TEST_UID}`, eventId: "e1" },
                    { id: `e2_${TEST_UID}`, eventId: "e2" },
                ],
                { e1: { goingCount: 5 }, e2: { goingCount: 1 } },
            );
            firestoreMockState.mockDb = mockDb;

            await erase();

            // A TTL is storage limitation, never an Art. 17 erasure (Rule #171),
            // and "I'm going to a Pride event" can be special-category data.
            expect(whereCalls).toEqual([{ fieldPath: "uid", opStr: "==", value: TEST_UID }]);
            expect(goingRows.size).toBe(0);
            expect(eventRows.get("e1")?.goingCount).toBe(4);
            expect(eventRows.get("e2")?.goingCount).toBe(0);
        });

        it("never takes a count below 0", async () => {
            const { mockDb, eventRows } = buildGoingDb(
                [{ id: `e1_${TEST_UID}`, eventId: "e1" }],
                { e1: { goingCount: 0 } },
            );
            firestoreMockState.mockDb = mockDb;

            await erase();

            expect(eventRows.get("e1")?.goingCount).toBe(0);
        });

        it("still deletes the doc when the event no longer exists, without throwing", async () => {
            const { mockDb, goingRows, eventRows } = buildGoingDb(
                [{ id: `gone_${TEST_UID}`, eventId: "gone" }],
                {},
            );
            firestoreMockState.mockDb = mockDb;

            await expect(erase()).resolves.toMatchObject({ success: true });

            expect(goingRows.size).toBe(0);
            expect(eventRows.has("gone")).toBe(false);
        });

        it("does not lower a count a second time for a doc the user already withdrew", async () => {
            // setEventGoing(false) deleted the doc and dropped the count between
            // the query and the transaction: only the doc's presence in the
            // transaction says whether a decrement is still owed.
            const { mockDb, eventRows } = buildGoingDb(
                [{ id: `e1_${TEST_UID}`, eventId: "e1" }],
                { e1: { goingCount: 3 } },
                (goingRows) => goingRows.delete(`e1_${TEST_UID}`),
            );
            firestoreMockState.mockDb = mockDb;

            await erase();

            expect(eventRows.get("e1")?.goingCount).toBe(3);
        });

        it("fails the whole deletion, loudly, when a record cannot be erased", async () => {
            // Erasure must never report success while a record that says where an
            // identified person meant to be is still there. The Auth account is
            // left in place, so the request can be made again.
            const { mockDb, goingRows } = buildGoingDb(
                [{ id: `e1_${TEST_UID}`, eventId: "e1" }],
                { e1: { goingCount: 2 } },
                undefined,
                true,
            );
            firestoreMockState.mockDb = mockDb;
            mockDeleteUser.mockClear();

            await expect(erase()).rejects.toMatchObject({ code: "internal" });

            expect(goingRows.size).toBe(1);
            expect(mockDeleteUser).not.toHaveBeenCalled();
        });

        it("is a no-op for a user who was never going anywhere", async () => {
            const { mockDb, goingRows } = buildGoingDb([], { e1: { goingCount: 2 } });
            firestoreMockState.mockDb = mockDb;

            await expect(erase()).resolves.toMatchObject({ success: true });

            expect(goingRows.size).toBe(0);
        });
    });

    // ── Case 3: batch pagination — 501 docs triggers two commits ─────────

    describe("Case 3 — batch pagination: 501 documents triggers second commit", () => {
        it("commits twice when waves fromUid returns 501 docs", async () => {
            // Build 501 fake wave docs
            const waveDocs = Array.from({ length: 501 }, (_, i) => ({
                id: `wave-${i}`,
                ref: { id: `wave-${i}` },
                data: () => ({}),
            }));

            const batchCommitMock = jest.fn().mockImplementation(() => Promise.resolve());
            const batchDeleteMock = jest.fn();

            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => ({
                    doc: jest.fn(() => ({
                        get: jest.fn().mockImplementation(() => Promise.resolve({ exists: true, data: () => ({}) })),
                        update: jest.fn().mockImplementation(() => Promise.resolve()),
                        set: jest.fn().mockImplementation(() => Promise.resolve()),
                        collection: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                        })),
                    })),
                    add: jest.fn().mockImplementation(() => Promise.resolve({
                        id: "gdpr-ref",
                        update: jest.fn().mockImplementation(() => Promise.resolve()),
                    })),
                    where: jest.fn().mockReturnThis(),
                    get: jest.fn().mockImplementation(async () => {
                        // Only waves fromUid returns 501 docs
                        if (name === "waves") {
                            return { docs: waveDocs, empty: false };
                        }
                        return { docs: [], empty: true };
                    }),
                })),
                batch: jest.fn(() => ({ delete: batchDeleteMock, commit: batchCommitMock })),
            };

            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            // 501 docs in waves alone → at least 2 batch commits (500 + 1)
            expect(batchCommitMock.mock.calls.length).toBeGreaterThanOrEqual(2);
        });
    });

    // ── Case 3b: block-reference cleanup chunks update batches ───────────

    describe("Case 3b — block-reference cleanup chunks update batches", () => {
        it("commits block reference cleanup in multiple batches for 501 blockers", async () => {
            const blockerDocs = Array.from({ length: 501 }, (_, i) => ({
                id: `blocker-${i}`,
                ref: { id: `blocker-${i}` },
                data: () => ({}),
            }));

            const batches: Array<{
                delete: jest.Mock;
                update: jest.Mock;
                commit: jest.Mock;
            }> = [];

            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => {
                    const collectionRef = {
                        doc: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() => Promise.resolve({ exists: true, data: () => ({}) })),
                            update: jest.fn().mockImplementation(() => Promise.resolve()),
                            set: jest.fn().mockImplementation(() => Promise.resolve()),
                            collection: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                        })),
                        })),
                        add: jest.fn().mockImplementation(() => Promise.resolve({
                            id: "gdpr-ref",
                            update: jest.fn().mockImplementation(() => Promise.resolve()),
                        })),
                        where: jest.fn((fieldPath: string) => {
                            const queryRef = {
                                where: jest.fn().mockReturnThis(),
                                get: jest.fn().mockImplementation(async () => {
                                    if (name === "users" && fieldPath === "blockedUserIds") {
                                        return { docs: blockerDocs, empty: false, size: blockerDocs.length };
                                    }
                                    return { docs: [], empty: true, size: 0 };
                                }),
                            };
                            return queryRef;
                        }),
                        get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true, size: 0 })),
                    };
                    return collectionRef;
                }),
                batch: jest.fn(() => {
                    const batch = {
                        delete: jest.fn(),
                        update: jest.fn(),
                        commit: jest.fn().mockImplementation(() => Promise.resolve()),
                    };
                    batches.push(batch);
                    return batch;
                }),
            };

            firestoreMockState.mockDb = mockDb;

            const { deleteUserAccount } = await import("../modules/gdpr/gdpr.functions");
            const handler = deleteUserAccount as unknown as (req: unknown) => Promise<unknown>;

            await handler({ auth: { uid: TEST_UID } });

            const blockCleanupBatches = batches.filter((batch) => batch.update.mock.calls.length > 0);
            expect(blockCleanupBatches).toHaveLength(2);
            expect(blockCleanupBatches[0].update).toHaveBeenCalledTimes(499);
            expect(blockCleanupBatches[1].update).toHaveBeenCalledTimes(2);
            expect(blockCleanupBatches.every((batch) => batch.commit.mock.calls.length === 1)).toBe(true);
        });
    });

    // ── Case 4: exportUserData returns wavesSent/wavesReceived ───────────

    describe("Case 4 — exportUserData returns wavesSent/wavesReceived, not greetings keys", () => {
        it("returns wavesSent and wavesReceived, not greetingsSent or greetingsReceived", async () => {
            const sentDocs = [
                { id: "w1", data: () => ({ fromUid: TEST_UID, toUid: "other-1" }) },
                { id: "w2", data: () => ({ fromUid: TEST_UID, toUid: "other-2" }) },
            ];
            const receivedDocs = [
                { id: "w3", data: () => ({ fromUid: "other-3", toUid: TEST_UID }) },
            ];

            let waveCallCount = 0;
            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => ({
                    doc: jest.fn(() => ({
                        get: jest.fn().mockImplementation(() => Promise.resolve({ exists: true, data: () => ({ displayName: "Test" }) })),
                        update: jest.fn().mockImplementation(() => Promise.resolve()),
                        collection: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                        })),
                    })),
                    add: jest.fn().mockImplementation(() => Promise.resolve({ id: "gdpr-ref", update: jest.fn() })),
                    where: jest.fn().mockReturnThis(),
                    get: jest.fn().mockImplementation(async () => {
                        if (name === "waves") {
                            waveCallCount++;
                            if (waveCallCount === 1) return { docs: sentDocs, empty: false };
                            return { docs: receivedDocs, empty: false };
                        }
                        if (name === "matches") return { docs: [], empty: true };
                        return { docs: [], empty: true };
                    }),
                })),
                batch: jest.fn(() => ({ delete: jest.fn(), commit: jest.fn().mockImplementation(() => Promise.resolve()) })),
            };

            firestoreMockState.mockDb = mockDb;

            const { exportUserData } = await import("../modules/gdpr/gdpr.functions");
            const handler = exportUserData as unknown as (req: unknown) => Promise<{ data: Record<string, unknown> }>;

            const result = await handler({ auth: { uid: TEST_UID } });

            expect(result.data).toHaveProperty("wavesSent");
            expect(result.data).toHaveProperty("wavesReceived");
            expect((result.data.wavesSent as unknown[]).length).toBe(2);
            expect((result.data.wavesReceived as unknown[]).length).toBe(1);

            expect(result.data).not.toHaveProperty("greetingsSent");
            expect(result.data).not.toHaveProperty("greetingsReceived");
        });
    });

    // ── Case 4b: B3 export parity — screening records are the user's data ─

    describe("Case 4b — exportUserData includes photo-screening records (Art. 15/20)", () => {
        it("returns a photoScreening array built from moderation_events for this uid", async () => {
            const screeningDocs = [
                {
                    id: "sha-1",
                    data: () => ({
                        uid: TEST_UID,
                        objectKey: `users/${TEST_UID}/photos/1_a.jpg`,
                        approved: true,
                        hadVerdict: true,
                    }),
                },
                {
                    id: "sha-2",
                    data: () => ({
                        uid: TEST_UID,
                        objectKey: `users/${TEST_UID}/photos/2_b.jpg`,
                        approved: false,
                        reason: "adult",
                        hadVerdict: true,
                    }),
                },
            ];

            const whereCalls: Array<{ collection: string; fieldPath: string; value: unknown }> = [];
            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => {
                    const ref = {
                        doc: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() => Promise.resolve({ exists: true, data: () => ({}) })),
                            update: jest.fn().mockImplementation(() => Promise.resolve()),
                            collection: jest.fn(() => ({
                                get: jest.fn().mockImplementation(() =>
                                    Promise.resolve({ docs: [], empty: true }),
                                ),
                            })),
                        })),
                        add: jest.fn().mockImplementation(() => Promise.resolve({ id: "gdpr-ref", update: jest.fn() })),
                        where: jest.fn((fieldPath: string, _op: string, value: unknown) => {
                            whereCalls.push({ collection: name, fieldPath, value });
                            return ref;
                        }),
                        get: jest.fn().mockImplementation(async () => {
                            if (name === "moderation_events") {
                                return { docs: screeningDocs, empty: false };
                            }
                            return { docs: [], empty: true };
                        }),
                    };
                    return ref;
                }),
                batch: jest.fn(() => ({ delete: jest.fn(), commit: jest.fn().mockImplementation(() => Promise.resolve()) })),
            };

            firestoreMockState.mockDb = mockDb;

            const { exportUserData } = await import("../modules/gdpr/gdpr.functions");
            const handler = exportUserData as unknown as (req: unknown) => Promise<{ data: Record<string, unknown> }>;

            const result = await handler({ auth: { uid: TEST_UID } });

            // Google's SafeSearch scoring of a user's own photo is personal
            // data about that user. The export carried every other store and
            // silently omitted this one, for the same reason the TTL and the
            // erasure sweep were missing: the collection never went through
            // the GDPR module at all.
            expect(result.data).toHaveProperty("photoScreening");
            const screening = result.data.photoScreening as Array<Record<string, unknown>>;
            expect(screening.length).toBe(2);
            expect(screening[0].id).toBe("sha-1");
            expect(screening[1].reason).toBe("adult");

            // Scoped to the caller — never a whole-collection read.
            expect(whereCalls).toContainEqual({
                collection: "moderation_events",
                fieldPath: "uid",
                value: TEST_UID,
            });
        });
    });

    // ── Case 4c: gap G4/G5 export parity — drafts and viewedRecaps ────────

    describe("Case 4c — exportUserData includes the draft and viewed recaps (Art. 15/20)", () => {
        it("returns registrationDraft and viewedRecaps keys", async () => {
            const draftData = {
                name: "Test",
                religion: "none",
                ethnicity: "prefer_not_to_say",
                isOnboarded: false,
            };

            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => {
                    const ref = {
                        doc: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() =>
                                Promise.resolve(
                                    name === "drafts"
                                        ? { exists: true, data: () => draftData }
                                        : { exists: true, data: () => ({}) },
                                ),
                            ),
                            update: jest.fn().mockImplementation(() => Promise.resolve()),
                            collection: jest.fn(() => ({
                                get: jest.fn().mockImplementation(() =>
                                    Promise.resolve({
                                        docs: [
                                            { id: "match-abc", data: () => ({ type: "run" }) },
                                        ],
                                        empty: false,
                                    }),
                                ),
                            })),
                        })),
                        add: jest.fn().mockImplementation(() => Promise.resolve({ id: "gdpr-ref", update: jest.fn() })),
                        where: jest.fn(() => ref),
                        get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                    };
                    return ref;
                }),
                batch: jest.fn(() => ({ delete: jest.fn(), commit: jest.fn().mockImplementation(() => Promise.resolve()) })),
            };

            firestoreMockState.mockDb = mockDb;

            const { exportUserData } = await import("../modules/gdpr/gdpr.functions");
            const handler = exportUserData as unknown as (req: unknown) => Promise<{ data: Record<string, unknown> }>;

            const result = await handler({ auth: { uid: TEST_UID } });

            // A subject-access request has to return the draft: it is a full
            // second copy of the profile, Art. 9 fields included.
            expect(result.data).toHaveProperty("registrationDraft");
            expect(result.data.registrationDraft).toMatchObject({
                religion: "none",
                ethnicity: "prefer_not_to_say",
            });

            expect(result.data).toHaveProperty("viewedRecaps");
            const recaps = result.data.viewedRecaps as Array<Record<string, unknown>>;
            expect(recaps).toHaveLength(1);
            expect(recaps[0].id).toBe("match-abc");
        });
    });

    // ── Case 4e: Task 4 — what erasure deletes, the export returns ────────

    describe("Case 4e — exportUserData returns paywall_state (Art. 15/20)", () => {
        function exportDb(paywallDoc: { exists: boolean; data: () => unknown }) {
            // eslint-disable-next-line @typescript-eslint/no-explicit-any
            const mockDb: any = {
                collection: jest.fn((name: string) => {
                    const ref = {
                        doc: jest.fn(() => ({
                            get: jest.fn().mockImplementation(() =>
                                Promise.resolve(
                                    name === "paywall_state" ? paywallDoc : { exists: true, data: () => ({}) },
                                ),
                            ),
                            update: jest.fn().mockImplementation(() => Promise.resolve()),
                            collection: jest.fn(() => ({
                                get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                            })),
                        })),
                        add: jest.fn().mockImplementation(() => Promise.resolve({ id: "gdpr-ref", update: jest.fn() })),
                        where: jest.fn(() => ref),
                        get: jest.fn().mockImplementation(() => Promise.resolve({ docs: [], empty: true })),
                    };
                    return ref;
                }),
                batch: jest.fn(() => ({ delete: jest.fn(), commit: jest.fn().mockImplementation(() => Promise.resolve()) })),
            };
            return mockDb;
        }

        async function runExport(): Promise<Record<string, unknown>> {
            const { exportUserData } = await import("../modules/gdpr/gdpr.functions");
            const handler = exportUserData as unknown as (req: unknown) => Promise<{ data: Record<string, unknown> }>;
            return (await handler({ auth: { uid: TEST_UID } })).data;
        }

        it("returns the stored offer record", async () => {
            firestoreMockState.mockDb = exportDb({
                exists: true,
                data: () => ({ lifetimeCancels: 2, offersShown: ["monthly"] }),
            });

            const data = await runExport();

            expect(data.paywallState).toEqual({ lifetimeCancels: 2, offersShown: ["monthly"] });
        });

        it("returns null for someone who never saw the plans screen's offer", async () => {
            firestoreMockState.mockDb = exportDb({ exists: false, data: () => undefined });

            const data = await runExport();

            expect(data).toHaveProperty("paywallState");
            expect(data.paywallState).toBeNull();
        });
    });

    // ── Case 4d: what we erase in the live modes, we also export ─────────
    //
    // P10b (plan 20261104-event-going-followups). deleteUserAccount erases
    // seven stores that say where an identified person was, or said they would
    // be. The export returned none of them, so an Art. 15/20 request got a file
    // that left out exactly those records. Rule: what erasure deletes, the
    // export returns. The key names are the contract the person reads.

    describe("Case 4d — exportUserData returns the live-mode stores erasure deletes (Art. 15/20)", () => {
        const OTHER_UID = "someone-else-002";

        type Row = { id: string; data: Record<string, unknown> };
        type FilterCall = { collection: string; fieldPath: string; opStr: string; value: unknown };

        /** Each key is the export key; value is [collection, how the caller is found]. */
        const LIVE_LISTS = {
            eventGoing: ["event_going", "uid", "=="],
            eventSessionCrosses: ["event_session_crosses", "userIds", "array-contains"],
            modeCrosses: ["active_mode_crosses", "userIds", "array-contains"],
            gymSessionCrosses: ["gym_session_crosses", "userIds", "array-contains"],
            runCrosses: ["active_run_crosses", "userIds", "array-contains"],
        } as const;
        const LIVE_DOCS = {
            eventPresence: "event_presence",
            gymPresence: "gym_presence",
        } as const;

        /**
         * A Firestore that really filters. `rows` are the documents each
         * collection holds; `where` keeps the ones that match, so a store that
         * is read without the caller's uid would visibly return someone else.
         * `failing` makes every read of that collection throw.
         */
        function filteringDb(rows: Record<string, Row[]>, failing?: string) {
            const filters: FilterCall[] = [];
            const docReads: Array<{ collection: string; id: string }> = [];
            const guard = (name: string) => {
                if (name === failing) throw new Error(`read of ${name} failed`);
            };
            const matches = (row: Row, f: FilterCall) => {
                const field = row.data[f.fieldPath];
                return f.opStr === "array-contains"
                    ? Array.isArray(field) && field.includes(f.value)
                    : field === f.value;
            };
            const query = (name: string, applied: FilterCall[]) => ({
                where: (fieldPath: string, opStr: string, value: unknown) => {
                    const call = { collection: name, fieldPath, opStr, value };
                    filters.push(call);
                    return query(name, [...applied, call]);
                },
                get: async () => {
                    guard(name);
                    const docs = (rows[name] ?? [])
                        .filter((row) => applied.every((f) => matches(row, f)))
                        .map((row) => ({ id: row.id, data: () => row.data }));
                    return { docs, empty: docs.length === 0 };
                },
            });
            const db = {
                collection: (name: string) => ({
                    ...query(name, []),
                    add: async () => ({ id: "gdpr-ref", update: async () => undefined }),
                    doc: (id: string) => ({
                        get: async () => {
                            guard(name);
                            docReads.push({ collection: name, id });
                            const row = (rows[name] ?? []).find((r) => r.id === id);
                            return { exists: row !== undefined, data: () => row?.data };
                        },
                        collection: () => ({
                            get: async () => ({ docs: [], empty: true }),
                        }),
                    }),
                }),
                batch: () => ({ delete: jest.fn(), commit: async () => undefined }),
            };
            return { db, filters, docReads };
        }

        async function runExport(): Promise<Record<string, unknown>> {
            const { exportUserData } = await import("../modules/gdpr/gdpr.functions");
            const handler = exportUserData as unknown as (req: unknown) => Promise<{ data: Record<string, unknown> }>;
            return (await handler({ auth: { uid: TEST_UID } })).data;
        }

        /** One row for the caller and one for somebody else, in every live store. */
        function twoPeopleEverywhere(): Record<string, Row[]> {
            return {
                event_going: [
                    { id: `e1_${TEST_UID}`, data: { uid: TEST_UID, eventId: "e1" } },
                    { id: `e1_${OTHER_UID}`, data: { uid: OTHER_UID, eventId: "e1" } },
                ],
                event_presence: [
                    { id: TEST_UID, data: { eventId: "e1", activated: true } },
                    { id: OTHER_UID, data: { eventId: "e9", activated: false } },
                ],
                event_session_crosses: [
                    { id: "ec1", data: { userIds: [TEST_UID, OTHER_UID], eventId: "e1" } },
                    { id: "ec2", data: { userIds: ["x", "y"], eventId: "e1" } },
                ],
                active_mode_crosses: [
                    { id: "mc1", data: { userIds: [OTHER_UID, TEST_UID], mode: "event" } },
                    { id: "mc2", data: { userIds: ["x", "y"], mode: "gym" } },
                ],
                gym_presence: [
                    { id: TEST_UID, data: { gymId: "g1" } },
                    { id: OTHER_UID, data: { gymId: "g2" } },
                ],
                gym_session_crosses: [
                    { id: "gc1", data: { userIds: [TEST_UID, OTHER_UID], gymId: "g1" } },
                    { id: "gc2", data: { userIds: ["x", "y"], gymId: "g1" } },
                ],
                active_run_crosses: [
                    { id: "rc1", data: { userIds: [TEST_UID, OTHER_UID] } },
                    { id: "rc2", data: { userIds: ["x", "y"] } },
                ],
            };
        }

        it("returns all seven keys, each holding only the caller's own records", async () => {
            const { db } = filteringDb(twoPeopleEverywhere());
            firestoreMockState.mockDb = db;

            const data = await runExport();

            const ids = (key: string) =>
                (data[key] as Array<{ id: string }>).map((row) => row.id);
            expect(ids("eventGoing")).toEqual([`e1_${TEST_UID}`]);
            expect(ids("eventSessionCrosses")).toEqual(["ec1"]);
            expect(ids("modeCrosses")).toEqual(["mc1"]);
            expect(ids("gymSessionCrosses")).toEqual(["gc1"]);
            expect(ids("runCrosses")).toEqual(["rc1"]);
            expect(data.eventPresence).toEqual({ eventId: "e1", activated: true });
            expect(data.gymPresence).toEqual({ gymId: "g1" });

            // Documents come back as stored, like wavesReceived: the other
            // person appears only as the uid already inside the record.
            const going = (data.eventGoing as Array<Record<string, unknown>>)[0];
            expect(going).toMatchObject({ uid: TEST_UID, eventId: "e1" });
            const cross = (data.eventSessionCrosses as Array<Record<string, unknown>>)[0];
            expect(cross.userIds).toEqual([TEST_UID, OTHER_UID]);
        });

        it("finds the caller with a single equality or array-contains, the way erasure does", async () => {
            const { db, filters, docReads } = filteringDb(twoPeopleEverywhere());
            firestoreMockState.mockDb = db;

            await runExport();

            for (const [, [collection, fieldPath, opStr]] of Object.entries(LIVE_LISTS)) {
                expect(filters).toContainEqual({ collection, fieldPath, opStr, value: TEST_UID });
                // One filter per store: a second would need a composite index.
                expect(filters.filter((f) => f.collection === collection)).toHaveLength(1);
            }
            for (const collection of Object.values(LIVE_DOCS)) {
                expect(docReads).toContainEqual({ collection, id: TEST_UID });
            }
        });

        it("gives [] for an empty list store and null for an absent presence doc", async () => {
            const { db } = filteringDb({});
            firestoreMockState.mockDb = db;

            const data = await runExport();

            for (const key of Object.keys(LIVE_LISTS)) {
                expect(data[key]).toEqual([]);
            }
            for (const key of Object.keys(LIVE_DOCS)) {
                expect(data[key]).toBeNull();
            }
        });

        // Found in review of PR #369. The live Event/Gym and Run crosses hold
        // each participant's own decision: `signals.{uid}` (a wave) and
        // `dismissedBy` (a pass). The app deliberately never tells A that B
        // waved or passed (A only ever sees their own side), so an export that
        // returned the documents "as stored" would hand A, in a formal file,
        // exactly what the app hides. The person gets their OWN decisions and
        // the rest of the record; the other person's are left out.
        describe("never reveals the other participant's wave or pass", () => {
            const crossRows = (): Record<string, Row[]> => {
                const rows = twoPeopleEverywhere();
                const crosses = (mode: string): Row[] => [
                    // The OTHER person waved at the caller and passed on them; the
                    // caller did neither.
                    {
                        id: "theirs",
                        data: {
                            userIds: [TEST_UID, OTHER_UID],
                            mode,
                            status: "pending",
                            signals: { [OTHER_UID]: true },
                            dismissedBy: [OTHER_UID],
                        },
                    },
                    // The caller waved and passed; the other person did neither.
                    {
                        id: "mine",
                        data: {
                            userIds: [OTHER_UID, TEST_UID],
                            mode,
                            status: "pending",
                            signals: { [TEST_UID]: true },
                            dismissedBy: [TEST_UID],
                        },
                    },
                    // Both waved: the caller sees only their own side of it.
                    {
                        id: "both",
                        data: {
                            userIds: [TEST_UID, OTHER_UID],
                            mode,
                            status: "matched",
                            signals: { [TEST_UID]: true, [OTHER_UID]: true },
                            dismissedBy: [],
                        },
                    },
                    // A record with neither field is returned without inventing them.
                    { id: "bare", data: { userIds: [TEST_UID, OTHER_UID], mode } },
                ];
                rows.active_mode_crosses = crosses("event");
                rows.active_run_crosses = crosses("run");
                return rows;
            };

            it.each(["modeCrosses", "runCrosses"] as const)(
                "%s keeps the caller's own wave and pass and drops the other person's",
                async (key) => {
                    const { db } = filteringDb(crossRows());
                    firestoreMockState.mockDb = db;

                    const data = await runExport();
                    const byId = new Map(
                        (data[key] as Array<Record<string, unknown>>).map((row) => [row.id, row]),
                    );

                    expect(byId.get("theirs")).toMatchObject({ signals: {}, dismissedBy: [] });
                    expect(byId.get("mine")).toMatchObject({
                        signals: { [TEST_UID]: true },
                        dismissedBy: [TEST_UID],
                    });
                    expect(byId.get("both")).toMatchObject({
                        signals: { [TEST_UID]: true },
                        dismissedBy: [],
                        status: "matched",
                    });
                    // Nothing else is touched, and nothing is invented.
                    expect(byId.get("bare")).not.toHaveProperty("signals");
                    expect(byId.get("bare")).not.toHaveProperty("dismissedBy");
                    for (const row of byId.values()) {
                        expect(row.userIds).toEqual(expect.arrayContaining([TEST_UID, OTHER_UID]));
                    }
                },
            );

            it("leaves the other person's uid only where it already was: userIds", async () => {
                const { db } = filteringDb(crossRows());
                firestoreMockState.mockDb = db;

                const data = await runExport();

                for (const key of ["modeCrosses", "runCrosses"]) {
                    for (const row of data[key] as Array<Record<string, unknown>>) {
                        const { userIds, ...rest } = row;
                        expect(userIds).toBeDefined();
                        expect(JSON.stringify(rest)).not.toContain(OTHER_UID);
                    }
                }
            });
        });

        it.each([
            ...Object.values(LIVE_LISTS).map(([collection]) => collection),
            ...Object.values(LIVE_DOCS),
        ])("fails the export when %s cannot be read, rather than returning a partial file", async (collection) => {
            const { db } = filteringDb(twoPeopleEverywhere(), collection);
            firestoreMockState.mockDb = db;

            // A person who asked for ALL their data must never be handed a file
            // that silently lacks a store and looks complete.
            await expect(runExport()).rejects.toThrow(`read of ${collection} failed`);
        });
    });
});
