package com.ams.herculex.workout

/**
 * Time-weighted average heart rate over one workout.
 *
 * Fed with the current reading about once a second. Each reading counts for as
 * long as it stayed current, so a steady 128 weighs more than a brief spike.
 */
data class HeartRateAverage(
    val sessionId: String = "",
    /** Sum of bpm × milliseconds. */
    val weightedSum: Long = 0L,
    val durationMs: Long = 0L,
    val lastBpm: Int = -1,
    val lastAtMs: Long = 0L,
) {
    /**
     * Closes the interval the previous reading covered and starts a new one.
     * A [bpm] of 0 or less means "no reading": that stretch is not counted.
     */
    fun record(sessionId: String, bpm: Int, nowMs: Long): HeartRateAverage {
        val base = if (sessionId == this.sessionId) this else HeartRateAverage(sessionId)
        // The ticker can be deferred while the watch sleeps. The last reading
        // says nothing about a long silence, so only a short part of it counts.
        val elapsed = (nowMs - base.lastAtMs).coerceIn(0L, MAX_INTERVAL_MS)
        val counted = base.lastBpm > 0 && elapsed > 0L
        return base.copy(
            weightedSum = base.weightedSum + if (counted) base.lastBpm * elapsed else 0L,
            durationMs = base.durationMs + if (counted) elapsed else 0L,
            lastBpm = bpm,
            lastAtMs = nowMs,
        )
    }

    /** Null when nothing was measured. A single reading counts as itself. */
    fun average(): Int? = when {
        durationMs > 0L -> ((weightedSum + durationMs / 2) / durationMs).toInt()
        lastBpm > 0 -> lastBpm
        else -> null
    }

    companion object {
        const val MAX_INTERVAL_MS = 60_000L
    }
}
