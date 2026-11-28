package com.ams.herculex.workout

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.wear.compose.material.Text
import kotlin.math.cos
import kotlin.math.sin

/** Length of the whole entrance timeline, in milliseconds. */
private const val TIMELINE_MS = 2100

private val RingEasing = CubicBezierEasing(0.3f, 0.7f, 0.2f, 1f)
private val SettleEasing = CubicBezierEasing(0.2f, 0.8f, 0.2f, 1f)
private val OvershootEasing = CubicBezierEasing(0.34f, 1.56f, 0.64f, 1f)

/** Progress of the part of the timeline that starts at [delayMs]. */
private fun Float.phase(delayMs: Int, durationMs: Int, easing: Easing = LinearOutSlowInEasing): Float =
    easing.transform(((this - delayMs) / durationMs).coerceIn(0f, 1f))

/**
 * "Workout complete": a ring of five segments closes, then duration, volume and
 * sets count up. [animate] is false once the entrance has been seen; tapping
 * replays it.
 */
@Composable
fun SummaryCompletePage(
    data: WorkoutSummaryData,
    scale: SummaryScale,
    animate: Boolean,
    onAnimationShown: () -> Unit,
) {
    val context = LocalContext.current
    val motionOff = remember {
        Settings.Global.getFloat(
            context.contentResolver,
            Settings.Global.ANIMATOR_DURATION_SCALE,
            1f,
        ) == 0f
    }
    val time = remember {
        Animatable(if (animate && !motionOff) 0f else TIMELINE_MS.toFloat())
    }
    var replays by remember { mutableIntStateOf(0) }

    LaunchedEffect(replays) {
        if (replays > 0 && !motionOff) time.snapTo(0f)
        onAnimationShown()
        val remaining = TIMELINE_MS - time.value.toInt()
        if (remaining > 0) {
            time.animateTo(TIMELINE_MS.toFloat(), tween(remaining, easing = LinearEasing))
        }
    }

    val t = time.value
    val count = t.phase(450, 1300) { p -> 1f - (1f - p) * (1f - p) * (1f - p) }
    val bob = rememberInfiniteTransition(label = "summaryChevron").animateFloat(
        initialValue = 0f,
        targetValue = if (motionOff) 0f else 5f,
        animationSpec = infiniteRepeatable(tween(800), RepeatMode.Reverse),
        label = "summaryChevronOffset",
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
            ) { replays++ },
        contentAlignment = Alignment.Center,
    ) {
        CompletionGlow(t, scale)
        CompletionRing(t)

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(scale.dp(8)),
            ) {
                CompletionBadge(t, scale)
                Text(
                    text = "WORKOUT COMPLETE",
                    style = scale.body(16, SummaryColors.Green, tracking = 1.6f),
                    maxLines = 1,
                    modifier = Modifier.fadeUp(t.phase(300, 500), scale),
                )
            }
            Spacer(Modifier.height(scale.dp(10)))
            Text(
                text = data.workoutName,
                style = scale.display(28, Color.White),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .widthIn(max = scale.dp(280))
                    .fadeUp(t.phase(420, 500), scale),
            )
            val settle = t.phase(500, 600, SettleEasing)
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.alpha(settle).scale(0.85f + 0.15f * settle),
            ) {
                Spacer(Modifier.height(scale.dp(8)))
                Text(
                    text = SummaryModel.duration((data.durationSeconds * count).toLong()),
                    style = scale.display(
                        if (data.durationSeconds >= 3600) 72 else 88,
                        Color.White,
                        tracking = -3f,
                    ),
                    maxLines = 1,
                    softWrap = false,
                )
                Text(
                    text = "DURATION",
                    style = scale.body(15, SummaryColors.Muted, tracking = 1.8f),
                )
            }
            Spacer(Modifier.height(scale.dp(16)))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(scale.dp(14)),
                modifier = Modifier.fadeUp(t.phase(900, 500), scale),
            ) {
                val (volume, unit) = SummaryModel.volume(
                    data.totalVolumeKg * count,
                    data.totalVolumeKg,
                )
                Text("$volume $unit", style = scale.body(22, SummaryColors.Blue))
                Box(
                    Modifier
                        .size(scale.dp(6))
                        .clip(CircleShape)
                        .background(SummaryColors.Separator),
                )
                Text(
                    "${Math.round(data.completedSets * count)} sets",
                    style = scale.body(22, SummaryColors.Teal),
                )
            }
        }

        // "More below."
        SummaryIcon(
            paths = SummaryIcons.ChevronDown,
            color = SummaryColors.Muted,
            size = scale.dp(22),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(bottom = scale.dp(26))
                .offset(y = scale.dp(bob.value))
                .alpha(t.phase(1490, 400)),
        )
    }
}

private fun Modifier.fadeUp(progress: Float, scale: SummaryScale): Modifier =
    offset(y = scale.dp(10f * (1f - progress))).alpha(progress)

@Composable
private fun CompletionGlow(t: Float, scale: SummaryScale) {
    val p = t.phase(890, 1200, LinearEasing)
    // Up to full over the first 40 %, then back down to nothing.
    val strength = if (p < 0.4f) p / 0.4f * 0.55f else (1f - p) / 0.6f * 0.55f
    if (strength <= 0f) return
    Box(
        Modifier
            .size(scale.dp(300))
            .alpha(strength)
            .background(
                Brush.radialGradient(
                    0f to SummaryColors.Green.copy(alpha = 0.28f),
                    0.7f to Color.Transparent,
                    1f to Color.Transparent,
                ),
            ),
    )
}

@Composable
private fun CompletionRing(t: Float) {
    Canvas(Modifier.fillMaxSize()) {
        val unit = size.minDimension / SUMMARY_DESIGN_SIZE
        val radius = 180f * unit
        val topLeft = Offset(center.x - radius, center.y - radius)
        val arcSize = Size(radius * 2, radius * 2)
        drawCircle(
            color = SummaryColors.GreenTrack,
            radius = radius,
            style = Stroke(width = 8f * unit),
        )
        repeat(5) { index ->
            val sweep = 67.55f * t.phase(150 + index * 110, 550, RingEasing)
            // A zero sweep with round caps still paints a dot.
            if (sweep > 0.1f) {
                drawArc(
                    color = SummaryColors.Green,
                    startAngle = -87.77f + index * 72f,
                    sweepAngle = sweep,
                    useCenter = false,
                    topLeft = topLeft,
                    size = arcSize,
                    style = Stroke(width = 8f * unit, cap = StrokeCap.Round),
                )
            }
        }
        val pulse = t.phase(1010, 1000)
        if (pulse > 0f && pulse < 1f) {
            val strength = if (pulse < 0.25f) pulse * 3f else (1f - pulse)
            drawCircle(
                color = SummaryColors.Green.copy(alpha = strength.coerceIn(0f, 0.75f)),
                radius = radius * (0.97f + 0.09f * pulse),
                style = Stroke(width = 3f * unit),
            )
        }
    }
}

private val SparkColors = listOf(
    SummaryColors.Green,
    SummaryColors.Gold,
    SummaryColors.Blue,
    SummaryColors.Green,
    Color.White,
    SummaryColors.Gold,
    SummaryColors.Teal,
    SummaryColors.Green,
)

/** The check that pops in, with eight sparks flying off it. */
@Composable
private fun CompletionBadge(t: Float, scale: SummaryScale) {
    Box(Modifier.size(scale.dp(26))) {
        Canvas(Modifier.fillMaxSize()) {
            val unit = size.minDimension / 26f
            val p = t.phase(550, 700)
            if (p <= 0f || p >= 1f) return@Canvas
            val strength = if (p < 0.15f) p / 0.15f else (1f - p) / 0.85f
            SparkColors.forEachIndexed { index, color ->
                // First spark straight up, then every 45 degrees.
                val angle = Math.toRadians(index * 45.0 - 90.0)
                drawCircle(
                    color = color.copy(alpha = strength.coerceIn(0f, 1f)),
                    radius = 2f * unit * (1f - 0.7f * p),
                    center = Offset(
                        center.x + (cos(angle) * 26f * unit * p).toFloat(),
                        center.y + (sin(angle) * 26f * unit * p).toFloat(),
                    ),
                )
            }
        }
        val pop = t.phase(100, 600, OvershootEasing)
        Box(Modifier.width(scale.dp(26)).alpha(pop.coerceIn(0f, 1f)).scale(0.3f + 0.7f * pop)) {
            SummaryIcon(
                paths = SummaryIcons.CheckRing,
                color = SummaryColors.Green,
                size = scale.dp(26),
                strokeWidth = 2.6f,
            )
            val draw = t.phase(450, 400)
            if (draw > 0f) {
                SummaryIcon(
                    paths = SummaryIcons.CheckInRing,
                    color = SummaryColors.Green,
                    size = scale.dp(26),
                    strokeWidth = 2.6f,
                    trim = draw,
                )
            }
        }
    }
}
