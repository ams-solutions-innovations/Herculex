package com.ams.herculex.workout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PerformanceHintFormatTest {
    private val bench = ExerciseTemplate(
        name = "Bench Press", targetSets = 3, loggingMetric = "weight_reps",
    )

    @Test
    fun `next mode shows the target load, reps and effort like the phone`() {
        val hint = PerformanceHintFormat.forSet(
            bench.copy(hintMode = "next"),
            PlannedSet(setIndex = 0, targetWeightKg = 82.5, targetReps = 8, targetRpe = 8.0),
        )!!
        assertEquals("Next", hint.label)
        assertEquals("82${decimal()}5 kg × 8", hint.value)
        assertEquals("@8 RPE", hint.rpe)
        assertEquals("Next · 82${decimal()}5 kg × 8 · @8 RPE", hint.plain())
    }

    @Test
    fun `last mode is labelled Last and drops a whole-number decimal`() {
        val hint = PerformanceHintFormat.forSet(
            bench.copy(hintMode = "last"),
            PlannedSet(setIndex = 1, targetWeightKg = 80.0, targetReps = 6),
        )!!
        assertEquals("Last · 80 kg × 6", hint.plain())
    }

    @Test
    fun `phones without hintMode still get the right label from the prefix`() {
        assertEquals("Last", PerformanceHintFormat.label(bench.copy(performanceHint = "Last: 80 kg × 6")))
        assertEquals("Next", PerformanceHintFormat.label(bench.copy(performanceHint = "80 kg × 6")))
        assertEquals("Next", PerformanceHintFormat.label(bench))
    }

    @Test
    fun `stripLabel removes the phone's own prefix only`() {
        assertEquals("80 kg × 6", PerformanceHintFormat.stripLabel("Last: 80 kg × 6"))
        assertEquals("80 kg × 6", PerformanceHintFormat.stripLabel("Next · 80 kg × 6"))
        assertEquals("80 kg × 6", PerformanceHintFormat.stripLabel("80 kg × 6"))
        assertNull(PerformanceHintFormat.stripLabel("Next:"))
    }

    @Test
    fun `bodyweight, timed and assistance sets read naturally`() {
        val pullUp = ExerciseTemplate(
            name = "Pull-Up", targetSets = 3, equipmentVariant = "bodyweight", loggingMetric = "reps",
        )
        assertEquals("BW × 10", PerformanceHintFormat.value(pullUp, PlannedSet(setIndex = 0, targetReps = 10)))

        val plank = ExerciseTemplate(name = "Plank", targetSets = 3, loggingMetric = "time")
        assertEquals("1:30", PerformanceHintFormat.value(plank, PlannedSet(setIndex = 0, durationSeconds = 90)))

        val assisted = ExerciseTemplate(
            name = "Assisted Pull-Up Machine", targetSets = 3,
            slug = "assisted-pull-up-machine-wide-grip", loggingMetric = "reps",
        )
        assertEquals(
            "Assist 20 kg × 8",
            PerformanceHintFormat.value(assisted, PlannedSet(setIndex = 0, targetWeightKg = 20.0, targetReps = 8)),
        )
    }

    @Test
    fun `a set without any target shows no hint`() {
        assertNull(PerformanceHintFormat.forSet(bench, PlannedSet(setIndex = 0)))
        assertNull(PerformanceHintFormat.forSet(bench, null))
    }

    /** "%.1f" follows the JVM default locale, exactly as the pickers do. */
    private fun decimal(): String = "%.1f".format(0.5).substring(1, 2)
}
