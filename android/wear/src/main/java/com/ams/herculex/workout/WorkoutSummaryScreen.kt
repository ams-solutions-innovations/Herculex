@file:OptIn(
    androidx.compose.foundation.ExperimentalFoundationApi::class,
    androidx.compose.ui.ExperimentalComposeUiApi::class,
)

package com.ams.herculex.workout

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.navigation.NavController
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.sign

/**
 * The recap shown after finishing a workout: full-screen pages, swiped or
 * turned through vertically.
 */
@Composable
fun WorkoutSummaryScreen(
    navController: NavController,
    viewModel: WorkoutViewModel,
) {
    val summary by viewModel.finishedWorkoutSummary.collectAsState()
    val data = summary ?: WorkoutSummaryData(
        workoutName = "Workout",
        durationSeconds = 0L,
        totalVolumeKg = 0.0,
        completedSets = 0,
        totalExercises = 0,
    )
    val scale = rememberSummaryScale()
    val pages = remember(data.prList) { SummaryModel.pages(data) }
    val pagerState = rememberPagerState(pageCount = { pages.size })
    // The entrance plays once, not again on every swipe back to the top.
    var entranceShown by rememberSaveable { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .rotaryPages(pagerState, pages.size),
    ) {
        VerticalPager(state = pagerState, modifier = Modifier.fillMaxSize()) { index ->
            when (val page = pages[index]) {
                SummaryPage.Complete -> SummaryCompletePage(
                    data = data,
                    scale = scale,
                    animate = !entranceShown,
                    onAnimationShown = { entranceShown = true },
                )
                SummaryPage.Stats -> SummaryStatsPage(data, scale)
                is SummaryPage.Records -> SummaryRecordsPage(page.records, data.prList.size, scale)
                SummaryPage.Finish -> SummaryFinishPage(data, scale) {
                    viewModel.clearFinishedSummary()
                    navController.popBackStack("home", inclusive = false)
                }
            }
        }
        SummaryScrollIndicator(pagerState, pages.size)
    }
}

/** One detent of the bezel or a short turn of the crown moves one page. */
@Composable
private fun Modifier.rotaryPages(state: PagerState, pageCount: Int): Modifier {
    val focusRequester = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    var travelled by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) {
        // The screen is not focusable yet during the navigation transition.
        repeat(10) {
            delay(100)
            runCatching { focusRequester.requestFocus() }
        }
    }
    return onRotaryScrollEvent { event ->
        travelled += event.verticalScrollPixels
        if (abs(travelled) >= ROTARY_PIXELS_PER_PAGE) {
            val target = (state.targetPage + travelled.sign.toInt()).coerceIn(0, pageCount - 1)
            travelled = 0f
            scope.launch { state.animateScrollToPage(target) }
        }
        true
    }
        .focusRequester(focusRequester)
        .focusable()
}

private const val ROTARY_PIXELS_PER_PAGE = 48f

/**
 * The curved position bar on the right edge. Absent on the first page, which
 * has its own ring and a "more below" chevron.
 */
@Composable
private fun SummaryScrollIndicator(state: PagerState, pageCount: Int) {
    Canvas(Modifier.fillMaxSize()) {
        val position = state.currentPage + state.currentPageOffsetFraction
        val visibility = position.coerceIn(0f, 1f)
        if (visibility <= 0f) return@Canvas
        val unit = size.minDimension / SUMMARY_DESIGN_SIZE
        val radius = 176f * unit
        val topLeft = Offset(center.x - radius, center.y - radius)
        val arcSize = Size(radius * 2, radius * 2)
        val stroke = Stroke(width = 6f * unit, cap = StrokeCap.Round)
        val thumb = SCROLL_ARC_DEGREES / pageCount
        drawArc(
            color = SummaryColors.ScrollTrack.copy(alpha = visibility),
            startAngle = -SCROLL_ARC_DEGREES / 2,
            sweepAngle = SCROLL_ARC_DEGREES,
            useCenter = false,
            topLeft = topLeft,
            size = arcSize,
            style = stroke,
        )
        drawArc(
            color = SummaryColors.ScrollThumb.copy(alpha = visibility),
            startAngle = -SCROLL_ARC_DEGREES / 2 + thumb * position,
            sweepAngle = thumb,
            useCenter = false,
            topLeft = topLeft,
            size = arcSize,
            style = stroke,
        )
    }
}

private const val SCROLL_ARC_DEGREES = 60f
