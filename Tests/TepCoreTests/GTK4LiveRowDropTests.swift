#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

@MainActor
private final class Yard {
    var places: [String] = []
    var presses = 0
    var previews = 0
    var moves = 0
}

private struct Preview: View {
    let yard: Yard
    var body: some View {
        yard.previews += 1
        return Color.red.frame(width: 80, height: 40)
    }
}

private struct Plank: Identifiable { let id: String }

private struct YardView: View {
    let yard: Yard

    var body: some View {
        VStack(spacing: 0) {
            Color.green.frame(width: 300, height: 40).draggable("new") { Preview(yard: yard) }
            Button { yard.presses += 1 } label: { Color.blue.frame(width: 300, height: 40) }
                .buttonStyle(.plain).springLoadingBehavior(.enabled)
            List {
                ForEach(["a", "b"], id: \.self) { Text($0).frame(height: 40) }
                    .dropDestination(for: String.self) { items, index in yard.places.append("\(items.joined()) \(index)") }
            }
            .listStyle(.plain).frame(width: 300, height: 120)
            Table(of: Plank.self) {
                TableColumn("Name") { Text($0.id).frame(height: 40) }
            } rows: {
                TableRow(Plank(id: "x")).draggable("row x")
                    .dropDestination(for: String.self) { items in yard.places.append("\(items.joined()) on x") }
            }
            .frame(width: 300, height: 140)
        }
    }
}

extension GTK4LiveBackendTests {
    @Test("A tab that is dragged out of its strip goes back, is torn off if the app takes that, or gets another place", arguments: ["back", "off", "place"])
    func liveTabTearOff(to end: String) async throws {
        final class Log { var lines: [String] = [] }
        struct Notes: View {
            let log: Log
            let tears: Bool
            @State private var notes = ["Alpha", "Beta", "Gamma"]
            @State private var selected = "Alpha"
            var body: some View {
                Text("Page").windowTabs(
                    notes.map { WindowTab(id: $0, title: $0) }, selection: $selected,
                    move: { note, index in
                        log.lines.append("\(note) to \(index)")
                        notes.removeAll { $0 == note }
                        notes.insert(note, at: index)
                    },
                    tearOff: tears ? { @MainActor note in
                        log.lines.append("\(note) off")
                        notes.removeAll { $0 == note }
                    } : nil
                )
            }
        }
        let mouse = "/usr/bin/xdotool", tears = end == "off"
        try #require(FileManager.default.isExecutableFile(atPath: mouse), "install xdotool")
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true), log = Log()
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Notes(log: log, tears: tears))
        defer { reconciler.unmount() }
        let strip = try #require(backend.liveWidgets.first { $0.value.properties.windowTabs != nil }?.key)
        await backend.withLiveTestWindow(width: 600, height: 300) {
            /// Drags from the middle of a third of the strip, over the content, and lets go at the last place.
            @MainActor func drag(_ places: [(Int, Int)]) async -> String {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: mouse)
                let way = places.dropFirst().map { "mousemove \($0.0) \($0.1) sleep 0.15" }.joined(separator: " ")
                process.arguments = "mousemove \(places[0].0) \(places[0].1) sleep 0.1 mousedown 1 sleep 0.1 \(way) sleep 0.2 mouseup 1"
                    .split(separator: " ").map(String.init)
                try? process.run()
                var rounds = 40
                while rounds > 0 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                    if !process.isRunning { rounds -= 1 }
                }
                return backend.liveWindowTabs(of: strip).filter { !"[]".contains($0) }.components(separatedBy: ",")[0]
            }
            for _ in 0..<20 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            if end != "place" {
                let left = await drag([(300, 18), (300, 40), (300, 90), (300, 160), (305, 200)])
                #expect(left == (tears ? "Alpha Gamma" : "Alpha Beta Gamma"))
                #expect(log.lines == (tears ? ["Beta off"] : []))
                return
            }
            let moved = await drag([(100, 18), (110, 60), (150, 160), (300, 100), (540, 30), (550, 18), (560, 18), (565, 18), (570, 18)])
            #expect(moved == "Beta Gamma Alpha")
            #expect(log.lines == ["Alpha to 2"])
        }
    }

    @Test("Things are dropped between rows and on rows of a table, and held over a button; a preview is under the mouse")
    func liveRowDrops() async throws {
        let mouse = "/usr/bin/xdotool"
        try #require(FileManager.default.isExecutableFile(atPath: mouse), "install xdotool")
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), yard = Yard()
        reconciler.mount(YardView(yard: yard))
        defer { reconciler.unmount() }
        @MainActor func drag(_ y1: Int, _ y2: Int, holding: Double = 0.15) async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: mouse)
            process.arguments = """
                mousemove 40 \(y1) mousedown 1 sleep 0.05 mousemove 52 \(y1) sleep 0.1 mousemove 60 \((y1 + y2) / 2) sleep 0.1 \
                mousemove 60 \(y2) sleep 0.1 mousemove 61 \(y2) sleep 0.1 mousemove 60 \(y2) sleep \(holding) mouseup 1
                """.split(separator: " ").map(String.init)
            try? process.run()
            var rounds = 30
            while rounds > 0 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
                if !process.isRunning { rounds -= 1 }
            }
        }
        // On a busy computer the button can be up again before GTK has begun the drag.
        @MainActor func drop(_ y1: Int, _ y2: Int) async -> String? {
            yard.places = []
            for _ in 0..<4 where yard.places.isEmpty { await drag(y1, y2) }
            return yard.places.first
        }
        await backend.withLiveTestWindow(width: 300, height: 340) {
            #expect(await drop(20, 88) == "new 0")
            #expect(yard.previews > 0)
            #expect(await drop(20, 126) == "new 1")
            #expect(await drop(20, 280) == "new on x")
            #expect(await drop(280, 88) == "row x 0")
            #expect(yard.presses == 0, "only passed over")
            for _ in 0..<4 where yard.presses == 0 { await drag(20, 60, holding: 1.2) }
            #expect(yard.presses == 1)
        }
    }

    @Test("Things are dropped on the button of a tab, above the pages and in a sidebar", arguments: [AdaptableTabBarPlacement.tabBar, .sidebar])
    func liveTabDrops(placement: AdaptableTabBarPlacement) async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), yard = Yard()
        reconciler.mount(TabView {
            Tab("One", systemImage: "star") { Color.green.frame(maxWidth: .infinity, maxHeight: .infinity).draggable("it") }
            Tab("Two", systemImage: "star") { Text("two") }.dropDestination(for: String.self) { yard.places.append($0.joined()) }
        }
        .tabViewStyle(.sidebarAdaptable).defaultAdaptableTabBarPlacement(placement))
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 700, height: 340) {
            guard let tabs = backend.liveWidgets.first(where: { $0.value.kind == .tabView })?.key, let box = backend.tabSwitcherBoxes[tabs],
                  let button = tepui_tab_button(box, 1), let root = gtk_widget_get_root(button) else { Issue.record("no tab"); return }
            var x = 0.0, y = 0.0, width = 0.0, height = 0.0
            _ = tepui_widget_compute_bounds_in(button, UnsafeMutableRawPointer(root).assumingMemoryBound(to: GtkWidget.self), &x, &y, &width, &height)
            let (toX, toY) = (Int(x + width / 2), Int(y + height / 2))
            for _ in 0..<4 where yard.places.isEmpty {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                process.arguments = """
                    mousemove 500 250 mousedown 1 sleep 0.05 mousemove 488 250 sleep 0.1 mousemove \((500 + toX) / 2) \((250 + toY) / 2) sleep 0.1 \
                    mousemove \(toX) \(toY) sleep 0.1 mousemove \(toX + 1) \(toY) sleep 0.1 mousemove \(toX) \(toY) sleep 0.15 mouseup 1
                    """.split(separator: " ").map(String.init)
                try? process.run()
                var rounds = 30
                while rounds > 0 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                    if !process.isRunning { rounds -= 1 }
                }
            }
            #expect(yard.places == ["it"], "\(placement) \(toX) \(toY)")
        }
    }

    @Test("Something is dropped into a section and a column without rows, and opens a group and a tab that it is held over")
    func liveEmptyDrops() async throws {
        struct Places: View {
            let yard: Yard
            var body: some View {
                TabView {
                    Tab("One", systemImage: "star") {
                        VStack(spacing: 0) {
                            Color.green.frame(width: 400, height: 40).draggable("it")
                            List {
                                Section("Empty") {
                                    ForEach([String](), id: \.self) { Text($0) }
                                        .dropDestination(for: String.self) { yard.places.append("section \($0.joined()) \($1)") }
                                }
                            }
                            .frame(width: 400, height: 100)
                            LazyVStack {
                                ForEach([String](), id: \.self) { Text($0) }
                                    .dropDestination(for: String.self) { yard.places.append("column \($0.joined()) \($1)") }
                            }
                            .frame(width: 400, height: 60).accessibilityIdentifier("column")
                            DisclosureGroup("More") { Text("inside").onAppear { yard.places.append("opened") } }.frame(width: 400)
                        }
                    }
                    Tab("Two", systemImage: "star") { Text("second").onAppear { yard.places.append("second") } }
                }
                .springLoadingBehavior(.enabled)
            }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), yard = Yard()
        reconciler.mount(Places(yard: yard))
        defer { reconciler.unmount() }
        @MainActor func middle(_ widget: UnsafeMutablePointer<GtkWidget>?) -> (Int, Int)? {
            guard let widget, let root = gtk_widget_get_root(widget) else { return nil }
            var x = 0.0, y = 0.0, width = 0.0, height = 0.0
            _ = tepui_widget_compute_bounds_in(widget, UnsafeMutableRawPointer(root).assumingMemoryBound(to: GtkWidget.self), &x, &y, &width, &height)
            return (Int(x + width / 2), Int(y + height / 2))
        }
        @MainActor func pointer(_ isIt: (WidgetDescriptor) -> Bool) -> UnsafeMutablePointer<GtkWidget>? {
            backend.liveWidgets.first { isIt($0.value) }.flatMap { backend.nativePointers[$0.key] }
        }
        await backend.withLiveTestWindow(width: 500, height: 420) {
            guard let from = middle(pointer { $0.properties.dragPayload != nil }) else { Issue.record("nothing to drag"); return }
            @MainActor func drag(to place: (Int, Int)?, holding: Double, until expected: String) async {
                guard let (x, y) = place else { Issue.record("no place for \(expected)"); return }
                yard.places = []
                for _ in 0..<4 where yard.places.isEmpty {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                    process.arguments = """
                        mousemove \(from.0) \(from.1) mousedown 1 sleep 0.05 mousemove \(from.0 + 12) \(from.1) sleep 0.1 \
                        mousemove \((from.0 + x) / 2) \((from.1 + y) / 2) sleep 0.1 mousemove \(x) \(y) sleep 0.1 mousemove \(x + 1) \(y) \
                        sleep 0.1 mousemove \(x) \(y) sleep \(holding) mouseup 1
                        """.split(separator: " ").map(String.init)
                    try? process.run()
                    var rounds = 30
                    while rounds > 0 {
                        GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                        reconciler.flushIfNeeded()
                        try? await Task.sleep(for: .milliseconds(17))
                        if !process.isRunning { rounds -= 1 }
                    }
                }
                #expect(yard.places.first == expected, "at \(x) \(y)")
            }
            await drag(to: middle(pointer { $0.kind == .section }), holding: 0.15, until: "section it 0")
            await drag(to: middle(pointer { $0.properties.accessibilityIdentifier == "column" }), holding: 0.15, until: "column it 0")
            await drag(to: middle(pointer { $0.kind == .disclosureGroup }), holding: 1.2, until: "opened")
            let box = backend.liveWidgets.first { $0.value.kind == .tabView }.flatMap { backend.tabSwitcherBoxes[$0.key] }
            await drag(to: middle(box.flatMap { tepui_tab_button($0, 1) }), holding: 1.2, until: "second")
        }
    }

    @Test("The handle of a row that is being edited drags it, though it is a menu too")
    func liveRowHandle() async throws {
        struct Rows: View {
            let yard: Yard
            var body: some View {
                List {
                    ForEach(["a", "b", "c"], id: \.self) { Text($0).frame(height: 40) }
                        .onDelete { _ in }
                        .onMove { yard.places.append("\($0.map { $0 }) \($1)") }
                }
                .listStyle(.plain).frame(width: 300, height: 200).environment(\.editMode, .constant(.active))
            }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), yard = Yard()
        reconciler.mount(Rows(yard: yard))
        defer { reconciler.unmount() }
        @MainActor func drag(_ x: Int, _ y1: Int, _ y2: Int) async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
            process.arguments = """
                mousemove \(x) \(y1) mousedown 1 sleep 0.05 mousemove \(x) \(y1 + 12) sleep 0.1 mousemove \(x) \((y1 + y2) / 2) sleep 0.1 \
                mousemove \(x) \(y2) sleep 0.1 mousemove \(x + 1) \(y2) sleep 0.1 mousemove \(x) \(y2) sleep 0.15 mouseup 1
                """.split(separator: " ").map(String.init)
            try? process.run()
            var rounds = 30
            while rounds > 0 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
                if !process.isRunning { rounds -= 1 }
            }
        }
        await backend.withLiveTestWindow(width: 300, height: 200) {
            let handles = backend.liveWidgets.filter { $0.value.properties.gestureKind == "rowHandle" }.keys.sorted { $0.rawValue < $1.rawValue }
            #expect(handles.count == 3)
            for _ in 0..<4 where yard.places.isEmpty { await drag(280, 25, 80) }
            #expect(yard.places.first == "[0] 2")
            let delete = backend.liveWidgets.first { $0.value.properties.accessibilityLabel == "Delete" }.flatMap { backend.liveTextColor(of: $0.key) }
            #expect(delete.map { $0 >> 16 > 0x99 && $0 >> 8 & 0xFF < 0x66 } == true, "red, not white as on a red button: \(delete ?? 0)")
        }
    }

    @Test("A drag of a WindowDragGesture moves the window")
    func liveWindowDrag() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let old = _WindowDragging.begin
        defer { _WindowDragging.begin = old }
        let yard = Yard()
        _WindowDragging.begin = {
            yard.moves += 1
            old?()
        }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Color.green.frame(width: 200, height: 100).gesture(WindowDragGesture()))
        defer { reconciler.unmount() }
        @MainActor func run(_ arguments: String) async -> String {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
            process.arguments = arguments.split(separator: " ").map(String.init)
            process.standardOutput = pipe
            try? process.run()
            var rounds = 20
            while rounds > 0 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
                if !process.isRunning { rounds -= 1 }
            }
            return String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        }
        await backend.withLiveTestWindow(width: 200, height: 100) {
            let window = await run("mousemove 50 50 getmouselocation").split(separator: ":").last.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let before = await run("getwindowgeometry \(window)")
            _ = await run("mousemove 50 50 mousedown 1 sleep 0.1 mousemove 60 50 sleep 0.1 mousemove 70 60 sleep 0.1 mousemove 90 80 sleep 0.1 mouseup 1")
            let after = await run("getwindowgeometry \(window)")
            #expect(yard.moves == 1)
            #expect(before.contains("Position") && before != after, "\(before) \(after)")
        }
    }
}
#endif
