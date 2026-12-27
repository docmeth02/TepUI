package dev.tepui.android

import androidx.compose.foundation.layout.Box
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp

/** The buttons of a menu with three dots: the app's own overflow menu. Null for other items. */
private fun tepOverflowItems(item: Long, store: TepStore): List<Long>? {
    val node = store.nodes[item] ?: return null
    if (node.kind == "hStack") return node.children.singleOrNull()?.let { tepOverflowItems(it, store) }
    if (node.kind != "menu" || node.isDisabled || node.children.size < 2) return null
    val label = store.nodes[node.children.last()]?.takeIf { it.kind == "image" && it.materialIcon == "more_horiz" }
    return if (label != null) node.children.dropLast(1) else null
}

/** Whether a menu can show the item: a button, toggle or menu that has a name, or several. */
private fun tepFitsInMenu(item: Long, store: TepStore): Boolean {
    val node = store.nodes[item] ?: return false
    return when (node.kind) {
        "hStack" -> node.children.isNotEmpty() && node.children.all { tepFitsInMenu(it, store) }
        "button", "toggle", "menu", "navigationLink" -> !extractMenuLabelText(item, store).isNullOrEmpty()
        else -> false
    }
}

/**
 * The actions at the end of a top bar. Those that have no room go into a menu at its end, the last one first; the
 * primary action stays longest. A phone's bar keeps room for `title`, and has its secondary actions in the menu.
 */
@Composable
internal fun TepBarActions(all: List<Long>, isPhoneBar: Boolean, store: TepStore, bridge: TepEventBridge, title: String? = null, hasButtonBefore: Boolean = false) {
    if (all.isEmpty()) return
    val own = all.lastOrNull { tepOverflowItems(it, store) != null }
    val ownItems = own?.let { tepOverflowItems(it, store) }.orEmpty()
    val items = all - setOfNotNull(own)
    fun rank(item: Long) = when (store.nodes[item]?.toolbarPlacement) {
        "secondaryAction" -> 0
        "primaryAction", "confirmationAction" -> 2
        else -> 1
    }
    val leaving = items.filter { tepFitsInMenu(it, store) }.asReversed().sortedBy(::rank)
    val always = if (isPhoneBar) leaving.filter { rank(it) == 0 } else emptyList()
    var inMenu by remember { mutableStateOf(emptySet<Long>()) }
    val measurer = rememberTextMeasurer()
    val titleStyle = MaterialTheme.typography.titleLarge
    var isOpen by remember { mutableStateOf(false) }
    Layout(content = {
        CompositionLocalProvider(LocalTepInToolbar provides true) {
            items.forEachKeyed { item -> Box { TepRenderNode(item, store, bridge) } }
        }
        Box {
            IconButton(onClick = { isOpen = true }) { Icon(Icons.Rounded.MoreVert, contentDescription = "More") }
            DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
                val more = items.filter { it in inMenu } + ownItems
                TepMenuItems(more, store, bridge, onDismiss = { isOpen = false })
            }
        }
    }) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val views = measurables.map { it.measure(loose) }
        val gap = 4.dp.roundToPx()
        val room = if (isPhoneBar && constraints.hasBoundedWidth) {
            // The title has a margin around it, or a button before it. A long one is cut.
            val left = title?.let { constraints.maxWidth - (if (hasButtonBefore) 80 else 32).dp.roundToPx() - measurer.measure(it, titleStyle, maxLines = 1).size.width } ?: 0
            maxOf(constraints.maxWidth * 3 / 5, left)
        } else {
            constraints.maxWidth
        }
        val hidden = always.toMutableSet()
        fun shown() = views.filterIndexed { index, _ -> if (index == items.size) hidden.size + ownItems.size > 0 else items[index] !in hidden }
        fun width() = shown().run { sumOf { it.width } + gap * (size - 1).coerceAtLeast(0) }
        for (item in leaving) {
            if (width() <= room || items.size - hidden.size <= 1) break
            hidden += item
        }
        inMenu = hidden
        val bar = shown()
        val height = bar.maxOfOrNull { it.height } ?: 0
        layout(constraints.constrainWidth(width()), constraints.constrainHeight(height)) {
            var x = 0
            bar.forEach {
                it.placeRelative(x, (height - it.height) / 2)
                x += it.width + gap
            }
        }
    }
}
