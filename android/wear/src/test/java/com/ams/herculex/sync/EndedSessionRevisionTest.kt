package com.ams.herculex.sync

import androidx.test.core.app.ApplicationProvider
import org.json.JSONObject
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * A phone update sent before the phone ended a session can reach the watch
 * after the end. Accepting it restarted the finished workout.
 */
@RunWith(RobolectricTestRunner::class)
class EndedSessionRevisionTest {

    private fun store() = AppliedRevisionStore(ApplicationProvider.getApplicationContext())

    private fun update(revision: Long, entityId: String = "session-a", origin: String = "phone") =
        SyncEnvelope(
            schemaVersion = 2,
            entity = WearSyncContract.ENTITY_ACTIVE_WORKOUT,
            entityId = entityId,
            revision = revision,
            origin = origin,
            updatedAtEpochMs = revision,
            payload = JSONObject(),
        )

    private fun AppliedRevisionStore.end(revision: Long) =
        markEnded(WearSyncContract.ENTITY_ACTIVE_WORKOUT, "session-a", revision)

    @Test
    fun `update older than the end is rejected`() {
        val store = store()
        store.end(1_000L)

        assertFalse(store.wouldAccept(update(999L)))
        assertFalse(store.wouldAccept(update(1_000L)))
    }

    @Test
    fun `reopening the session on the phone sends newer revisions that get through`() {
        val store = store()
        store.end(1_000L)

        assertTrue(store.wouldAccept(update(1_001L)))
    }

    @Test
    fun `an older end does not lower the mark`() {
        val store = store()
        store.end(1_000L)
        store.end(500L)

        assertFalse(store.wouldAccept(update(900L)))
    }

    @Test
    fun `other sessions are unaffected`() {
        val store = store()
        store.end(1_000L)

        assertTrue(store.wouldAccept(update(10L, entityId = "session-b")))
    }
}
