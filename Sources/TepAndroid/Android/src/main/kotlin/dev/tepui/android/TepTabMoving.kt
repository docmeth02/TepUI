package dev.tepui.android

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.AwaitPointerEventScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.positionChangeIgnoreConsumed
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.zIndex
import kotlin.math.abs

/** The tab of a strip that a person moves, and where the others are. */
internal class TepTabMoving {
    var moved by mutableStateOf<String?>(null)
    var offset by mutableFloatStateOf(0f)
    /** Let go here it leaves the strip. */
    var isOutside by mutableStateOf(false)

    /** Left side and width by key, without what moving adds. */
    val places = mutableMapOf<String, Pair<Float, Float>>()

    private fun middle(key: String) = places[key]?.let { it.first + it.second / 2 } ?: 0f

    /** The index that the moved tab gets if it is let go now. */
    fun target(tabs: List<TepWindowTab>, isRightToLeft: Boolean): Int {
        val key = moved ?: return -1
        val from = tabs.indexOfFirst { it.key == key }
        val forward = if (isRightToLeft) -1 else 1
        val at = (middle(key) + offset) * forward
        val half = (places[key]?.second ?: 0f) / 2
        // A tab gives way once the edge that comes towards it is past its middle.
        return tabs.withIndex().count { (index, tab) ->
            index != from && middle(tab.key) * forward < if (index > from) at + half else at - half
        }
    }

    /** How far a tab is drawn from its place: the others make room. */
    fun shift(key: String, tabs: List<TepWindowTab>, isRightToLeft: Boolean): Float {
        val movedKey = moved ?: return 0f
        if (key == movedKey) return offset
        val from = tabs.indexOfFirst { it.key == movedKey }
        val index = tabs.indexOfFirst { it.key == key }
        val to = target(tabs, isRightToLeft)
        val width = (places[movedKey]?.second ?: 0f) * if (isRightToLeft) -1 else 1
        return if (index in (from + 1)..to) -width else if (index in to until from) width else 0f
    }
}

/**
 * A mouse or trackpad moves the tab at once. So does a finger, unless the strip [scrolls]: then it has to hold the tab first.
 * One that holds it still opens the menu.
 */
@Composable
internal fun Modifier.tepMovableTab(
    key: String, tabs: List<TepWindowTab>, moving: TepTabMoving, move: ((Int) -> Unit)?, openMenu: (() -> Unit)?,
    tearOff: (() -> Unit)? = null, scrolls: Boolean = false,
): Modifier {
    val isRightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
    val now by rememberUpdatedState(tabs)
    val send by rememberUpdatedState(move)
    val open by rememberUpdatedState(openMenu)
    val tear by rememberUpdatedState(tearOff)
    val waits by rememberUpdatedState(scrolls)
    val haptics = LocalHapticFeedback.current
    val hover = remember { TepHover() }
    return this
        .zIndex(if (moving.moved == key) 1f else 0f)
        .onPlaced { moving.places[key] = it.positionInParent().x to it.size.width.toFloat() }
        .graphicsLayer {
            translationX = moving.shift(key, now, isRightToLeft)
            if (moving.moved == key && moving.isOutside) alpha = 0.5f
        }
        .tepNotesHover(hover)
        .pointerInput(key, isRightToLeft) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val isDesktop = tepIsDesktopPointer(currentEvent) || hover.isOver
                if (isDesktop && send == null && tear == null) return@awaitEachGesture
                val slop = viewConfiguration.touchSlop
                var way = Offset.Zero

                /** Whether the tab begins to move, or else the gesture isn't for it. */
                suspend fun AwaitPointerEventScope.begins(): Boolean {
                    while (true) {
                        val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id }
                        if (change == null || !change.pressed) return false
                        way += change.positionChange()
                        if (way.getDistance() <= slop) continue
                        val isAlong = abs(way.x) >= abs(way.y) && send != null
                        if (if (isDesktop) isAlong || tear != null else isAlong && !waits) {
                            change.consume()
                            return true
                        }
                        if (!isDesktop || abs(way.y) > slop * 2) return false
                    }
                }
                // Null where a finger stays.
                val begins = if (isDesktop) begins() else withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) { begins() }
                if (begins == false) return@awaitEachGesture
                if (begins == null) haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                var hasMoved = begins == true
                moving.offset = if (hasMoved && send != null) way.x else 0f
                moving.moved = key
                try {
                    while (true) {
                        val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: return@awaitEachGesture
                        // Also the lift, which isn't a tap on the button inside.
                        change.consume()
                        if (!change.pressed) break
                        way += change.positionChangeIgnoreConsumed()
                        val outside = maxOf(-change.position.y, change.position.y - size.height)
                        moving.isOutside = tear != null && outside > size.height
                        if (abs(way.x) > slop || moving.isOutside) hasMoved = true
                        if (send != null && (hasMoved || open == null)) moving.offset = way.x
                    }
                    val target = moving.target(now, isRightToLeft)
                    if (!hasMoved) open?.invoke()
                    else if (moving.isOutside) tear?.invoke()
                    else if (send != null && target != now.indexOfFirst { it.key == key }) send?.invoke(target)
                } finally {
                    moving.moved = null
                    moving.isOutside = false
                    moving.offset = 0f
                }
            }
        }
}

/** What a screen reader offers in place of the drag. */
internal fun Modifier.tepTabMoveActions(index: Int, count: Int, move: ((Int) -> Unit)?, tearOff: (() -> Unit)?): Modifier = semantics {
    customActions = buildList {
        if (move != null && index > 0) add(CustomAccessibilityAction("Move Back") { move(index - 1); true })
        if (move != null && index < count - 1) add(CustomAccessibilityAction("Move Forward") { move(index + 1); true })
        if (tearOff != null) add(CustomAccessibilityAction("Move to New Window") { tearOff(); true })
    }
}

@Composable
internal fun rememberTabMoving(): TepTabMoving = remember { TepTabMoving() }
