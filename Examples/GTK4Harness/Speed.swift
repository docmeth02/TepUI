#if os(Linux)
import CGTK4Adwaita
import Foundation
import TepCore
import TepGTK

// `--scenario speed`: the same two screens in TepUI and in GTK alone, and how long the processor works on a change of
// them, until it is drawn. Build it with `-c release`; see Tools/speed/README.md.

private typealias Widget = UnsafeMutablePointer<GtkWidget>

private struct Item: Identifiable, Equatable {
    let id: Int
    var title: String
    static let thousand = (0..<1000).map { Item(id: $0, title: "row \($0)") }
}

private struct ListScreen: View {
    @State private var items = Item.thousand
    @State private var text = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("change") { items[3].title += "!" }
                Button("add") { items.insert(Item(id: items.count, title: "new"), at: 0) }
                TextField("Name", text: $text)
            }
            List(items) { item in
                HStack { Text(verbatim: item.title); Spacer(); Text(verbatim: "\(item.id)").foregroundStyle(.secondary) }
            }
        }
    }
}

private struct ControlsScreen: View {
    @State private var states = Array(repeating: false, count: 100)
    @State private var text = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("change") { states[3].toggle() }
                TextField("Name", text: $text)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(0..<100, id: \.self) { index in
                        HStack { Text(verbatim: "Setting \(index)"); Spacer(); Button("Reset") { states[index] = false }; Toggle("", isOn: $states[index]).labelsHidden() }
                    }
                }
            }
        }
    }
}

/// What both versions of a screen can do.
@MainActor
private struct Shown {
    let window: Widget
    var actions: [(String, () -> Void)]
    let close: () -> Void
}

@MainActor
private func inTepUI(_ screen: some View, _ titles: [String]) -> Shown {
    let session = GTK4HarnessSession(title: "speed", width: 600, height: 700)
    session.mountAndPresent(screen, maxTicks: 0)
    let finder = ScenarioRunner(name: "speed", outDir: "")
    let window = gtk_widget_get_ancestor(session.backend.currentRoot.flatMap { session.backend.liveNativePointer(for: $0) }, gtk_window_get_type())!
    let actions: [(String, () -> Void)] = titles.map { title in
        let button = finder.find(session) { $0.kind == .button && $0.properties.title == title }!
        return (title, { session.backend.emitNativeClick(for: button); session.reconciler.flushIfNeeded() })
    }
    return Shown(window: window, actions: actions, close: { session.close() })
}

private func box(_ orientation: GtkOrientation, _ spacing: Int32, _ children: [Widget]) -> Widget {
    let box = gtk_box_new(orientation, spacing)!
    for child in children { gtk_box_append(UnsafeMutableRawPointer(box).assumingMemoryBound(to: GtkBox.self), child) }
    return box
}

@MainActor
private func present(_ content: Widget, _ actions: [(String, () -> Void)]) -> Shown {
    let window = tepui_harness_window_new("speed", 600, 700)!
    tepui_harness_window_set_content(window, content)
    gtk_window_present(UnsafeMutableRawPointer(window).assumingMemoryBound(to: GtkWindow.self))
    return Shown(window: window, actions: actions, close: { gtk_window_destroy(UnsafeMutableRawPointer(window).assumingMemoryBound(to: GtkWindow.self)) })
}

private func scrolled(_ content: Widget) -> Widget {
    let scrolled = gtk_scrolled_window_new()!
    gtk_scrolled_window_set_child(OpaquePointer(scrolled), content)
    gtk_widget_set_vexpand(scrolled, 1)
    return scrolled
}

private func label(_ text: String, expands: Bool = false) -> Widget {
    let label = gtk_label_new(text)!
    if expands { gtk_widget_set_hexpand(label, 1); gtk_widget_set_halign(label, GTK_ALIGN_START) }
    return label
}

/// A GtkListView, which makes widgets only for the rows that are seen, as GTK's documentation suggests for long lists.
@MainActor
private func listInGTK() -> Shown {
    let model = gtk_string_list_new(nil)!
    for item in Item.thousand { gtk_string_list_append(model, item.title) }
    let factory = gtk_signal_list_item_factory_new()!
    typealias Handler = @convention(c) (UnsafeMutableRawPointer, OpaquePointer, UnsafeMutableRawPointer?) -> Void
    let setup: Handler = { _, item, _ in
        gtk_list_item_set_child(item, box(GTK_ORIENTATION_HORIZONTAL, 8, [label("", expands: true), label("")]))
    }
    let bind: Handler = { _, item, _ in
        let row = gtk_list_item_get_child(item), title = gtk_widget_get_first_child(row)
        gtk_label_set_text(OpaquePointer(title), gtk_string_object_get_string(OpaquePointer(gtk_list_item_get_item(item))))
        gtk_label_set_text(OpaquePointer(gtk_widget_get_next_sibling(title)), "\(gtk_list_item_get_position(item))")
    }
    for (name, handler) in [("setup", setup), ("bind", bind)] {
        g_signal_connect_data(UnsafeMutableRawPointer(factory), name, unsafeBitCast(handler, to: GCallback.self), nil, nil, GConnectFlags(rawValue: 0))
    }
    let list = gtk_list_view_new(gtk_no_selection_new(model), factory)!
    var title = "row 3"
    func splice(_ position: UInt32, _ removed: UInt32, _ text: String) {
        text.withCString { text in
            var added: [UnsafePointer<CChar>?] = [text, nil]
            gtk_string_list_splice(model, position, removed, &added)
        }
    }
    let bar = box(GTK_ORIENTATION_HORIZONTAL, 8, [gtk_button_new_with_label("change"), gtk_button_new_with_label("add"), gtk_entry_new()])
    return present(box(GTK_ORIENTATION_VERTICAL, 0, [bar, scrolled(list)]), [
        ("change", { title += "!"; splice(3, 1, title) }), ("add", { splice(0, 0, "new") }),
    ])
}

@MainActor
private func controlsInGTK() -> Shown {
    var switches: [Widget] = []
    let rows = (0..<100).map { index in
        switches.append(gtk_switch_new())
        return box(GTK_ORIENTATION_HORIZONTAL, 8, [label("Setting \(index)", expands: true), gtk_button_new_with_label("Reset"), switches[index]])
    }
    let third = OpaquePointer(switches[3])
    let bar = box(GTK_ORIENTATION_HORIZONTAL, 8, [gtk_button_new_with_label("change"), gtk_entry_new()])
    return present(box(GTK_ORIENTATION_VERTICAL, 0, [bar, scrolled(box(GTK_ORIENTATION_VERTICAL, 8, rows))]), [
        ("change", { gtk_switch_set_active(third, 1 - gtk_switch_get_active(third)) }),
    ])
}

private func first(_ type: GType, in widget: Widget) -> Widget? {
    if g_type_check_instance_is_a(UnsafeMutableRawPointer(widget).assumingMemoryBound(to: GTypeInstance.self), type) != 0 { return widget }
    var child = gtk_widget_get_first_child(widget)
    while let next = child {
        if let found = first(type, in: next) { return found }
        child = gtk_widget_get_next_sibling(next)
    }
    return nil
}

/// The time the processor worked on `work` and on the three frames after it, in ms.
@MainActor
private func cost(_ window: () -> Widget, _ work: () -> Void) -> Double {
    func now() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) * 1000 + Double(time.tv_nsec) / 1e6
    }
    let start = now()
    work()
    let window = window(), end = max(0, tepui_test_frame_count(window)) + 3
    while tepui_test_frame_count(window) < end {
        gtk_widget_queue_draw(window)
        g_main_context_iteration(nil, 1)
    }
    return now() - start
}

@MainActor
private func measure(_ make: () -> Shown) -> [(String, Double)] {
    func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
    var opened: [Double] = [], shown: Shown!
    for _ in 0..<5 {
        shown?.close()
        opened.append(cost({ shown.window }) { shown = make() })
    }
    defer { shown.close() }
    let window = shown.window
    let entry = OpaquePointer(first(gtk_editable_get_type(), in: window)!), list = first(gtk_scrolled_window_get_type(), in: window)!
    var text = "", offset = 0.0, isWide = false
    let actions = shown.actions + [
        ("type a letter", { text += "a"; gtk_editable_set_text(entry, text) }),
        ("scroll a page", { offset += 600; tepui_scrolled_window_set_offset(list, offset) }),
        ("resize the window", {
            isWide.toggle()
            gtk_window_set_default_size(UnsafeMutableRawPointer(window).assumingMemoryBound(to: GtkWindow.self), isWide ? 640 : 600, 700)
        }),
        ("only draw", {}),
    ]
    return [("open", median(opened))] + actions.map { name, action in
        (name, median((0..<(name == "scroll a page" ? 8 : 20)).map { _ in cost({ window }, action) }))
    }
}

@MainActor
func runSpeed() {
    let screens: [(String, () -> Shown, () -> Shown)] = [
        ("A list of 1000 rows", { inTepUI(ListScreen(), ["change", "add"]) }, listInGTK),
        ("100 rows with a button and a switch", { inTepUI(ControlsScreen(), ["change"]) }, controlsInGTK),
    ]
    for (name, ours, native) in screens {
        print("\(name): TepUI, GTK alone (ms)")
        for (our, own) in zip(measure(ours), measure(native)) {
            print("  \(our.0): \((our.1 * 10).rounded() / 10), \((own.1 * 10).rounded() / 10)")
        }
    }
}
#endif
