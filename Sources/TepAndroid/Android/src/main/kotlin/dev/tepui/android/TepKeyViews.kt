package dev.tepui.android

import android.view.View
import androidx.compose.foundation.focusable
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalView

/**
 * A view with `.onKeyPress`. The innermost around the focus hears a key first and asks those around it, but all of them come
 * before lists, buttons and scroll views, which hear it in Compose's second pass.
 */
internal class TepKeyView(val window: View, val around: TepKeyView?) {
    val inside = mutableSetOf<TepKeyView>()
    var hasFocus = false
    var hear: (KeyEvent) -> Boolean = { false }

    fun preview(event: KeyEvent): Boolean {
        // What is typed into a text field goes from the outside in, as on a Mac.
        if (window.onCheckIsTextEditor()) return hear(event)
        if (inside.any { it.hasFocus }) return false // it asks this one
        return generateSequence(this) { it.around }.any { it.hear(event) }
    }
}

internal val LocalTepKeyView = compositionLocalOf<TepKeyView?> { null }

@Composable
internal fun rememberTepKeyView(handle: Long): TepKeyView {
    val window = LocalView.current
    // Not those behind a dialog.
    val around = LocalTepKeyView.current?.takeIf { it.window === window }
    val view = remember(handle, window, around) { TepKeyView(window, around) }
    DisposableEffect(view) {
        around?.inside?.add(view)
        onDispose { around?.inside?.remove(view) }
    }
    return view
}

/** `view` is null for those that hear a key last, after a text field inside. */
internal fun Modifier.tepKeyPresses(handle: Long, node: TepWidgetNode, view: TepKeyView?, window: View, store: TepStore, bridge: TepEventBridge): Modifier {
    val hear = hear@{ event: KeyEvent ->
        val native = event.nativeKeyEvent
        val phase = when {
            event.type == KeyEventType.KeyUp -> 4
            event.type != KeyEventType.KeyDown -> return@hear false
            native.repeatCount > 0 -> 2
            else -> 1
        }
        // What it types without Ctrl and the like.
        val typed = native.getUnicodeChar(native.metaState and (android.view.KeyEvent.META_SHIFT_MASK or android.view.KeyEvent.META_CAPS_LOCK_ON))
            .takeIf { it > 0x20 }?.let { String(Character.toChars(it)) }
        val name = mapComposeKeyToWireName(event.key) ?: typed
        // A list with the focus hears its keys before the views around it.
        if (name == null || store.focusedRow != null && event.movesRows()) return@hear false
        store.keyWasHandled = false
        bridge.onKeyPress(handle, name, tepModifierKeys(native), if (window.onCheckIsTextEditor()) phase or 8 else phase, typed)
        store.keyWasHandled
    }
    view?.hear = hear
    return (if (view == null) this else onFocusChanged { view.hasFocus = it.hasFocus })
        .then(if (node.tracksFocus) Modifier else Modifier.focusable())
        .then(if (view == null) Modifier.onKeyEvent(hear) else Modifier.onPreviewKeyEvent(view::preview))
}
