package dev.tepui.android

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutModifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private data class TepShare(val fills: Boolean) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any = this@TepShare
}

/** In a [TepColumn]: gets an equal share of the height that is left, and has to fill it if it [fills]. */
@Stable
internal fun Modifier.tepRest(fills: Boolean = true): Modifier = then(TepShare(fills))

/** A text can do with one line, if there isn't room for more. */
internal object TepGivesLines : LayoutModifier {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) { placeable.place(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int): Int =
        min(measurable.minIntrinsicHeight(Constraints.Infinity), measurable.minIntrinsicHeight(width))
}

/**
 * A `Column` that cuts nothing when it is too low, as a `VStack`: what can do with less gives way, and what still
 * doesn't fit reaches past its ends as [bias] says, from -1 for the bottom only to 1 for the top only.
 */
@Composable
internal fun TepColumn(modifier: Modifier, alignment: Alignment.Horizontal, spacing: Dp, bias: Float, content: @Composable () -> Unit) {
    Layout(content, modifier, TepColumnPolicy(alignment, spacing, bias))
}

private data class TepColumnPolicy(val alignment: Alignment.Horizontal, val spacing: Dp, val bias: Float) : MeasurePolicy {
    override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val gaps = spacing.roundToPx() * max(measurables.size - 1, 0)
        val placeables = arrayOfNulls<Placeable>(measurables.size)
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val shares = measurables.map { it.parentData as? TepShare }
        var left = constraints.maxHeight - gaps
        fun measure(index: Int, limits: Constraints) {
            placeables[index] = measurables[index].measure(limits)
            left -= placeables[index]!!.measuredHeight
        }
        if (!constraints.hasBoundedHeight) {
            measurables.indices.forEach { measure(it, loose) }
        } else {
            val fixed = measurables.indices.filter { shares[it] == null }
            // Some views, such as lazy ones, can't tell theirs. They get what there is.
            val ideal = fixed.associateWith { runCatching { measurables[it].maxIntrinsicHeight(constraints.maxWidth) }.getOrDefault(0) }
            if (ideal.values.sum() <= left) {
                fixed.forEach { measure(it, loose.copy(maxHeight = max(left, 0))) }
            } else {
                val least = fixed.associateWith { runCatching { measurables[it].minIntrinsicHeight(constraints.maxWidth) }.getOrDefault(0) }
                // The one that can give least comes first, and leaves the others what it doesn't need of its share.
                fixed.sortedBy { ideal.getValue(it) - least.getValue(it) }.forEachIndexed { place, index ->
                    measure(index, loose.copy(maxHeight = max(max(left, 0) / (fixed.size - place), least.getValue(index))))
                }
            }
            var sharing = shares.count { it != null }
            shares.forEachIndexed { index, share ->
                if (share == null) return@forEachIndexed
                val height = max(left, 0) / sharing--
                measure(index, loose.copy(minHeight = if (share.fills) height else 0, maxHeight = height))
            }
        }
        val total = placeables.sumOf { it!!.measuredHeight } + gaps
        val width = max(constraints.minWidth, placeables.maxOfOrNull { it!!.width } ?: 0)
        val height = max(total, constraints.minHeight)
        // Compose centers what is larger than its room.
        val start = ((constraints.constrainHeight(height) - height) * bias / 2).roundToInt()
        return layout(width, height) {
            var y = start
            placeables.forEach {
                // As above, of a view in this stack that is larger than its share.
                it!!.place(alignment.align(it.width, width, layoutDirection), y + (it.measuredHeight - it.height) / 2)
                y += it.measuredHeight + spacing.roundToPx()
            }
        }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int =
        measurables.sumOf { if (it.parentData is TepShare) 0 else it.minIntrinsicHeight(width) } + spacing.roundToPx() * max(measurables.size - 1, 0)
}
