package com.ams.herculex.workout

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.wear.compose.material.Text

/** "Session": volume, sets, exercises and average heart rate in a 2 × 2 grid. */
@Composable
fun SummaryStatsPage(data: WorkoutSummaryData, scale: SummaryScale) {
    val (volume, volumeUnit) = SummaryModel.volume(data.totalVolumeKg)
    val hasHeartRate = data.avgHeartRate > 0
    Column(
        modifier = Modifier.fillMaxSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text("SESSION", style = scale.body(15, SummaryColors.Muted, tracking = 1.8f))
        Spacer(Modifier.height(scale.dp(12)))
        Row(horizontalArrangement = Arrangement.spacedBy(scale.dp(10))) {
            StatTile(scale, "VOLUME", SummaryIcons.Dumbbell, SummaryColors.Blue, volume, volumeUnit)
            StatTile(scale, "SETS", SummaryIcons.Sets, SummaryColors.Teal, "${data.completedSets}")
        }
        Spacer(Modifier.height(scale.dp(10)))
        Row(horizontalArrangement = Arrangement.spacedBy(scale.dp(10))) {
            StatTile(
                scale,
                "EXERCISES",
                SummaryIcons.Exercises,
                SummaryColors.Orange,
                "${data.totalExercises}",
            )
            StatTile(
                scale,
                "AVG HR",
                SummaryIcons.Heart,
                SummaryColors.HeartText,
                if (hasHeartRate) "${data.avgHeartRate}" else "—",
                if (hasHeartRate) "bpm" else null,
            )
        }
    }
}

@Composable
private fun StatTile(
    scale: SummaryScale,
    label: String,
    icon: List<String>,
    accent: Color,
    value: String,
    unit: String? = null,
) {
    val shape = RoundedCornerShape(scale.dp(26))
    Column(
        modifier = Modifier
            .width(scale.dp(137))
            .height(scale.dp(100))
            .clip(shape)
            .background(SummaryColors.Tile)
            .border(scale.dp(2), SummaryColors.TileBorder, shape),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(scale.dp(6)),
        ) {
            SummaryIcon(icon, accent, scale.dp(17))
            Text(label, style = scale.body(13, SummaryColors.Label, tracking = 0.6f), maxLines = 1)
        }
        Spacer(Modifier.height(scale.dp(4)))
        Row {
            Text(
                value,
                style = scale.display(36, accent),
                maxLines = 1,
                softWrap = false,
                modifier = Modifier.alignByBaseline(),
            )
            if (unit != null) {
                Spacer(Modifier.width(scale.dp(4)))
                Text(unit, style = scale.display(18, accent), modifier = Modifier.alignByBaseline())
            }
        }
    }
}

/** Up to [SummaryModel.RECORDS_PER_PAGE] of the records set this session. */
@Composable
fun SummaryRecordsPage(records: List<WatchPrEvent>, total: Int, scale: SummaryScale) {
    Column(
        modifier = Modifier.fillMaxSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = if (total == 1) "1 NEW RECORD" else "$total NEW RECORDS",
            style = scale.body(17, SummaryColors.Gold, tracking = 1.6f),
        )
        Spacer(Modifier.height(scale.dp(12)))
        Column(verticalArrangement = Arrangement.spacedBy(scale.dp(8))) {
            records.forEach { RecordRow(it, scale) }
        }
    }
}

@Composable
private fun RecordRow(record: WatchPrEvent, scale: SummaryScale) {
    val icon = when (record.prType) {
        "REP PR" -> SummaryIcons.Repeat
        "WEIGHT PR" -> SummaryIcons.Dumbbell
        else -> SummaryIcons.Trophy
    }
    Row(
        modifier = Modifier
            .width(scale.dp(272))
            .height(scale.dp(76))
            .clip(RoundedCornerShape(scale.dp(38)))
            .background(SummaryColors.GoldRow)
            .padding(start = scale.dp(12), end = scale.dp(18)),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(scale.dp(10)),
    ) {
        Box(
            modifier = Modifier
                .size(scale.dp(52))
                .clip(CircleShape)
                .background(SummaryColors.GoldBadge),
            contentAlignment = Alignment.Center,
        ) {
            SummaryIcon(icon, SummaryColors.Gold, scale.dp(26), strokeWidth = 2.2f)
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                record.exerciseName,
                style = scale.body(17, Color.White, FontWeight.Bold),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(scale.dp(8))) {
                Text(
                    record.valueText,
                    style = scale.display(16, SummaryColors.GoldText),
                    maxLines = 1,
                    softWrap = false,
                    modifier = Modifier.alignByBaseline(),
                )
                record.diffText?.let {
                    Text(
                        it,
                        style = scale.body(14, SummaryColors.GreenDelta),
                        maxLines = 1,
                        softWrap = false,
                        modifier = Modifier.alignByBaseline(),
                    )
                }
            }
        }
    }
}

/**
 * Average heart rate, whether the phone has the workout, and Done.
 * "Saved" is claimed only once the phone has confirmed it: a workout finished
 * out of the phone's reach is not in the history yet.
 */
@Composable
fun SummaryFinishPage(data: WorkoutSummaryData, scale: SummaryScale, onDone: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        if (data.avgHeartRate > 0) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(scale.dp(8)),
            ) {
                SummaryIcon(SummaryIcons.Heart, SummaryColors.Heart, scale.dp(24), filled = true)
                Text(
                    "AVG HEART RATE",
                    style = scale.body(15, SummaryColors.HeartText, tracking = 1.6f),
                )
            }
            Spacer(Modifier.height(scale.dp(6)))
            Row(horizontalArrangement = Arrangement.spacedBy(scale.dp(6))) {
                Text(
                    "${data.avgHeartRate}",
                    style = scale.display(76, Color.White, tracking = -2f),
                    modifier = Modifier.alignByBaseline(),
                )
                Text(
                    "bpm",
                    style = scale.body(20, SummaryColors.Muted),
                    modifier = Modifier.alignByBaseline(),
                )
            }
            Spacer(Modifier.height(scale.dp(18)))
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(scale.dp(6)),
        ) {
            if (data.savedOnPhone) {
                SummaryIcon(SummaryIcons.Check, SummaryColors.Green, scale.dp(17), strokeWidth = 2.6f)
            } else {
                SummaryIcon(SummaryIcons.Pending, SummaryColors.Muted, scale.dp(17))
            }
            Text(
                if (data.savedOnPhone) "Saved to your history" else "Will sync to your phone",
                style = scale.body(15, SummaryColors.Muted, FontWeight.Bold),
            )
        }
        Spacer(Modifier.height(scale.dp(14)))
        Box(
            modifier = Modifier
                .width(scale.dp(236))
                .height(scale.dp(68))
                .clip(RoundedCornerShape(scale.dp(34)))
                .background(SummaryColors.Green)
                .clickable(role = Role.Button, onClick = onDone),
            contentAlignment = Alignment.Center,
        ) {
            Text("Done", style = scale.body(24, Color.Black))
        }
    }
}
