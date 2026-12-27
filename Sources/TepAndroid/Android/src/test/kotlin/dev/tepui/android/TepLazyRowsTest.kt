package dev.tepui.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TepLazyRowsTest {
    private fun rows(first: Int, count: Int, total: Int = 1000) =
        TepUnbuiltRows(group = 1, first = 0, count = first, builtFirst = first, builtCount = count, builtWidgets = count, total = total)

    @Test
    fun asksBeforeTheBuiltRowsEnd() {
        assertNull(rows(0, 40).needed(0, 10))
        assertNull(rows(0, 40).needed(25, 35))
        assertEquals(15..54, rows(0, 40).needed(30, 40))
        assertEquals(485..524, rows(0, 40).needed(500, 510))
        assertEquals(975..999, rows(0, 40).needed(990, 1000))
        // Far more than it needs, as after a jump to rows whose height was guessed too low.
        assertEquals(485..524, rows(300, 400).needed(500, 510))
    }

    @Test
    fun rowsThatStayKeepTheirPlace() {
        val place = TepRowsPlace()
        fun settle(first: Int, heights: List<Int>, total: Int = 1000) =
            place.settle(rows(first, heights.size, total), List(heights.size) { (first + it).toLong() }, heights, 10)
        settle(0, List(40) { 50 })
        assertEquals(0, place.tops[0])
        assertEquals(1000 * 50 - 10, place.height)
        assertEquals(20f, place.rowAt(1000f))
        // Down: the rows that go leave their room.
        settle(30, List(40) { 50 })
        assertEquals(1500, place.tops[0])
        // Far away none stays; the guess gives the place.
        settle(500, List(40) { 80 })
        assertEquals(500 * 50, place.tops[0])
        // Up again over rows that are higher than the guess: row 500 doesn't move.
        settle(480, List(40) { 80 })
        assertEquals(500 * 50, place.tops[20])
        assertEquals(0, place.excess)
        assertEquals(480f, place.rowAt(place.tops[0].toFloat()))
    }

    @Test
    fun theFirstRowIsAtTheTop() {
        val place = TepRowsPlace()
        fun settle(first: Int, height: Int) = place.settle(rows(first, 40), List(40) { (first + it).toLong() }, List(40) { height }, 0)
        settle(0, 50)
        settle(10, 50)
        settle(100, 80)
        settle(80, 80)
        val before = place.tops[0]
        // No room is left for rows above, so what is there moves, and the view has to scroll as far.
        settle(50, 80)
        settle(20, 80)
        settle(0, 80)
        assertEquals(0, place.tops[0])
        assertTrue("$before ${place.excess}", place.excess > 0)
    }

    @Test
    fun eachRowOfALongForEachIsAnItem() {
        val store = TepStore()
        store.applyMutationBatchJson(
            """{ "abiVersion": 1, "mutations": [
              { "op": "create", "handle": 1, "widget": { "kind": "section", "title": "All" } },
              { "op": "create", "handle": 2, "widget": { "kind": "group", "lazyRows": [7, 0, 30, 30, 2, 2, 100] } },
              { "op": "create", "handle": 3, "widget": { "kind": "text", "text": "30" } },
              { "op": "create", "handle": 4, "widget": { "kind": "text", "text": "31" } },
              { "op": "create", "handle": 5, "widget": { "kind": "group", "lazyRows": [7, 32, 68, 30, 2, 2, 100] } },
              { "op": "create", "handle": 6, "widget": { "kind": "text", "text": "before" } },
              { "op": "setChildren", "handle": 1, "children": [2, 3, 4, 5] }
            ] }""",
        )
        val items = TepListItems(listOf(6L, 1L), store)
        assertEquals(1 + 1 + 100, items.count)
        assertEquals(listOf(6L to 0, 1L to 1, 2L to 2, 3L to 32, 4L to 33, 5L to 101), items.places)
        val rows = items.parts.last()
        assertEquals(listOf(null, 3L, 4L, null), listOf(29, 30, 31, 32).map { at -> rows.widget(at)?.let(rows.siblings::get) })
        assertEquals(102, items.parts.flatMap { part -> List(part.count, part::key) }.toSet().size)
    }
}
