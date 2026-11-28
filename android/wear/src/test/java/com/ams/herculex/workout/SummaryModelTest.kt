package com.ams.herculex.workout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SummaryModelTest {

    private fun record(exercise: String, type: String = "1RM PR", value: String = "100 kg × 6") =
        WatchPrEvent(exerciseName = exercise, prType = type, headline = "", valueText = value)

    private fun summary(records: List<WatchPrEvent>) = WorkoutSummaryData(
        workoutName = "Push",
        durationSeconds = 60,
        totalVolumeKg = 100.0,
        completedSets = 1,
        totalExercises = 1,
        prList = records,
    )

    @Test
    fun `a workout without records gets no records page`() {
        assertEquals(
            listOf(SummaryPage.Complete, SummaryPage.Stats, SummaryPage.Finish),
            SummaryModel.pages(summary(emptyList())),
        )
    }

    @Test
    fun `records beyond three continue on another page`() {
        val records = (1..4).map { record("Exercise $it") }

        val pages = SummaryModel.pages(summary(records))

        assertEquals(5, pages.size)
        assertEquals(3, (pages[2] as SummaryPage.Records).records.size)
        assertEquals(1, (pages[3] as SummaryPage.Records).records.size)
    }

    @Test
    fun `repeated records of one kind keep only the last`() {
        val standing = SummaryModel.standingRecords(
            listOf(
                record("Bench", value = "100 kg × 5"),
                record("Bench", type = "REP PR"),
                record("Bench", value = "100 kg × 6"),
            ),
        )

        assertEquals(2, standing.size)
        assertEquals("100 kg × 6", standing.first().valueText)
    }

    @Test
    fun `duration gains hours only from an hour up`() {
        assertEquals("52:14", SummaryModel.duration(3134))
        assertEquals("1:05:09", SummaryModel.duration(3909))
        assertEquals("0:00", SummaryModel.duration(-5))
    }

    @Test
    fun `volume keeps the unit of the total while counting up`() {
        assertEquals("12.5" to "t", SummaryModel.volume(12_500.0))
        assertEquals("0.0" to "t", SummaryModel.volume(0.0, 12_500.0))
        assertEquals("850" to "kg", SummaryModel.volume(850.0))
    }

    @Test
    fun `heart rate average weighs readings by how long they lasted`() {
        val average = HeartRateAverage()
            .record("s", 100, 0)
            .record("s", 160, 30_000)
            .record("s", 160, 40_000)

        // 30 s at 100 and 10 s at 160.
        assertEquals(115, average.average())
    }

    @Test
    fun `a stretch without a reading does not count`() {
        val average = HeartRateAverage()
            .record("s", 120, 0)
            .record("s", -1, 10_000)
            .record("s", 140, 50_000)
            .record("s", 140, 60_000)

        assertEquals(130, average.average())
    }

    @Test
    fun `a long silence counts only up to the cap`() {
        val average = HeartRateAverage()
            .record("s", 100, 0)
            .record("s", 160, 600_000)
            .record("s", 160, 660_000)

        assertEquals(130, average.average())
    }

    @Test
    fun `another session starts from nothing`() {
        val average = HeartRateAverage()
            .record("first", 180, 0)
            .record("first", 180, 10_000)
            .record("second", -1, 20_000)

        assertNull(average.average())
    }
}
