package dev.tepui.android

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import kotlin.math.atan2
import kotlin.math.hypot

/**
 * Shows the view through a matrix of three by three, in points from its top left corner, or from the right one where
 * [anchorX] is 1. A point is a row, and the
 * third column is for perspective, with which fingers still find the view where it is without it.
 */
internal fun Modifier.tepProjected(parts: List<Float>, anchorX: Float = 0f): Modifier = when {
    parts.size != 9 -> this
    parts[2] == 0f && parts[5] == 0f && parts[8] == 1f -> tepInLayers(parts, anchorX)
    else -> drawWithContent {
        val matrix = Matrix()
        for ((from, row) in listOf(0, 1, 3).withIndex()) for ((to, column) in listOf(0, 1, 3).withIndex()) {
            val scale = (if (from == 2) density else 1f) / (if (to == 2) density else 1f)
            matrix[row, column] = parts[from * 3 + to] * scale
        }
        val side = size.width * anchorX
        withTransform({ translate(side); transform(matrix); translate(-side) }) { this@drawWithContent.drawContent() }
    }
}

/** Every such matrix is a turn, a scaling and another turn, which layers can do, and fingers go through layers. */
private fun Modifier.tepInLayers(parts: List<Float>, anchorX: Float): Modifier {
    val (a, b) = parts
    val c = parts[3]
    val d = parts[4]
    val even = hypot((a + d) / 2, (b - c) / 2)
    val uneven = hypot((a - d) / 2, (b + c) / 2)
    val first = atan2((b + c) / 2, (a - d) / 2)
    val second = atan2((b - c) / 2, (a + d) / 2)
    return graphicsLayer {
        transformOrigin = TransformOrigin(anchorX, 0f)
        translationX = parts[6] * density
        translationY = parts[7] * density
        rotationZ = Math.toDegrees((second + first) / 2.0).toFloat()
        scaleX = even + uneven
        scaleY = even - uneven
    }.graphicsLayer {
        transformOrigin = TransformOrigin(anchorX, 0f)
        rotationZ = Math.toDegrees((second - first) / 2.0).toFloat()
    }
}
