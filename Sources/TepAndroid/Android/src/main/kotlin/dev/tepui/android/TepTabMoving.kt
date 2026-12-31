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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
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
 * A mouse or laptop trackpad moves the tab at once past horizontal touch slop. Touch moves at once when
 * the tab strip doesn't overflow horizontally, and always supports hold-to-move or hold-for-menu.
 */
@Composable
internal fun Modifier.tepMovableTab(
    key: String,
    tabs: List<TepWindowTab>,
    moving: TepTabMoving,
    move: ((Int) -> Unit)?,
    openMenu: (() -> Unit)?,
    canScrollHorizontally: Boolean = false,
): Modifier {
    val isRightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
    val now by rememberUpdatedState(tabs)
    val send by rememberUpdatedState(move)
    val open by rememberUpdatedState(openMenu)
    val scrolls by rememberUpdatedState(canScrollHorizontally)
    val haptics = LocalHapticFeedback.current
    var isPointerOver by remember { mutableStateOf(false) }
    return this
        .zIndex(if (moving.moved == key) 1f else 0f)
        .onPlaced { moving.places[key] = it.positionInParent().x to it.size.width.toFloat() }
        .graphicsLayer { translationX = moving.shift(key, now, isRightToLeft) }
        .pointerInput(key) {
            awaitPointerEventScope {
                while (true) {
                    val event = awaitPointerEvent(PointerEventPass.Initial)
                    when (event.type) {
                        PointerEventType.Enter -> if (event.changes.none { it.type == PointerType.Stylus || it.type == PointerType.Eraser }) {
                            isPointerOver = true
                        }
                        PointerEventType.Exit -> isPointerOver = false
                    }
                }
            }
        }
        .pointerInput(key, isRightToLeft) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val isDesktop = tepIsDesktopPointer(currentEvent) || isPointerOver
                val slop = viewConfiguration.touchSlop
                var totalX = 0f
                var totalY = 0f
                var startedByDrag = false
                var startedByHold = false

                if (isDesktop) {
                    if (send == null) return@awaitEachGesture
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val change = event.changes.firstOrNull { it.id == down.id } ?: return@awaitEachGesture
                        if (!change.pressed) return@awaitEachGesture
                        val delta = change.positionChange()
                        totalX += delta.x
                        totalY += delta.y
                        if (abs(totalX) > slop && abs(totalX) >= abs(totalY)) {
                            change.consume()
                            startedByDrag = true
                            break
                        }
                        if (abs(totalY) > slop * 2f) return@awaitEachGesture
                    }
                } else {
                    val allowImmediateTouchDrag = send != null && !scrolls
                    val outcome = withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) {
                        while (true) {
                            val event = awaitPointerEvent(PointerEventPass.Initial)
                            val change = event.changes.firstOrNull { it.id == down.id } ?: return@withTimeoutOrNull "cancel"
                            if (!change.pressed) return@withTimeoutOrNull "cancel"
                            val delta = change.positionChange()
                            totalX += delta.x
                            totalY += delta.y
                            if (allowImmediateTouchDrag && abs(totalX) > slop && abs(totalX) >= abs(totalY)) {
                                change.consume()
                                return@withTimeoutOrNull "drag"
                            }
                            if (abs(totalX) > slop || abs(totalY) > slop) return@withTimeoutOrNull "cancel"
                        }
                        @Suppress("UNREACHABLE_CODE")
                        "cancel"
                    }
                    when (outcome) {
                        "drag" -> startedByDrag = true
                        null -> {
                            startedByHold = true
                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        }
                        else -> return@awaitEachGesture
                    }
                }

                moving.offset = if (startedByDrag) totalX else 0f
                moving.moved = key
                try {
                    var hasMoved = startedByDrag
                    var completed = false
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) {
                            change.consume()
                            completed = true
                            break
                        }
                        val dx = change.positionChange().x
                        totalX += dx
                        if (abs(totalX) > slop) hasMoved = true
                        if (send != null && (hasMoved || open == null)) moving.offset = totalX
                        change.consume()
                    }
                    if (completed && startedByHold && !hasMoved) open?.invoke()
                    val target = moving.target(now, isRightToLeft)
                    if (completed && hasMoved && target != now.indexOfFirst { it.key == key }) send?.invoke(target)
                } finally {
                    moving.moved = null
                    moving.offset = 0f
                }
            }
        }
}

/** What a screen reader offers in place of the drag. */
internal fun Modifier.tepTabMoveActions(index: Int, count: Int, move: (Int) -> Unit): Modifier = semantics {
    customActions = buildList {
        if (index > 0) add(CustomAccessibilityAction("Move Back") { move(index - 1); true })
        if (index < count - 1) add(CustomAccessibilityAction("Move Forward") { move(index + 1); true })
    }
}

@Composable
internal fun rememberTabMoving(): TepTabMoving = remember { TepTabMoving() }
