package com.ams.herculex.workout

/**
 * The grey line the phone shows above a set — "Next" (the suggested target)
 * or "Last" (the same set from the previous session) — rebuilt from the
 * per-set targets the phone sends, so the watch reads exactly like the phone.
 *
 * In "last" mode the phone resolves each planned set's target from history,
 * in "next" mode from progression, so [PlannedSet] already carries the right
 * numbers for either label.
 */
internal data class PerformanceHint(
    val label: String,
    val value: String?,
    val rpe: String?,
) {
    /** "Next · 82.5 kg × 8 · @8 RPE" */
    fun plain(): String = listOfNotNull(label, value, rpe).joinToString(" · ")
}

internal object PerformanceHintFormat {
    /**
     * "Next" or "Last". The phone sends `hintMode`; phones that predate it
     * only prefixed the hint with "Last:" in last mode, so that is the
     * fallback signal.
     */
    fun label(template: ExerciseTemplate): String = when {
        template.hintMode.equals("last", ignoreCase = true) -> "Last"
        template.hintMode.equals("next", ignoreCase = true) -> "Next"
        template.performanceHint?.trimStart()?.startsWith("Last", ignoreCase = true) == true -> "Last"
        else -> "Next"
    }

    /** The phone's hint text without its own "Next:" / "Last:" prefix. */
    fun stripLabel(hint: String?): String? =
        hint?.trim()?.replaceFirst(labelPrefix, "")?.takeIf { it.isNotBlank() }

    private val labelPrefix = Regex("^(next|last)\\s*[:·]?\\s*", RegexOption.IGNORE_CASE)

    /** The hint for one set, or null when the phone sent nothing to show. */
    fun forSet(template: ExerciseTemplate, planned: PlannedSet?): PerformanceHint? {
        val value = value(template, planned)
        val rpe = rpe(planned)
        if (value == null && rpe == null) return null
        return PerformanceHint(label(template), value, rpe)
    }

    /** "82.5 kg × 8", "BW × 12", "20 kg × 1:30", "500 m" — null without a target. */
    fun value(template: ExerciseTemplate, planned: PlannedSet?): String? {
        if (planned == null) return null
        val weight = planned.targetWeightKg?.takeIf { it > 0 }
        val reps = planned.targetReps?.takeIf { it > 0 } ?: planned.targetRepsMin?.takeIf { it > 0 }
        val seconds = planned.durationSeconds?.takeIf { it > 0 }
        val meters = planned.targetDistanceMeters?.takeIf { it > 0 }
        val load = weight?.takeIf { template.hasRealWeightSlot() }?.let {
            (if (template.isAssistanceLoad()) "Assist " else "") + "${kg(it)} kg"
        }
        return when {
            template.isTimeBased() -> listOfNotNull(
                load,
                meters?.takeIf { template.showsDistanceInWeightSlot() }?.let { "${metres(it)} m" },
                seconds?.let(::clock),
            ).joinToString(" × ").ifEmpty { null }
            template.showsDistanceInValueSlot() ->
                listOfNotNull(load, meters?.let { "${metres(it)} m" }).joinToString(" × ").ifEmpty { null }
            template.isBodyweightOnly() -> reps?.let { "BW × $it" }
            load != null && reps != null -> "$load × $reps"
            load != null -> load
            reps != null -> "$reps reps"
            else -> null
        }
    }

    /** "@8 RPE" / "@7.5 RPE", or null when the set has no effort target. */
    fun rpe(planned: PlannedSet?): String? = planned?.targetRpe?.let {
        "@${if (it % 1.0 == 0.0) it.toInt().toString() else "%.1f".format(it)} RPE"
    }

    private fun kg(value: Double): String =
        if (value % 1.0 == 0.0) value.toInt().toString() else "%.1f".format(value)

    private fun metres(value: Double): String = "%.0f".format(value)

    private fun clock(seconds: Int): String {
        val m = seconds / 60
        val s = seconds % 60
        return if (m > 0) "%d:%02d".format(m, s) else "${s}s"
    }
}
