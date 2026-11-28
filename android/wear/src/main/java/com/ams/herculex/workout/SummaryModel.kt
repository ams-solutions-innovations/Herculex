package com.ams.herculex.workout

import java.util.Locale

/** The pages of the finished-workout recap, top to bottom. */
sealed class SummaryPage {
    object Complete : SummaryPage()
    object Stats : SummaryPage()
    data class Records(val records: List<WatchPrEvent>) : SummaryPage()
    object Finish : SummaryPage()
}

object SummaryModel {
    /** How many record rows fit on the round screen. */
    const val RECORDS_PER_PAGE = 3

    /** Records get no page when there are none, and extra ones when many. */
    fun pages(data: WorkoutSummaryData): List<SummaryPage> = buildList {
        add(SummaryPage.Complete)
        add(SummaryPage.Stats)
        data.prList.chunked(RECORDS_PER_PAGE).forEach { add(SummaryPage.Records(it)) }
        add(SummaryPage.Finish)
    }

    /**
     * One row per exercise and record type: every set that raises a record
     * raises another event, and only the last one is the standing record.
     */
    fun standingRecords(events: List<WatchPrEvent>): List<WatchPrEvent> =
        events.associateBy { it.exerciseName to it.prType }.values.toList()

    /** `52:14`, or `1:05:09` from an hour up. */
    fun duration(totalSeconds: Long): String {
        val seconds = totalSeconds.coerceAtLeast(0L)
        val hours = seconds / 3600
        val minutes = seconds % 3600 / 60
        val rest = seconds % 60
        return if (hours > 0) {
            String.format(Locale.US, "%d:%02d:%02d", hours, minutes, rest)
        } else {
            String.format(Locale.US, "%d:%02d", minutes, rest)
        }
    }

    /**
     * Value and unit of a volume. [totalKg] picks the unit, so a count-up
     * towards 12.5 t does not start out in kilograms.
     */
    fun volume(kg: Double, totalKg: Double = kg): Pair<String, String> =
        if (totalKg >= 1000.0) {
            String.format(Locale.US, "%.1f", kg / 1000.0) to "t"
        } else {
            kg.toInt().toString() to "kg"
        }
}
