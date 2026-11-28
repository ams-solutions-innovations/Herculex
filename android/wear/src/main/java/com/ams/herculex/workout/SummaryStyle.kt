@file:OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)

package com.ams.herculex.workout

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Width of the round artboard the recap was designed on. */
const val SUMMARY_DESIGN_SIZE = 384f

object SummaryColors {
    val Green = Color(0xFF30D158)
    val GreenTrack = Color(0xFF14231A)
    val GreenDelta = Color(0xFF5BE584)
    val Blue = Color(0xFF42A5F5)
    val Teal = Color(0xFF4DB6AC)
    val Orange = Color(0xFFFFA726)
    val Heart = Color(0xFFFF453A)
    val HeartText = Color(0xFFFF6B5E)
    val Gold = Color(0xFFFFD60A)
    val GoldText = Color(0xFFFFE066)
    val GoldRow = Color(0xFF2E2A12)
    val GoldBadge = Color(0xFF1C190A)
    val Muted = Color(0xFF8B93A5)
    val Label = Color(0xFFA0A8B8)
    val Tile = Color(0xFF14171E)
    val TileBorder = Color(0xFF242936)
    val Separator = Color(0xFF3A3F4B)
    val ScrollTrack = Color(0xFF2A2F3A)
    val ScrollThumb = Color(0xFFE6E9EF)
}

/**
 * Converts artboard pixels to the screen at hand, and holds the two fonts the
 * design uses (the same files the phone app ships).
 */
class SummaryScale(
    private val factor: Float,
    private val textFactor: Float,
    val display: FontFamily,
    val body: FontFamily,
) {
    fun dp(px: Float): Dp = (px * factor).dp
    fun dp(px: Int): Dp = dp(px.toFloat())
    fun sp(px: Float): TextUnit = (px * textFactor).sp
    fun sp(px: Int): TextUnit = sp(px.toFloat())

    fun display(px: Int, color: Color, tracking: Float = 0f): TextStyle =
        style(display, px, color, FontWeight.Bold, tracking)

    fun body(
        px: Int,
        color: Color,
        weight: FontWeight = FontWeight.ExtraBold,
        tracking: Float = 0f,
    ): TextStyle = style(body, px, color, weight, tracking)

    private fun style(
        family: FontFamily,
        px: Int,
        color: Color,
        weight: FontWeight,
        tracking: Float,
    ) = TextStyle(
        fontFamily = family,
        fontWeight = weight,
        fontSize = sp(px),
        lineHeight = sp(px * 1.18f),
        letterSpacing = sp(tracking),
        color = color,
        fontFeatureSettings = "tnum",
        platformStyle = PlatformTextStyle(includeFontPadding = false),
    )
}

@Composable
fun rememberSummaryScale(): SummaryScale {
    val factor = LocalConfiguration.current.screenWidthDp / SUMMARY_DESIGN_SIZE
    // The layout is fixed to a round screen, so the user's larger font applies
    // only as far as the design can still hold it.
    val fontScale = LocalDensity.current.fontScale
    val textFactor = factor * minOf(fontScale, MAX_FONT_SCALE) / fontScale
    val assets = LocalContext.current.assets
    return remember(factor, textFactor, assets) {
        fun variable(path: String, weight: FontWeight) = Font(
            path = path,
            assetManager = assets,
            weight = weight,
            variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)),
        )
        SummaryScale(
            factor = factor,
            textFactor = textFactor,
            display = FontFamily(variable("fonts/SpaceGrotesk-Variable.ttf", FontWeight.Bold)),
            body = FontFamily(
                variable("fonts/Manrope-Variable.ttf", FontWeight.Bold),
                variable("fonts/Manrope-Variable.ttf", FontWeight.ExtraBold),
            ),
        )
    }
}

private const val MAX_FONT_SCALE = 1.15f

/** The design's icons, as SVG path data on a 24 × 24 grid. */
object SummaryIcons {
    val Dumbbell = listOf("M6 7v10M18 7v10M3 10v4M21 10v4M6 12h12")
    val Sets = listOf("M4 6h16M4 12h16M4 18h10")
    val Exercises = listOf(
        "M6 4h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z",
        "M15 4h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z",
        "M6 13h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2z",
        "M15 13h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2z",
    )
    val Heart = listOf(
        "M20.8 8.6a5 5 0 0 0-8.8-3.2 5 5 0 0 0-8.8 3.2c0 5.4 8.8 10.9 8.8 10.9s8.8-5.5 8.8-10.9z",
    )
    val Trophy = listOf(
        "M8 21h8M12 17v4M7 4h10v5a5 5 0 0 1-10 0V4z",
        "M17 6h3v1.5a3.5 3.5 0 0 1-3.5 3.5M7 6H4v1.5A3.5 3.5 0 0 0 7.5 11",
    )
    val Repeat = listOf(
        "M17 2l3 3-3 3",
        "M4 11V9a4 4 0 0 1 4-4h12",
        "M7 22l-3-3 3-3",
        "M20 13v2a4 4 0 0 1-4 4H4",
    )
    val Check = listOf("M5 12.5l4.5 4.5L19 7.5")
    val ChevronDown = listOf("M6 9l6 6 6-6")
    val CheckRing = listOf("M12 2a10 10 0 1 1 0 20a10 10 0 1 1 0-20z")
    val CheckInRing = listOf("M7.5 12.5l3 3 6-6.5")
    val Pending = listOf("M12 3a9 9 0 1 1 0 18a9 9 0 1 1 0-18z", "M12 7v5l3 2")
}

/**
 * Draws [paths] at [size]. [trim] below 1 draws only that share of a
 * [trimLength]-unit stroke, for the check mark that draws itself.
 */
@Composable
fun SummaryIcon(
    paths: List<String>,
    color: Color,
    size: Dp,
    modifier: Modifier = Modifier,
    strokeWidth: Float = 2.4f,
    filled: Boolean = false,
    trim: Float = 1f,
    trimLength: Float = 20f,
) {
    val parsed = remember(paths) { paths.map { PathParser().parsePathString(it).toPath() } }
    Canvas(modifier = modifier.size(size)) {
        val factor = this.size.width / 24f
        scale(factor, factor, pivot = androidx.compose.ui.geometry.Offset.Zero) {
            val stroke = Stroke(
                width = strokeWidth,
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
                pathEffect = if (trim < 1f) {
                    PathEffect.dashPathEffect(
                        floatArrayOf(trimLength, trimLength),
                        trimLength * (1f - trim),
                    )
                } else {
                    null
                },
            )
            parsed.forEach { path ->
                if (filled) drawPath(path, color) else drawPath(path, color, style = stroke)
            }
        }
    }
}
