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
import androidx.compose.ui.unit.dp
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

/** What scrolls, is drawn at any size or tells no height can do with none. Compose would say all that is in it. */
private data class TepAnyHeight(val least: Dp) : LayoutModifier {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) { placeable.place(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int): Int = least.roundToPx()
}

private val anyHeight = setOf(
    "scrollView", "list", "table", "form", "textEditor", "lazyVGrid", "canvas", "webView", "videoPlayer", "nativeHost",
    "navigationStack", "navigationSplitView", "tabView", "toolbar",
)

/** For [TepColumn], which gives a view at least the height that it needs. */
internal fun Modifier.tepLeastHeight(node: TepWidgetNode): Modifier {
    // What is in a view that reads its size has that of the last time.
    val isAny = node.kind in anyHeight || node.kind == "image" && node.imageResizable || node.gestureKind == "geometry" || node.gestureKind == "proposal" ||
        node.aspectRatio != null && node.aspectRatioContentMode != "fill"
    return if (isAny && node.heightDp == null) TepAnyHeight((node.minHeightDp ?: 0f).dp).then(this) else this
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
                val least = fixed.associateWith { measurables[it].least(constraints.maxWidth) }
                // The one that can give least comes first, and leaves the others what it doesn't need of its share.
                fixed.sortedBy { ideal.getValue(it) - least.getValue(it) }.forEachIndexed { place, index ->
                    measure(index, loose.copy(maxHeight = max(max(left, 0) / (fixed.size - place), least.getValue(index))))
                }
            }
            var sharing = shares.count { it != null }
            // Beside what scrolls there can be rows that need their height. Those views that need most come first.
            val least = shares.mapIndexed { index, share -> if (share?.fills == true) measurables[index].least(constraints.maxWidth) else 0 }
            shares.indices.filter { shares[it] != null }.sortedByDescending { least[it] }.forEach { index ->
                val height = max(max(left, 0) / sharing--, least[index])
                measure(index, loose.copy(minHeight = if (shares[index]!!.fills) height else 0, maxHeight = height))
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
        measurables.sumOf { if ((it.parentData as? TepShare)?.fills == false) 0 else it.least(width) } + spacing.roundToPx() * max(measurables.size - 1, 0)

    /** By itself Compose would have the first view take all of the height, and one of a fixed ratio tell its width for none. */
    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int {
        val (sharing, fixed) = measurables.partition { it.parentData is TepShare }
        val share = if (height == Constraints.Infinity || sharing.isEmpty()) height else {
            val taken = fixed.sumOf { runCatching { it.maxIntrinsicHeight(Constraints.Infinity) }.getOrDefault(0) }
            max(height - taken - spacing.roundToPx() * (measurables.size - 1), 0) / sharing.size
        }
        return measurables.maxOfOrNull { it.maxIntrinsicWidth(if (it.parentData is TepShare) share else height) } ?: 0
    }

    private fun IntrinsicMeasurable.least(width: Int): Int = runCatching { minIntrinsicHeight(width) }.getOrDefault(0)
}
