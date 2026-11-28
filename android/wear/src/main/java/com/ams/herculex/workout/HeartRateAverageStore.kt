package com.ams.herculex.workout

import android.content.Context

/**
 * Keeps the running average across ViewModel recreation: Wear OS reclaims
 * backgrounded activities mid-workout.
 */
class HeartRateAverageStore(context: Context) {
    private val prefs = context.applicationContext
        .getSharedPreferences("wear_heart_rate_average", Context.MODE_PRIVATE)

    private var current = HeartRateAverage(
        sessionId = prefs.getString(KEY_SESSION, "").orEmpty(),
        weightedSum = prefs.getLong(KEY_SUM, 0L),
        durationMs = prefs.getLong(KEY_DURATION, 0L),
    )
    private var persistedDurationMs = current.durationMs

    fun record(sessionId: String, bpm: Int, nowMs: Long = System.currentTimeMillis()) {
        val isNewSession = sessionId != current.sessionId
        current = current.record(sessionId, bpm, nowMs)
        if (isNewSession || current.durationMs - persistedDurationMs >= PERSIST_EVERY_MS) {
            persist()
        }
    }

    fun average(sessionId: String): Int? =
        current.takeIf { it.sessionId == sessionId }?.average()

    private fun persist() {
        persistedDurationMs = current.durationMs
        prefs.edit()
            .putString(KEY_SESSION, current.sessionId)
            .putLong(KEY_SUM, current.weightedSum)
            .putLong(KEY_DURATION, current.durationMs)
            .apply()
    }

    private companion object {
        const val KEY_SESSION = "session_id"
        const val KEY_SUM = "weighted_sum"
        const val KEY_DURATION = "duration_ms"
        const val PERSIST_EVERY_MS = 10_000L
    }
}
