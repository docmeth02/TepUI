package dev.tepui.android

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.AnchoredDraggableState
import androidx.compose.foundation.gestures.DraggableAnchors
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.anchoredDraggable
import androidx.compose.foundation.gestures.animateTo
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.SnapshotStateMap
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.dismiss
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** The sheets that a window shows over its page, by their handles. Null in a dialog, which has none. */
internal val LocalTepOpenSheets = staticCompositionLocalOf<SnapshotStateMap<Long, @Composable () -> Unit>?> { null }

/**
 * A sheet with detents of any height, of which Material's own sheets only know half and full. For
 * `presentationBackgroundInteraction` the page behind it can be used while the sheet is no higher than [openThrough].
 * [heights] are the detents in dp, the lowest first. [detent] is the one that the app wants, and [onDetent] tells the one
 * it has come to.
 */
@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
internal fun TepOpenSheet(
    heights: List<Float>,
    openThrough: Float,
    isLocked: Boolean,
    confirmsDismissal: Boolean = false,
    hasHandle: Boolean,
    shape: Shape,
    color: Color,
    detent: Int?,
    onDetent: (Int) -> Unit,
    onCovers: (Boolean) -> Unit,
    onDismiss: () -> Unit,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    // 0 is off the screen, and the others are the detents from 1 on.
    val state = remember { AnchoredDraggableState(0) }
    var room by remember { mutableIntStateOf(0) }
    var isUp by remember { mutableStateOf(false) }
    val close by rememberUpdatedState(onDismiss)
    val confirms by rememberUpdatedState(confirmsDismissal)
    val restoreDetent by rememberUpdatedState(detent?.plus(1) ?: 1)
    // As for other sheets, a detent is the height of the content.
    val more = (if (hasHandle) 18.dp else 0.dp) + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    fun pixels(detent: Int) = with(density) { (heights[(detent - 1).coerceIn(heights.indices)].dp + more).toPx() }

    LaunchedEffect(room, heights, isLocked, isUp, more) {
        if (room == 0) return@LaunchedEffect
        state.updateAnchors(
            DraggableAnchors {
                if (!isLocked || !isUp) 0 at room.toFloat()
                heights.indices.forEach { (it + 1) at (room - pixels(it + 1)).coerceAtLeast(0f) }
            },
        )
        if (!isUp) {
            state.animateTo(detent?.plus(1) ?: 1)
            isUp = true
        }
    }
    LaunchedEffect(detent, isUp) {
        if (isUp && detent != null && state.currentValue > 0) state.animateTo(detent + 1)
    }
    val tellDetent by rememberUpdatedState(onDetent)
    LaunchedEffect(state) {
        snapshotFlow { if (isUp) state.settledValue else 0 }.collect { if (it > 0) tellDetent(it - 1) }
    }
    LaunchedEffect(state) {
        snapshotFlow { isUp && state.settledValue == 0 }.collect {
            if (it) {
                close()
                if (confirms) state.animateTo(restoreDetent)
            }
        }
    }
    var backProgress by remember { mutableFloatStateOf(0f) }
    TepOpenSheetBackHandlers(
        isLocked = isLocked,
        onProgress = { backProgress = it },
        onCancel = { backProgress = 0f },
        onCommit = {
            backProgress = 0f
            if (confirms) close() else scope.launch { state.animateTo(0) }
        },
    )

    val scrolling = remember(state) {
        object : NestedScrollConnection {
            private fun drag(by: Float) = Offset(0f, state.dispatchRawDelta(by))

            override fun onPreScroll(available: Offset, source: NestedScrollSource) =
                if (available.y < 0 && source == NestedScrollSource.UserInput) drag(available.y) else Offset.Zero

            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource) =
                if (source == NestedScrollSource.UserInput) drag(available.y) else Offset.Zero

            override suspend fun onPreFling(available: Velocity): Velocity {
                val offset = state.requireOffset()
                if (state.anchors.positionOf(state.currentValue) == offset) return Velocity.Zero
                state.anchors.closestAnchor(offset + available.y / 10)?.let { state.animateTo(it) }
                return available
            }
        }
    }

    Box(Modifier.fillMaxSize().onSizeChanged { room = it.height }, contentAlignment = Alignment.TopCenter) {
        val target = state.targetValue
        val covers = target > 0 && heights[(target - 1).coerceIn(heights.indices)] > openThrough + 1
        val tellCovers by rememberUpdatedState(onCovers)
        DisposableEffect(covers) {
            tellCovers(covers)
            onDispose { tellCovers(false) }
        }
        if (covers) {
            Box(
                Modifier.fillMaxSize().background(BottomSheetDefaults.ScrimColor).pointerInput(isLocked, heights, openThrough) {
                    detectTapGestures {
                        val open = heights.indexOfLast { it <= openThrough + 1 } + 1
                        if (open > 0) {
                            scope.launch { state.animateTo(open) }
                        } else if (!isLocked) {
                            if (confirms) close() else scope.launch { state.animateTo(0) }
                        }
                    }
                },
            )
        }
        val backPreviewMod = if (backProgress > 0f) {
            Modifier.graphicsLayer {
                transformOrigin = TransformOrigin(0.5f, 1f)
                val scale = 1f - backProgress * 0.04f
                scaleX = scale
                scaleY = scale
                val currentOffset = if (state.offset.isNaN()) room.toFloat() else state.offset
                translationY = (room - currentOffset).coerceAtLeast(0f) * 0.25f * backProgress
            }
        } else {
            Modifier
        }
        Surface(
            modifier = Modifier
                .offset { IntOffset(0, if (state.offset.isNaN()) room else state.offset.roundToInt()) }
                .then(backPreviewMod)
                .widthIn(max = BottomSheetDefaults.SheetMaxWidth)
                .fillMaxWidth()
                // Read here, a drag lays the sheet out again but composes nothing.
                .layout { measurable, constraints ->
                    val shown = if (room > 0 && !state.offset.isNaN()) room - state.offset else 0f
                    val height = (if (shown > 0f) shown.coerceAtLeast(pixels(1)) else pixels(maxOf(state.currentValue, target, 1))).roundToInt()
                    val sheet = measurable.measure(constraints.copy(minHeight = height, maxHeight = height))
                    layout(sheet.width, sheet.height) { sheet.place(0, 0) }
                }
                .nestedScroll(scrolling)
                .anchoredDraggable(state, Orientation.Vertical)
                .semantics { if (!isLocked) dismiss { scope.launch { state.animateTo(0) }; true } }
                .testTag("tepui.sheet"),
            shape = shape,
            color = color,
            shadowElevation = 6.dp,
        ) {
            Column(Modifier.navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                if (hasHandle) {
                    Box(
                        Modifier
                            .padding(top = 8.dp, bottom = 6.dp)
                            .size(width = 32.dp, height = 4.dp)
                            .background(
                                MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f),
                                RoundedCornerShape(2.dp),
                            ),
                    )
                }
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) { content() }
            }
        }
    }
}

@Composable
private fun TepOpenSheetBackHandlers(
    isLocked: Boolean,
    onProgress: (Float) -> Unit,
    onCancel: () -> Unit,
    onCommit: () -> Unit,
) {
    val pageActive = LocalTepPageActive.current.value
    BackHandler(enabled = pageActive && isLocked) {}
    if (LocalOnBackPressedDispatcherOwner.current != null) {
        PredictiveBackHandler(enabled = pageActive && !isLocked) { progress ->
            try {
                progress.collect { event ->
                    onProgress(event.progress.coerceIn(0f, 1f))
                }
                onCommit()
            } catch (_: CancellationException) {
                onCancel()
            }
        }
    }
}
