package dev.tepui.android

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollableDefaults
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth

/**
 * `.scrollClipDisabled()`: content that scrolls and shows outside of its place too. `verticalScroll` always cuts it off,
 * but only that tells a `ScrollState` how far it can go. So there is an empty one beside the content, as long as that is.
 */
@Composable
internal fun TepUnclippedScroll(
    state: ScrollState, isVertical: Boolean, isEnabled: Boolean, fling: FlingBehavior?, modifier: Modifier, content: @Composable () -> Unit,
) {
    val length = remember { mutableIntStateOf(0) }
    val orientation = if (isVertical) Orientation.Vertical else Orientation.Horizontal
    val isReversed = ScrollableDefaults.reverseDirection(LocalLayoutDirection.current, orientation, reverseScrolling = false)
    val scrolls = if (isVertical) Modifier.verticalScroll(state, enabled = false) else Modifier.horizontalScroll(state, enabled = false)
    Layout(
        content = {
            Box { content() }
            Spacer(scrolls.layout { measurable, _ ->
                val size = if (isVertical) Constraints.fixed(0, length.intValue) else Constraints.fixed(length.intValue, 0)
                val placeable = measurable.measure(size)
                layout(placeable.width, placeable.height) {}
            })
        },
        modifier = modifier.scrollable(state, orientation, isEnabled, isReversed, fling),
    ) { (shown, empty), constraints ->
        val free = if (isVertical) constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity) else constraints.copy(minWidth = 0, maxWidth = Constraints.Infinity)
        val placeable = shown.measure(free)
        length.intValue = if (isVertical) placeable.height else placeable.width
        val width = constraints.constrainWidth(placeable.width)
        val height = constraints.constrainHeight(placeable.height)
        empty.measure(Constraints.fixed(width, height)).let { range ->
            layout(width, height) {
                range.placeRelative(0, 0)
                placeable.placeRelativeWithLayer(if (isVertical) 0 else -state.value, if (isVertical) -state.value else 0)
            }
        }
    }
}
